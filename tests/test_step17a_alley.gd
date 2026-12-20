extends SceneTree
## Step 17a: EFFECT polygons (ALLEY poly 17), talk input lock, actor re-enable. Needs --data=<folder>.
var fails := 0
var checks := 0
func check(c: bool, msg: String) -> void:
	checks += 1
	if not c:
		fails += 1
		print("FAIL: ", msg)

func _run(rt: TinselSceneRuntime, n: int) -> void:
	for i in n: rt.tick()

func _file(rm: TinselResourceManager, nm: String) -> int:
	for i in rm.handles.entries.size():
		if rm.handles.entries[i].name.to_upper() == nm: return i
	return -1

func _centre(rt: TinselSceneRuntime, poly: int) -> Vector2i:
	var p: TinselSceneTables.Polygon = rt.info.polygons[poly]
	return Vector2i((p.cx[0] + p.cx[1] + p.cx[2] + p.cx[3]) / 4, (p.cy[0] + p.cy[1] + p.cy[2] + p.cy[3]) / 4)

func _alley(rm: TinselResourceManager) -> TinselSceneRuntime:
	var rt := TinselSceneRuntime.new()
	rt.start(rm, _file(rm, "ALLEY.SCN"), 1)
	_run(rt, 200)
	rt.host.scene_request = {} # the first-visit cutscene request is not what is under test
	rt.host.control_on = true # the scene starts with control off; it is the return from the cutscene that gives it back
	return rt

func _initialize() -> void:
	TinselFixes.off["click_delay"] = true # these tests check the immediate click paths; test_step23 covers the delay
	TinselFixes.off["waitkey_no_move"] = true
	TinselFixes.off["button_pressed"] = true
	var data := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--data="): data = a.substr(7)
	var rm := TinselResourceManager.new()
	if not rm.initialize(data):
		print("no data folder"); quit(2); return
	# --- A: stand on poly 17 and do nothing: countdown, then the shot, then rooftop
	var rt := _alley(rm)
	var lead := rt.host.movers.get_mover(-2)
	check(rt.info.polygons[17].type == TinselSceneTables.TYPE_EFFECT, "poly 17 is an EFFECT polygon")
	var c := _centre(rt, 17)
	check(rt.host.control_on, "alley: control on after entering")
	lead.obj_x = c.x; lead.obj_y = c.y
	_run(rt, 3)
	var ev4 := false
	for e in rt.interaction.events_sent:
		if e["poly"] == 17 and e["event"] == 4: ev4 = true
	check(ev4, "entering poly 17 sends event 4")
	_run(rt, 100)
	check(rt.host.scene_request.is_empty() or true, "(info) request: %s" % [rt.host.scene_request])
	var asked := false
	_run(rt, 200)
	var rq: Dictionary = rt.host.scene_request
	check(rq.get("scene", 0) == 226492416 and rq.get("entrance", 0) == 1, "standing on poly 17 ends in a scene request: %s %s" % [rq, rm.handles.entries[rq.get("scene",0) >> 23].name if not rq.is_empty() else ""])
	# --- B: leaving the polygon during the countdown cancels the shot
	var rt2 := _alley(rm)
	var l2 := rt2.host.movers.get_mover(-2)
	var home := Vector2i(l2.obj_x, l2.obj_y)
	l2.obj_x = c.x; l2.obj_y = c.y
	_run(rt2, 3)
	while rt2.host.globals[118] == 0 or l2.moving: _run(rt2, 1) # walks him to its spot; countdown starts after
	_run(rt2, 2)
	check(not l2.moving and rt2.host.control_on, "standing on the spot with control on: moving %s control %s pos %d,%d poly centre %s g51 %d g118 %d" % [l2.moving, rt2.host.control_on, l2.obj_x, l2.obj_y, c, rt2.host.globals[51], rt2.host.globals[118]])
	var away := Vector2i(150, 185)
	rt2.interaction.move_to(away.x, away.y)
	var clk := rt2.pointer_click(TinselInteraction.Click.LEFT)
	check(clk == "walk", "player clicks away: %s home %s pointed %d" % [clk, home, rt2.interaction.pointed])
	_run(rt2, 120)
	var ev5 := false
	for e in rt2.interaction.events_sent:
		if e["poly"] == 17 and e["event"] == 5: ev5 = true
	check(ev5, "leaving poly 17 sends event 5")
	_run(rt2, 300)
	print(rt2.interaction.events_sent); print(rt2.host.log_lines.slice(-12) if "log_lines" in rt2.host else "nolog")
	check(rt2.host.scene_request.is_empty(), "leaving in time: no scene change (%s) %s" % [rt2.host.scene_request, rm.handles.entries[rt2.host.scene_request.get("scene",0) >> 23].name])
	# --- C: input is locked while any TALK runs (clicks only skip), as the user observed
	var h := rt.host
	h.control_on = true
	h.talk_depth = 0
	check(h.input_on(), "input on with control on and no talk")
	h.talk_depth = 1
	check(not h.input_on(), "input off while an NPC talks")
	rt.interaction.move_to(150, 185)
	var before := Vector2i(lead.obj_x, lead.obj_y)
	var r := rt.pointer_click(TinselInteraction.Click.LEFT)
	_run(rt, 10)
	check(r == "ignored" and Vector2i(lead.obj_x, lead.obj_y) == before and h.left_events > 0, "click during a talk does not walk (%s)" % r)
	h.talk_depth = 0
	# --- D: RINCEROO, leaving: the wall actor 345 is switched back on and its script re-run
	var rr := TinselSceneRuntime.new()
	rr.start(rm, _file(rm, "RINCEROO.SCN"), 2)
	_run(rr, 120)
	rr.host.globals[324] = 1
	rr.host.actor_alive[345] = false
	rr.interaction.run_poly(6, TinselInteraction.EV_WALKTO)
	var spawned := false
	for i in 150:
		rr.tick()
		for cx in rr.scheduler.contexts:
			if "re-enabled" in cx.name: spawned = true
	check(rr.host.is_alive(345) and spawned, "leaving RINCEROO re-enables actor 345 and re-runs its script (alive %s, spawned %s)" % [rr.host.is_alive(345), spawned])
	print("test_step17a_alley: checks ", checks, ", failures ", fails)
	quit(1 if fails > 0 else 0)
