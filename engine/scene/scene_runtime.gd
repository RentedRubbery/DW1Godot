class_name TinselSceneRuntime
extends RefCounted

## Loads a scene and runs it: scene script, entrance script and tagged-actor
## scripts as VM contexts, driving film objects at 24 ticks per second.
## Order follows scene.cpp LoadScene (entrance script, then scene script) and
## actors.cpp StartActor (actor STARTUP scripts); exact process order among
## them is not verified.

var rm: TinselResourceManager
var info: TinselSceneInfo
var master_ctx: TinselVmContext ## DW.SCN's script, kept running for the whole game (IDLETIME, timed hooked scenes)
var host: TinselSceneHost
var scheduler: TinselVmScheduler
var errors: PackedStringArray = PackedStringArray()
var interaction: TinselInteraction
var inventory_ui: TinselInventoryUI
var game_trace: PackedStringArray = PackedStringArray() ## library calls made by the DW.SCN start script

var start_request: Dictionary = {} ## the NEWSCENE the master script made while declaring (first scene of a new game)

## `carry`: the host of the scene we are coming from. Persistent state (globals, inventory,
## held object, hook, the music player) moves over; everything scene-local starts fresh.
## `entrance` < 0 starts the scene without running an entrance script.
func start(p_rm: TinselResourceManager, file_index: int, entrance: int, globals: PackedInt32Array = PackedInt32Array(), declare_actors: bool = true, carry: TinselSceneHost = null) -> bool:
	rm = p_rm
	info = TinselSceneLoader.load_scene_info(rm, file_index)
	if info == null:
		errors.append("scene failed to load: " + "; ".join(rm.errors))
		return false
	TinselAdditions.apply_scene(info)
	host = TinselSceneHost.new()
	host.setup(rm, info)
	host.strings = TinselStringTable.load_language(rm)
	if host.strings == null:
		errors.append("no text: " + "; ".join(rm.errors))
	host.set_global_count(_global_count())
	if not globals.is_empty():
		for i in mini(globals.size(), host.globals.size()):
			host.globals[i] = globals[i]
	scheduler = TinselVmScheduler.new(host)
	host.scheduler_ref = scheduler
	interaction = TinselInteraction.new(self)
	inventory_ui = TinselInventoryUI.new(self)
	if declare_actors:
		_run_game_script(carry == null)
	if carry != null:
		host.carry_from(carry)

	# The Act IV card: the story items of the earlier acts are taken out of every inventory (and the hand).
	if TinselFixes.on(TinselFixes.ACT4_CLEARS_ITEMS) and info.name.to_upper() == "ACT4.SCN":
		for it in TinselFixes.ACT4_ITEMS:
			for b in host.inventory:
				host.inventory[b].erase(it)
			if host.held_object == it:
				host.held_object = -1
	# R35: the net hangs on RECEPTIO's wall whenever global 56 is 457, which is set once at the start and never cleared, so it came
	# back on every visit after the player had taken it. Fix NET_RESPAWN: once the net (208, or its broom-handle version 209) has
	# been picked up, the scene is built as if the flag were clear.
	if TinselFixes.on(TinselFixes.NET_RESPAWN) and info.name.to_upper() == "RECEPTIO.SCN" and (host.ever_held.has(208) or host.ever_held.has(209) \
			or host.inventory[1].has(208) or host.inventory[2].has(208) or host.held_object == 208):
		host.globals[56] = 0
	var ent: TinselSceneTables.Entrance = null
	for e in info.entrances:
		if e.number == entrance:
			ent = e
	if ent == null and entrance >= 0:
		errors.append("scene %s has no entrance %d" % [info.name, entrance])
		return false
	# The scene script runs first: it declares the scene's walking actors (WALKINGACTOR), which the entrance
	# script then STANDs/WALKs (PASTANKH's thief, actor 74, is only declared there). Unverified against the
	# original's process order; found from PASTANKH, where the thief never appeared with the entrance first.
	if info.scene.script_handle != 0:
		_spawn(info.scene.script_handle, "%s scene" % info.name, 0)
	if ent != null and TinselFixes.on(TinselFixes.START_OFF):
		host.control_on = false # R10/R13/R34/R36/R50/R55: a scene starts with control off; entrance scripts that want control say CONTROL(1)
	if ent != null and ent.script_handle != 0:
		_spawn(ent.script_handle, "%s entrance %d" % [info.name, entrance], 0)
	for a in info.tagged_actors:
		if a.code_handle != 0 and host.is_alive(a.actor_id):
			_spawn(a.code_handle, "%s actor %d" % [info.name, a.actor_id], a.actor_id)
	return true

## The master file's own script (the PCODE chunk of DW.SCN) is what declares the cursor,
## lead actor, walking actors and inventory. The real game runs it once at
## start; scenes run on their own need it for STAND/WALK to find reels.
func _run_game_script(keep: bool = false) -> void:
	for fi in rm.handles.entries.size():
		if rm.handles.entries[fi].name.to_upper() == "DW.SCN":
			var cf := rm.get_chunk_file(fi)
			var handle := -1
			for chunk in cf.chunks:
				if chunk.name == "PCODE":
					handle = (fi << 23) | chunk.payload_offset
					break
			var code := TinselVmCode.at_handle(rm, handle) if handle >= 0 else PackedByteArray()
			if code.is_empty():
				errors.append("no game script in DW.SCN")
				return
			var ctx := TinselVmContext.new(code, "dw.scn game script")
			var sched := TinselVmScheduler.new(host)
			sched.add(ctx)
			# The script declares everything, calls NEWSCENE, then idles forever;
			# run it until the declarations are done.
			var done := false
			for i in 50:
				sched.tick()
				for line in host.trace:
					if line.contains(" NEWSCENE("):
						done = true
				if done or ctx.is_finished():
					break
			game_trace = host.trace.duplicate()
			start_request = host.scene_request.duplicate()
			host.scene_request = {} # the master script's own NEWSCENE is not a request from this scene
			host.scene_released = false
			host.trace.clear()
			host.tick_now = 0
			if ctx.state == TinselVmContext.State.FAULTED:
				errors.append("game script faulted: " + ctx.error_text)
			elif not done and not ctx.is_finished():
				errors.append("game script never reached NEWSCENE")
			elif keep and not ctx.is_finished():
				# It carries on after its NEWSCENE as a global process (idle-time cutscenes, act 2's timed hooked scenes).
				if ctx.state == TinselVmContext.State.SLEEPING:
					TinselInterpreter.finish_pending(ctx)
				master_ctx = ctx
				scheduler.add(ctx)
			return

func _global_count() -> int:
	for fi in rm.handles.entries.size():
		if rm.handles.entries[fi].name.to_upper() == "DW.SCN":
			var cf := rm.get_chunk_file(fi)
			var ch := cf.find_chunk(0x33340010)
			if ch != null:
				return cf.payload(ch).decode_u32(0)
	return 0

func _spawn(handle: int, label: String, actor: int) -> void:
	spawn_context(handle, label, actor)

## Starts a script as a new process; returns its context (or null without code).
func spawn_context(handle: int, label: String, actor: int) -> TinselVmContext:
	var code := TinselVmCode.at_handle(rm, handle)
	if code.is_empty():
		errors.append("no code for " + label)
		return null
	var ctx := TinselVmContext.new(code, label)
	ctx.actor_id = actor
	scheduler.add(ctx)
	return ctx

## Pointer/click entry points (screen coordinates, 320x200; converted to world by the scroll offset).
func pointer_move(x: int, y: int) -> void:
	interaction.move_to(x + host.scroll.x, y + host.scroll.y)

func pointer_click(kind: int) -> String:
	return interaction.click(kind)

func tick() -> void:
	for id in host.pending_actor_starts:
		var handle: int = host.tagged_actor_script(id)
		if handle != 0:
			_spawn(handle, "%s actor %d (re-enabled)" % [info.name, id], id)
	host.pending_actor_starts.clear()
	for id in host.pending_actor_restores:
		# S34: SETACTOR on an actor whose film another film replaced: its script runs again and its own PLAY replaces
		# whatever the other film still shows for it
		var handle2: int = host.tagged_actor_script(id)
		if handle2 != 0:
			_spawn(handle2, "%s actor %d (restored)" % [info.name, id], id)
	host.pending_actor_restores.clear()
	interaction.tick()
	_effect_polygons()
	_ramkin_gate()
	scheduler.tick()
	inventory_ui.tick()
	_conversation_tick()
	host.mover_unhidden_this_tick = false
	host.tick_objects()
	if host.mover_unhidden_this_tick and TinselFixes.on(TinselFixes.SAME_TICK_WAKE):
		# R23: the script that waited for the film carries on in this same pass (the original's process that ends the film
		# and the one that waited for it run in one scheduler round), so e.g. ROOFTOPS' STAND after the hop film puts him at
		# the new spot before the next frame is drawn, instead of showing him one frame at the old one.
		scheduler.wake()
	_ramkin_gate() # again after the movers moved: never drawn inside the shut gate
	host.tick_scroll()

## EFFECT polygons: while the lead actor's feet are inside one, its script gets
## event 4 on entering and event 5 on leaving (as separate processes, so the
## "entered" script may wait for the "left" one, e.g. ALLEY poly 17).
## Modelled on ScummVM's effect.cpp EffectPolyProcess; unverified against the
## original binary: the exact timing (once per tick) and entering at scene start.
const EV_ENTER := 4
const EV_LEAVE := 5
var _effect_inside := {} ## polygon index -> true

func _effect_polygons() -> void:
	if info == null:
		return
	for p in info.polygons:
		if p.type != TinselSceneTables.TYPE_EFFECT or p.script_handle == 0:
			continue
		# Any active mover can trigger an effect polygon (EFFECTACTOR says which one).
		for m in host.movers.movers:
			if m == null or not m.active or m.hidden:
				continue
			var key: int = p.index * 1000 + m.actor_id
			var inside: bool = p.contains_point(m.obj_x, m.obj_y)
			var was: bool = _effect_inside.get(key, false)
			if inside == was:
				continue
			_effect_inside[key] = inside
			var ctx := interaction.run_poly(p.index, EV_ENTER if inside else EV_LEAVE)
			if ctx != null:
				ctx.effect_actor = m.actor_id

## R37: RAMKIN's gate. The original blocks Rincewind only by the EFFECT polygon's "entered" script (WALK to where he already is,
## while global 352 is 0), which stops him once; clicking on from inside the polygon walks him through the shut gate. With the fix
## he cannot be inside the polygon at all while the gate is shut: he is put back where he last was outside it.
const GATE_GLOBAL := 352
const GATE_POLY := 40
var _gate_last := Vector2i(-1, -1)

func _ramkin_gate() -> void:
	if info == null or not TinselFixes.on(TinselFixes.GATE_SHUT) or info.name.to_upper() != "RAMKIN.SCN":
		return
	if host.globals[GATE_GLOBAL] != 0 or info.polygons.size() <= GATE_POLY:
		_gate_last = Vector2i(-1, -1)
		return
	var p: TinselSceneTables.Polygon = info.polygons[GATE_POLY]
	var m := host.movers.get_mover(TinselMoverSystem.LEAD_ACTOR)
	if p.type != TinselSceneTables.TYPE_EFFECT or m == null or not m.active:
		return
	if not p.contains_point(m.obj_x, m.obj_y):
		_gate_last = Vector2i(m.obj_x, m.obj_y)
	elif _gate_last.x >= 0:
		host.movers.stop_walk(m, null)
		host.movers.position_mover(m, _gate_last.x, _gate_last.y)

func faults() -> PackedStringArray:
	var out := PackedStringArray()
	for c in scheduler.contexts:
		if c.state == TinselVmContext.State.FAULTED:
			out.append(c.error_text)
	return out

## Runs a due CONVERSE (event 7) and shows the conversation window again once that script has finished.
var _calc_run := false

func _poly_tag(poly: int) -> int:
	if poly >= 0 and poly < info.polygons.size():
		return info.polygons[poly].id
	return -1

func _conversation_tick() -> void:
	var h := host
	if not h.conv_request.is_empty():
		h.conv_request = {}
		var ctx: TinselVmContext = null
		var actor: int = h.conv_origin.get("actor", 0)
		var poly: int = h.conv_origin.get("poly", -1)
		if actor != 0:
			ctx = interaction.run_actor(actor, 7)
		elif poly >= 0:
			ctx = interaction.run_poly(poly, 7)
		h.conv_ctx = ctx
		h.inventory_open = 0
		# S40 (sheet R89): CITYGATE's guard (tags 373/374) opens the hero calculator from his first CONVERSE run while global 128
		# is 148. That run never ends the conversation, so the topic window came back, and the next click of any icon ran the
		# calculator again (a loop you could not leave). The conversation now ends with the calculator, with no topic window.
		_calc_run = ctx != null and h.conv_icon == -2 and poly >= 0 and h.globals[128] == 148 and info.name.to_upper() == "CITYGATE.SCN" \
				and TinselFixes.on(TinselFixes.HERO_CALC_ENDS_CONVERSATION) and _poly_tag(poly) in [373, 374]
		if ctx == null:
			h.conv_active = false
		elif actor == 0 and h.control_on and TinselFixes.on(TinselFixes.CONVERSE_CONTROL):
			# R34: a polygon's CONVERSE script runs with the player's control taken (PolyTinselProcess take-control flag,
			# Control(CONTROL_ON) afterwards); the apprentices' answers in UNIGARD are such scripts. The flag's value for
			# CONVERSE (ConvAction) is from memory of dialogs.cpp: UNVERIFIED, but it matches the original's behaviour.
			h.control_on = false
			h.conv_took_control = true
		return
	if h.conv_took_control and (h.conv_ctx == null or h.conv_ctx.is_finished()):
		h.conv_took_control = false
		if h.scene_request.is_empty():
			h.control_on = true
	if _calc_run and h.conv_ctx != null and h.conv_ctx.is_finished():
		_calc_run = false
		h.conv_ctx = null
		h.conv_active = false
		h.inventory_open = 0
		h.conv_request = {}
		return
	if h.conv_active and h.inventory_open != 3 and h.control_on and h.scene_request.is_empty():
		if h.conv_ctx == null or h.conv_ctx.is_finished():
			h.conv_ctx = null
			h.inventory_open = 3
