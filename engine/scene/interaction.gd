class_name TinselInteraction
extends RefCounted

## Pointer, tags and clicks for a running scene.
##
## Tinsel 1 script-visible event codes (EVENT() return values), read from the
## real polygon/actor scripts: POINTED 0, WALKTO 1, ACTION 2, LOOK 3.
## Pointing at a tag runs its script with POINTED (it normally calls PRINTTAG);
## clicks run it with WALKTO / LOOK / ACTION. A left click on bare ground
## walks the lead actor there. Input is ignored while CONTROL is off.
##
## Unverified (no events.cpp / cursor.cpp in the source set): the exact
## original gesture mapping (here: left = WALKTO, double left = ACTION,
## right = LOOK), tag priority beyond "first polygon in table order",
## tagged-actor hit-testing, and idle/double-click timing.

const EV_POINTED := 0
const EV_WALKTO := 1
const EV_ACTION := 2
const EV_LOOK := 3
const DOUBLE_CLICK_TICKS := 8 ## fallback window when CLICK_DELAY is off (assumed)
## Original: Config::_dclickSpeed = DOUBLE_CLICK_TIME = 10 (ScummVM config.h, "10 @ 18Hz = .55 sec"); AllowDclick waits
## _dclickSpeed+1 ticks before a single left click acts. Whether the original tick is 18 Hz or 24 Hz is unverified;
## we use 11 ticks of our 24 Hz clock (~0.46 s).
const DCLICK_WAIT_TICKS := 11

enum Click { LEFT, RIGHT, DOUBLE }

var rt: TinselSceneRuntime
var cursor: Vector2i = Vector2i(160, 100)
var pointed: int = -1 ## polygon index of the tag under the cursor, or -1
var pointed_actor: int = 0 ## tagged actor under the cursor, or 0
var _point_ctx: TinselVmContext
var _walk_holder: TinselVmContext
var _last_left_tick: int = -1000
var _pending_left_tick: int = -1 ## tick of a left click still waiting out the double-click window, or -1
var _pending_left_pos: Vector2i
var events_sent: Array[Dictionary] = [] ## {tick, event, poly}, for tests and debugging

func _init(p_rt: TinselSceneRuntime) -> void:
	rt = p_rt
	_walk_holder = TinselVmContext.new(PackedByteArray(), "click-walk")
	_walk_holder.state = TinselVmContext.State.HALTED

## Topmost clickable polygon at (x, y): enabled TAG or EXIT, first in table order.
func hit_test(x: int, y: int) -> int:
	var h := rt.host
	for p in rt.info.polygons:
		if p.type != TinselSceneTables.TYPE_TAG and p.type != TinselSceneTables.TYPE_EXIT:
			continue
		if p.script_handle == 0:
			continue
		if not h.is_tag_enabled(p):
			continue
		if p.contains_point(x, y):
			return p.index
	return TinselPathWorld.NOPOLY

## Tagged actor under (x, y) in world coordinates (see TinselSceneHost.actor_at).
func actor_hit(x: int, y: int) -> int:
	return rt.host.actor_at(x, y)

func move_to(x: int, y: int) -> void:
	# world coordinates (the runtime adds the scroll offset), so clamp to the background, not to one screen
	var bg := rt.host._bg_size()
	cursor = Vector2i(clampi(x, 0, maxi(319, bg.x - 1)), clampi(y, 0, maxi(199, bg.y - 1)))
	rt.host.cursor = cursor
	if not rt.host.input_on():
		_unpoint()
		return
	var screen := cursor - rt.host.scroll
	rt.inventory_ui.point(screen)
	if rt.inventory_ui.contains(screen) or (rt.host.inventory_open != 0 and TinselFixes.on(TinselFixes.INV_NO_ROLLOVER)):
		_unpoint() # the window covers the scene (R72: and while a window is open the scene's tags stay quiet)
		return
	var act := actor_hit(cursor.x, cursor.y)
	var hit := TinselPathWorld.NOPOLY if act != 0 else hit_test(cursor.x, cursor.y)
	if hit == pointed and act == pointed_actor:
		return
	_unpoint()
	pointed = hit
	pointed_actor = act
	if act != 0:
		rt.host.printed_tag = {"actor": act, "text": rt.host.actor_tag_text(act)}
	elif hit != TinselPathWorld.NOPOLY:
		_point_ctx = run_poly(hit, EV_POINTED)

func _unpoint() -> void:
	if _point_ctx != null and not _point_ctx.is_finished():
		_point_ctx.state = TinselVmContext.State.HALTED
	_point_ctx = null
	if not rt.host.printed_tag.has("object"):
		rt.host.printed_tag = {}
	pointed = TinselPathWorld.NOPOLY
	pointed_actor = 0

## Called once per game tick: lets a waiting single left click act once the double-click window has passed.
func tick() -> void:
	if _pending_left_tick < 0 or rt.scheduler.tick_count - _pending_left_tick < DCLICK_WAIT_TICKS:
		return
	_pending_left_tick = -1
	var keep := cursor
	cursor = _pending_left_pos
	_click_now(Click.LEFT)
	cursor = keep

## Returns what the click did: "event", "walk", "pending" or "ignored".
func click(kind: int) -> String:
	var h := rt.host
	if kind == Click.LEFT or kind == Click.DOUBLE:
		h.left_events += 1 # cuts speech short even while control is off
	if kind == Click.RIGHT and TinselFixes.on(TinselFixes.ESCAPE_SKIP) and not h.input_on() and h.escapable_running():
		h.press_escape() # right click = the original's Escape while a skippable sequence is running; otherwise it stays LOOK
		return "escape"
	if TinselFixes.on(TinselFixes.CLICK_DELAY):
		if kind == Click.LEFT:
			if not h.input_on():
				return "ignored"
			if not _click_needs_wait():
				return _click_now(kind) # bare ground (or a click that shuts a window): walk at once
			_pending_left_tick = rt.scheduler.tick_count
			_pending_left_pos = cursor
			return "pending"
		if kind == Click.DOUBLE:
			_pending_left_tick = -1 # the double click replaces the first click
	return _click_now(kind)

## Only clicks that could turn out to be the first half of a double click wait: those on an actor, a hotspot or a window.
func _click_needs_wait() -> bool:
	var ui := rt.inventory_ui
	var screen := cursor - rt.host.scroll
	if ui.is_open():
		return ui.contains(screen)
	if actor_hit(cursor.x, cursor.y) != 0:
		return true
	return hit_test(cursor.x, cursor.y) != TinselPathWorld.NOPOLY

func _click_now(kind: int) -> String:
	var h := rt.host
	if not h.input_on():
		return "ignored"
	var ui := rt.inventory_ui
	if kind == Click.DOUBLE and not TinselFixes.on(TinselFixes.CLICK_DELAY) and ui.guard_double_click():
		return "inventory" if ui.double_click_use() else "ignored"
	if ui.is_open():
		var inv_used := ui.click(kind, cursor - h.scroll)
		if inv_used:
			_unpoint()
			return "inventory"
	var ev := EV_WALKTO
	match kind:
		Click.RIGHT:
			ev = EV_LOOK
		Click.DOUBLE:
			ev = EV_ACTION
		_:
			var now := rt.scheduler.tick_count
			if not TinselFixes.on(TinselFixes.CLICK_DELAY) and now - _last_left_tick <= DOUBLE_CLICK_TICKS:
				ev = EV_ACTION
				_last_left_tick = -1000
			else:
				_last_left_tick = now
	var act := actor_hit(cursor.x, cursor.y)
	var hit := TinselPathWorld.NOPOLY if act != 0 else hit_test(cursor.x, cursor.y)
	if act != 0:
		run_actor(act, ev)
		return "event"
	if hit != TinselPathWorld.NOPOLY:
		run_poly(hit, ev)
		return "event"
	if ev == EV_WALKTO:
		var m := h.movers.get_mover(TinselMoverSystem.LEAD_ACTOR)
		if m != null and m.active:
			h.movers.get_token(m, _walk_holder)
			h.movers.set_actor_dest(m, cursor.x, cursor.y, false, 0)
			return "walk"
	return "ignored"

func run_poly(poly: int, ev: int) -> TinselVmContext:
	var p: TinselSceneTables.Polygon = rt.info.polygons[poly]
	var handle := p.script_handle
	var egg := TinselAdditions.swear_handle(rt.info.name, p.id, ev) # addition 8: the swear easter egg watches clicks in FINALE
	if egg != 0:
		handle = egg
	var ctx := rt.spawn_context(handle, "%s poly %d event %d" % [rt.info.name, poly, ev], 0)
	if ctx == null:
		return null
	ctx.event = ev
	ctx.poly = poly
	events_sent.append({"tick": rt.scheduler.tick_count, "event": ev, "poly": poly})
	return ctx

func run_actor(actor: int, ev: int) -> TinselVmContext:
	var handle := rt.host.tagged_actor_script(actor)
	var ctx := rt.spawn_context(handle, "%s actor %d event %d" % [rt.info.name, actor, ev], actor)
	if ctx == null:
		return null
	ctx.event = ev
	events_sent.append({"tick": rt.scheduler.tick_count, "event": ev, "poly": -1, "actor": actor})
	return ctx
