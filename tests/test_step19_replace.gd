extends SceneTree
## Step 19: a film started on an actor replaces any other film of that actor, whatever its reel column
## (INNROOM: picking up the sheet removes the sheet actor 261). Needs --data=<folder>.
var fails := 0
var checks := 0
func check(c: bool, msg: String) -> void:
	checks += 1
	if not c:
		fails += 1
		print("FAIL: ", msg)

func _initialize() -> void:
	var data := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--data="): data = a.substr(7)
	var rm := TinselResourceManager.new()
	if not rm.initialize(data):
		print("no data folder"); quit(2); return
	var rt := TinselSceneRuntime.new()
	rt.start(rm, rm.handles.find_by_name("INNROOM.SCN"), 1)
	for i in 200: rt.tick()
	var n0 := 0
	for o in rt.host.objects:
		if o.actor_id == 261 and not o.finished: n0 += 1
	check(n0 >= 1, "sheet (actor 261) is on screen before pickup")
	rt.host.control_on = true
	rt.interaction.run_poly(15, 2)
	for i in 200: rt.tick()
	var n1 := 0
	for o in rt.host.objects:
		if o.actor_id == 261 and not o.finished: n1 += 1
	check(n1 == 0, "sheet actor removed after pickup (left: %d)" % n1)
	# R44: taking an object while holding another one puts the first back in its box
	var h := rt.host
	h.add_to_inventory(2, 208)
	h.hold_object(208)
	check(h.held_object == 208 and not h.inventory[2].has(208) and h.held_origin == 2, "net in hand, taken from box 2")
	h.hold_object(209)
	check(h.held_object == 209 and h.inventory[2].has(208), "taking the ladder-like object puts the net back in box 2: %s" % [h.inventory[2]])
	h.hold_object(-1)
	# R35: the net is not hung on RECEPTIO's wall again once it has been taken
	var sess := TinselSession.new()
	sess.start(rm, rm.handles.find_by_name("RECEPTIO.SCN"), 1)
	for i in 200: sess.tick()
	var rh := sess.runtime.host
	rh.globals[56] = 457
	rh.globals[61] = 507
	rh.control_on = true
	sess.runtime.interaction.run_poly(20, 2)
	for i in 100: sess.tick()
	check(rh.held_object == 208 and not rh.is_alive(339), "net taken from the wall")
	sess._new_scene({"scene": rm.handles.find_by_name("RECEPTIO.SCN") << 23, "entrance": 1})
	for i in 200: sess.tick()
	var rh2 := sess.runtime.host
	check(rh2.held_object == 208 and rh2.tag_enabled.get(208, true) == false, "second visit: no net on the wall (tag 208 off: %s), net still held: %d" % [rh2.tag_enabled.get(208), rh2.held_object])
	TinselFixes.off[TinselFixes.NET_RESPAWN] = true
	sess.runtime.host.globals[56] = 457 # (the fix had cleared it; a fresh faithful game never does)
	sess._new_scene({"scene": rm.handles.find_by_name("RECEPTIO.SCN") << 23, "entrance": 1})
	for i in 200: sess.tick()
	check(sess.runtime.host.tag_enabled.get(208, false) == true, "faithful mode (fix off): the net is back on the wall, as the scripts say")
	TinselFixes.off.clear()
	print("test_step19_replace: checks ", checks, ", failures ", fails)
	quit(1 if fails > 0 else 0)
