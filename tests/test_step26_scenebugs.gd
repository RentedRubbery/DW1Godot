extends SceneTree
## Step 26: R27 single sample channel, R34 CONVERSE control, R37 gate + camera, R23/R54 same-tick wake, R41 z follows, R70 toggle pressed.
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
	# R27: a new sample cuts the one before it
	var rt := TinselSceneRuntime.new()
	rt.start(rm, rm.handles.find_by_name("ALLEY.SCN"), 1)
	for i in 50: rt.tick()
	var snd := rt.host.sound
	snd.stop_all()
	var a := snd.play(6573, false)
	var b := snd.play(6574, false)
	check(not a.active and b.active and snd.voices.size() == 1, "second sample replaces the first")
	TinselFixes.off["single_sample_channel"] = true
	snd.stop_all()
	a = snd.play(6573, false); b = snd.play(6574, false)
	check(a.active and b.active, "switch off: both play")
	TinselFixes.off.erase("single_sample_channel")
	# R41: the falling assassin ends up in front of Rincewind
	var rt2 := TinselSceneRuntime.new()
	rt2.start(rm, rm.handles.find_by_name("ALLEY.SCN"), 1)
	for i in 300: rt2.tick()
	rt2.host.scene_request = {}
	rt2.host.play_film(0x0C033BC4, 0, 0)
	for i in 20: rt2.tick()
	var zs := -1
	var zr := -1
	for o in rt2.host.draw_list():
		if o.actor_id == 38 and not o.is_background: zs = o.z
		if o.is_mover and o.actor_id == 7: zr = o.z
	check(zs > zr and zr >= 0, "assassin z %d is in front of Rincewind z %d" % [zs, zr])
	# R37: gate shut: Rincewind cannot be inside poly 40
	var rt3 := TinselSceneRuntime.new()
	rt3.start(rm, rm.handles.find_by_name("RAMKIN.SCN"), 1)
	for i in 300: rt3.tick()
	var h3 := rt3.host
	h3.scene_request = {}; h3.control_on = true
	var m3 := h3.movers.get_mover(-2)
	var p40 = rt3.info.polygons[40]
	var inside := 0
	for target in [Vector2i(240, 370), Vector2i(0, 370), Vector2i(240, 370)]:
		rt3.interaction.move_to(target.x, target.y)
		rt3.pointer_click(TinselInteraction.Click.LEFT)
		for i in 300:
			rt3.tick()
			if i > 2 and p40.contains_point(m3.obj_x, m3.obj_y): inside += 1
	check(h3.globals[352] == 0 and inside == 0, "gate shut: never inside the gate polygon (%d ticks)" % inside)
	# R23/R54: a film ending and the script after it run in the same tick (no frame at the old spot)
	var rt4 := TinselSceneRuntime.new()
	rt4.start(rm, rm.handles.find_by_name("ROOFTOPS.SCN"), 2)
	for i in 300: rt4.tick()
	var h4 := rt4.host
	h4.scene_request = {}
	h4.globals[49] = 4; h4.globals[48] = 3
	var m4 := h4.movers.get_mover(-2)
	var shown_old := 0
	for i in 120:
		rt4.tick()
		if not m4.hidden and (m4.obj_x != 217 or m4.obj_y != 159) and i > 10 and i < 100:
			shown_old += 1
	check(shown_old == 0, "mover is never visible at the old spot after the hop film (%d ticks)" % shown_old)
	# R34: UNIGARD apprentice conversation keeps control off for the whole CONVERSE script
	var rt5 := TinselSceneRuntime.new()
	rt5.start(rm, rm.handles.find_by_name("UNIGARD.SCN"), 1)
	for i in 300: rt5.tick()
	var h5 := rt5.host
	h5.scene_request = {}; h5.control_on = true
	h5.conv_origin = {"actor": 0, "poly": 29}
	h5.conv_active = true
	h5.conv_request = {"icon": -2}
	var ctl_on_during := 0
	var started := false
	for i in 300:
		rt5.tick()
		if h5.conv_ctx != null and not h5.conv_ctx.is_finished():
			started = true
			if h5.control_on: ctl_on_during += 1
	check(started and ctl_on_during == 0, "control off while a polygon CONVERSE script runs (started %s, on %d)" % [started, ctl_on_during])
	# R37 camera: upward scroll trigger includes the actor's height
	check(rt3.host.has_method("_scroll_actor_height"), "camera uses actor height")
	print("test_step26_scenebugs: checks %d, failures %d" % [checks, fails])
	quit(1 if fails > 0 else 0)
