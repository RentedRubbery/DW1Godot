class_name TinselSession
extends RefCounted

## The running game: owns the current scene and moves between scenes.
##
##  * NEWSCENE(scene, entrance, transition) (also UNHOOKSCENE): the old scene is thrown away and the
##    new one started; globals, inventory, held object, hook and the music player carry over.
##    The transition argument: 1 (TRANS_CUT) is an instant cut; 0 (default) and 2 (fade) fade out, change, fade in
##    when `fade_mode` is on (play_scene turns it on; tests leave it off so changes stay instant).
##  * SAVESCENE ... NEWSCENE: the old scene is kept frozen, scripts and all. RESTORESCENE in the
##    new scene throws it away and thaws the frozen one, whose script then continues right after
##    its NEWSCENE call. (The original saved and restored the process list in a save area;
##    freezing the live scene gives the same result for what the scripts do. Inferred from how
##    the scripts use the three calls, e.g. ALSHOP: SAVESCENE; NEWSCENE(CUTALSHO) ... RESTORESCENE.)
##  * One saved scene at a time (a second SAVESCENE replaces the first).
##
## Unverified: what the original does with sound effects/music at a change (we stop effects and
## keep a looping tune that the next scene asks for again), and the transition effects.

signal scene_changed(runtime: TinselSceneRuntime)

## Screen fades between scenes. The step tables are ScummVM's faders.cpp (multiplier / 0x10000, one step per
## 1/24 s tick): FadeOutFast, FadeOutMedium, FadeInFast, FadeInMedium.
## UNVERIFIED: that DW1's default transition fades at all (data: 329 NEWSCENE calls pass 0, 13 pass 1 = cut,
## none pass 2), which table the original uses, and whether there is a pause between the two halves.
enum FadeMode { OFF, FAST, MEDIUM }
enum Phase { NONE, OUT, HOLD, IN, WAIT }
const OUT_FAST := [0xd000, 0xa000, 0x7000, 0x4000, 0x1000, 0]
const OUT_MEDIUM := [0xea00, 0xd000, 0xb600, 0x9c00, 0x8200, 0x6800, 0x4e00, 0x3400, 0x1a00, 0]
const IN_FAST := [0, 0x1000, 0x4000, 0x7000, 0xa000, 0xd000, 0x10000]
const IN_MEDIUM := [0, 0x1a00, 0x3400, 0x4e00, 0x6800, 0x8200, 0x9c00, 0xb600, 0xd000, 0xea00, 0x10000]
const TRANS_DEF := 0
const TRANS_CUT := 1
const TRANS_FADE := 2

var fade_mode: int = FadeMode.OFF
var hold_ticks: int = 3 ## black ticks between the fade out and the fade in (a guess at the original's load pause)
## Ticks the old picture stays up between a scene asking for NEWSCENE and the new scene appearing, when there is no fade (a
## cut, or fades off). 0 = instant (tests). MEASURED, NOT FROM SOURCE: lining the DOS/ScummVM intro up with this engine's,
## every scene change in the original takes a constant ~0.25-0.3 s (6-7 ticks) longer whatever the scene's own length (the
## fit of scene length: original = 1.006 x ours + 0.25 s over five scenes), which added up to 11 s over the intro.
## What the original spends it on is not known; the old picture is simply held (scripts stopped).
var cut_latency: int = 0
var fade_on_restore: bool = true ## RESTORESCENE (back from a cutscene) fades too; unverified
var brightness: float = 1.0 ## 0..1 multiplier the renderer applies to the whole picture
var phase: int = Phase.NONE
var _step: int = 0
var _hold_left: int = 0
var _pending: Dictionary = {} ## {"kind": "new"|"restore", "req": request}

## Scene hopper (see TinselSceneHopper): F10 freezes the scene you are in and opens the map; F10 again thaws it.
## Kept apart from `saved`, because the hopper's own SAVESCENE-style entries use that slot.
var hopper_index := -1 ## file index of the installed hopper, -1 = not available
var hopper_origin: TinselSceneRuntime
var hopper_music := {}

var rm: TinselResourceManager
var credits: TinselCredits ## addition 14: the credits director, while it runs
var credits_done := false
var splash_wanted := false ## addition 23: the hand-over to TITLE waits while the front end shows the splash (it clears this)
var runtime: TinselSceneRuntime
var saved: TinselSceneRuntime
var saved_music := {} ## {handle, loop} of the tune playing when the scene was frozen
var errors: PackedStringArray = PackedStringArray()
var changes: Array = [] ## history of [from, to, entrance] for tests and the debug overlay

## Start in a given scene file (the harness / tests).
func start(p_rm: TinselResourceManager, file_index: int, entrance: int) -> bool:
	rm = p_rm
	runtime = TinselSceneRuntime.new()
	if not runtime.start(rm, file_index, entrance):
		errors.append_array(runtime.errors)
		return false
	scene_changed.emit(runtime)
	return true

## Load an original DOS save (SG.n). Restores the scene, globals, mover positions, actor
## visibility, dead polygons and music. NOT restored (not decoded yet): running scripts,
## inventory, held item, timers, hook scene. Returns false and fills `errors` on failure.
func load_dos_save(p_rm: TinselResourceManager, save: TinselDosSave) -> bool:
	rm = p_rm
	notes.clear()
	if not save.ok:
		errors.append(save.error)
		return false
	var fi := resolve_save_scene(rm, save)
	if fi < 0:
		errors.append("save names scene handle 0x%X which is not a scene file" % save.scene_handle)
		return false
	if not start(rm, fi, -1):
		return false
	var h := runtime.host
	for i in mini(save.globals.size(), h.globals.size()):
		h.globals[i] = save.globals[i]
	for box in save.inventories:
		h.inventory[box] = save.inventories[box].duplicate()
	# Actor tags are not in the save format we parse (TAGACTOR(8, "Luggage") ran in RINCEROO when the Luggage
	# started following). Inferred: the Luggage is taggable once RINCEROO's global 383 has gone back to 0
	# and the Luggage holds something. UNVERIFIED heuristic.
	if h.globals.size() > 383 and h.globals[383] == 0 and not h.inventory[1].is_empty():
		h.actor_tags[8] = {"text": 5883, "where": 1}
		notes.append("Luggage tag restored by inference (g383 == 0 and Luggage not empty)")
	for m in save.movers:
		if m["active"] and m["actor"] > 0:
			var mv := h.movers.get_mover(m["actor"])
			if mv != null:
				h.movers.stand(mv, m["x"], m["y"], 0)
	h.save_scroll = Vector2i(save.scroll_left, save.scroll_top)
	h.scroll = h.save_scroll
	if save.format == "scummvm":
		# handles into DW.SCN (tunes, films) belong to ScummVM's copy of the data and do not line up with this one
		if save.midi_handle != 0:
			notes.append("tune not restored: ScummVM save handle 0x%X is not valid for this data set" % save.midi_handle)
	elif save.midi_handle != 0:
		h.music.play(save.midi_handle, save.midi_loop)
	return true

var notes: Array[String] = []

## Scene file for a save. DOS saves come from this data set, so the handle is used as is. A ScummVM save may come
## from a different release whose file order differs: if the background handle does not match the named scene, look
## at neighbouring scene files (+-3) for the background whose offset is closest (within 0x200).
func resolve_save_scene(p_rm: TinselResourceManager, save: TinselDosSave) -> int:
	var fi := TinselHandleTable.handle_index(save.scene_handle)
	var n := p_rm.handles.entries.size()
	if fi < 0 or fi >= n:
		return -1
	if save.format != "scummvm":
		return fi if p_rm.handles.entries[fi].name.to_upper().ends_with(".SCN") else -1
	var want := TinselHandleTable.handle_offset(save.background_handle)
	var best := -1
	var best_d := 0x201
	for c in range(maxi(1, fi - 3), mini(n, fi + 4)):
		if not p_rm.handles.entries[c].name.to_upper().ends_with(".SCN"):
			continue
		var info := TinselSceneLoader.load_scene_info(p_rm, c)
		if info == null or info.background == null:
			continue
		var d: int = absi(TinselHandleTable.handle_offset(info.background.film_handle) - want)
		if d < best_d:
			best_d = d
			best = c
	if best >= 0 and best != fi:
		notes.append("scene index remapped %d -> %d (%s): background offset differs by 0x%X, so the save is from a different data release" % [fi, best, p_rm.handles.entries[best].name, best_d])
	return best if best >= 0 else (fi if p_rm.handles.entries[fi].name.to_upper().ends_with(".SCN") else -1)

## Start a new game the way the original does: DW.SCN's master script declares everything
## and ends in a NEWSCENE, which names the first scene.
func start_game(p_rm: TinselResourceManager) -> bool:
	rm = p_rm
	var req := find_start_request(rm)
	if req.is_empty():
		errors.append("DW.SCN has no NEWSCENE")
		return false
	return start(rm, TinselHandleTable.handle_index(req["scene"]), req["entrance"])

## The first NEWSCENE of DW.SCN's master script, found by decoding it: {scene, entrance, transition}.
static func find_start_request(p_rm: TinselResourceManager) -> Dictionary:
	var fi := p_rm.handles.find_by_name("DW.SCN")
	if fi < 0:
		return {}
	var cf := p_rm.get_chunk_file(fi)
	for chunk in cf.chunks:
		if chunk.name != "PCODE":
			continue
		var ins := TinselPCodeDisassembler.disassemble(cf.payload(chunk), 0, false, [])
		for i in ins.size():
			if ins[i].opcode == TinselPCodeDisassembler.OP_LIBCALL and TinselDw1Library.name_of(ins[i].operand) == "NEWSCENE" and i >= 3:
				var v: Array = []
				for k in range(i - 3, i):
					v.append(_const_of(ins[k]))
				if v.has(null):
					continue
				return {"scene": v[0] & 0xFFFFFFFF, "entrance": v[1], "transition": v[2]}
	return {}

static func _const_of(ins: TinselPCodeDisassembler.Instruction) -> Variant:
	match ins.opcode:
		1, 42: return ins.operand # IMM
		2: return 0
		3: return 1
		4: return -1
	return null

## Addition 14: start the improved credits (ENDGAME's NEWSCENE to CREDITS.SCN, or a later menu button).
func begin_credits() -> bool:
	credits = TinselCredits.new(self)
	if not credits.start():
		errors.append_array(credits.errors)
		credits = null
		return false
	return true

func is_fading() -> bool:
	return phase != Phase.NONE

## Fade the first picture of a game / a loaded save in from black.
func begin_fade_in() -> void:
	if fade_mode != FadeMode.OFF:
		phase = Phase.IN
		_step = 0
		brightness = 0.0

func _table(out: bool) -> Array:
	if fade_mode == FadeMode.MEDIUM:
		return OUT_MEDIUM if out else IN_MEDIUM
	return OUT_FAST if out else IN_FAST

func tick() -> void:
	if credits != null and credits.active:
		credits.tick()
		if credits_done:
			credits_done = false
			credits = null
			start(rm, rm.handles.find_by_name("TITLE.SCN"), 1) # back to the title screen
			begin_fade_in()
		return
	match phase:
		Phase.OUT:
			# the old scene is held still while it fades; the change happens when the picture is black
			var t := _table(true)
			brightness = float(t[_step]) / 65536.0
			_step += 1
			if _step >= t.size():
				_do_pending()
				_hold_left = hold_ticks
				brightness = 0.0
				phase = Phase.HOLD if hold_ticks > 0 else Phase.IN
				_step = 0
		Phase.WAIT:
			_hold_left -= 1
			if _hold_left <= 0:
				phase = Phase.NONE
				_do_pending()
				_tick_scene() # the new scene's first tick now, so its first picture is the one on screen (no black frame)
		Phase.HOLD:
			_hold_left -= 1
			if _hold_left <= 0:
				phase = Phase.IN
				_step = 0
		Phase.IN:
			var t2 := _table(false)
			brightness = float(t2[_step]) / 65536.0
			_step += 1
			if _step >= t2.size():
				phase = Phase.NONE
				brightness = 1.0
			_tick_scene()
		_:
			_tick_scene()

func _tick_scene() -> void:
	runtime.tick()
	var h := runtime.host
	if h.restart_requested: # RESTARTGAME (credits): back to the very start, with fresh globals
		h.restart_requested = false
		start_game(rm)
		return
	if h.credits_requested: # addition 14
		h.credits_requested = false
		begin_credits()
		return
	var req_kind := ""
	if not h.scene_request.is_empty():
		req_kind = "new"
	elif h.restore_requested:
		req_kind = "restore"
	if req_kind == "":
		return
	if req_kind == "new" and TinselAdditions.sound_tail_hold(h.scene_label, h, h.sound_tail_held):
		h.sound_tail_held += 1 # addition 21: the picture carries on while the sound finishes
		return
	if req_kind == "new" and _splash_hold(h):
		return
	var fades := fade_mode != FadeMode.OFF and phase == Phase.NONE
	if req_kind == "new":
		fades = fades and int(h.scene_request.get("transition", 0)) != TRANS_CUT
	else:
		fades = fades and fade_on_restore
	if not fades:
		_pending = {"kind": req_kind}
		if req_kind == "new" and cut_latency > 0 and phase == Phase.NONE:
			phase = Phase.WAIT
			_hold_left = cut_latency
			return
		_do_pending()
		return
	_pending = {"kind": req_kind}
	phase = Phase.OUT
	_step = 0

## Addition 23: true while the hand-over to TITLE.SCN waits for the splash screen (first time only, and only with a front end).
func _splash_hold(h: TinselSceneHost) -> bool:
	if splash_wanted:
		return true
	if not TinselSplash.front_end or TinselSplash.done or not TinselAdditions.on(TinselAdditions.TITLE_SPLASH):
		return false
	var fi := TinselHandleTable.handle_index(int(h.scene_request.get("scene", 0)))
	if fi < 0 or fi >= rm.handles.entries.size() or rm.handles.entries[fi].name.to_upper() != "TITLE.SCN":
		return false
	splash_wanted = true
	return true

func _do_pending() -> void:
	var kind: String = _pending.get("kind", "")
	_pending = {}
	var h := runtime.host
	if kind == "new" and not h.scene_request.is_empty():
		_new_scene(h.scene_request)
	elif kind == "restore" and h.restore_requested:
		_restore()


func _new_scene(req: Dictionary) -> void:
	var old := runtime
	var h := old.host
	var handle: int = req["scene"]
	var fi := TinselHandleTable.handle_index(handle)
	var fresh := TinselSceneRuntime.new()
	var ok := fi >= 0 and fi < rm.handles.entries.size() and rm.handles.entries[fi].name.to_upper().ends_with(".SCN")
	var entrance := int(req["entrance"])
	if ok and in_hopper():
		# The hopper's list comes from an older build: an entrance that scene no longer has falls back to its first one.
		var si := TinselSceneLoader.load_scene_info(rm, fi)
		if si != null and not si.entrances.is_empty():
			var found := false
			for e in si.entrances:
				found = found or e.number == entrance
			if not found:
				notes.append("hopper: %s has no entrance %d, used %d" % [si.name, entrance, si.entrances[0].number])
				entrance = si.entrances[0].number
				req = req.duplicate()
				req["entrance"] = entrance
	if ok:
		ok = fresh.start(rm, fi, entrance, PackedInt32Array(), true, h)
	if not ok:
		errors.append("NEWSCENE(0x%X, %d) failed: %s" % [handle, req["entrance"], "; ".join(fresh.errors) if not fresh.errors.is_empty() else "not a scene file"])
		h.scene_request = {}
		h.scene_released = true # the script carries on in the scene it was in
		return
	h.sound.stop_all() # sound effects do not follow you (unverified)
	if h.save_requested:
		h.save_requested = false
		saved = old
		saved_music = {"handle": h.music.handle, "loop": h.music.loop} if h.music.is_playing() else {}
	changes.append([old.info.name, fresh.info.name, int(req["entrance"])])
	_swap(fresh)
	scene_changed.emit(runtime)

## Makes `nr` the running scene. The master (DW.SCN) script is a global process: it is not tied to a scene,
## so it moves along, and its NEWSCENE does not hold it back (the original's NewScene does not block).
func _swap(nr: TinselSceneRuntime) -> void:
	var from := runtime
	var mc := from.master_ctx
	if mc != null and from != nr:
		from.scheduler.contexts.erase(mc)
		if not nr.scheduler.contexts.has(mc):
			nr.scheduler.add(mc)
		nr.master_ctx = mc
		from.master_ctx = null
		from.host.scene_released = true
	runtime = nr

func _restore() -> void:
	var h := runtime.host
	h.restore_requested = false
	if saved == null and hopper_origin != null:
		_leave_hopper() # a scene entered from the hopper that ends with RESTORESCENE: back to where F10 was pressed
		return
	if saved == null:
		errors.append("RESTORESCENE with no saved scene")
		h.scene_released = true
		return
	var thawed := saved
	saved = null
	h.sound.stop_all()
	thawed.host.carry_from(h) # what the cutscene changed (globals, inventory...) stays changed
	thawed.host.scene_request = {}
	thawed.host.scene_released = true # the saved script's NEWSCENE returns now
	if not saved_music.is_empty():
		if not thawed.host.music.is_playing() or thawed.host.music.handle != saved_music["handle"]:
			thawed.host.music.play(saved_music["handle"], saved_music["loop"])
		saved_music = {}
	changes.append([runtime.info.name, thawed.info.name, -1])
	_swap(thawed)
	scene_changed.emit(runtime)

# ----------------------------------------------------------------- scene hopper

func hopper_available() -> bool:
	return hopper_index >= 0

func in_hopper() -> bool:
	return runtime != null and hopper_index >= 0 and runtime.info.file_index == hopper_index

## Open the hopper from anywhere, or (when already in it) go back to where you were. Only between fades.
## Returns false when nothing happened.
func toggle_hopper() -> bool:
	if hopper_index < 0 or phase != Phase.NONE:
		return false
	var h := runtime.host
	if in_hopper():
		return _leave_hopper()
	var fresh := TinselSceneRuntime.new()
	if not fresh.start(rm, hopper_index, 1, PackedInt32Array(), true, h):
		errors.append("scene hopper failed: " + "; ".join(fresh.errors))
		return false
	h.sound.stop_all()
	hopper_music = {"handle": h.music.handle, "loop": h.music.loop} if h.music.is_playing() else {}
	hopper_origin = runtime
	changes.append([runtime.info.name, fresh.info.name, 1])
	_swap(fresh)
	scene_changed.emit(runtime)
	return true

func _leave_hopper() -> bool:
	if hopper_origin == null:
		return false
	var h := runtime.host
	var thawed := hopper_origin
	hopper_origin = null
	h.sound.stop_all()
	thawed.host.carry_from(h)
	thawed.host.scene_request = {}
	thawed.host.scene_released = true
	if not hopper_music.is_empty():
		if not thawed.host.music.is_playing() or thawed.host.music.handle != hopper_music["handle"]:
			thawed.host.music.play(hopper_music["handle"], hopper_music["loop"])
		hopper_music = {}
	changes.append([runtime.info.name, thawed.info.name, -1])
	_swap(thawed)
	scene_changed.emit(runtime)
	return true
