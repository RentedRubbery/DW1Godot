extends SceneTree
## Step 17b: SETTIMER/TIMER (PASTLIBR waits 20 s before the thief scene). Needs --data=<folder>.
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
	var fi := -1
	for i in rm.handles.entries.size():
		if rm.handles.entries[i].name.to_upper() == "PASTLIBR.SCN": fi = i
	var rt := TinselSceneRuntime.new()
	rt.start(rm, fi, 2)
	var h := rt.host
	for i in 5 * 24: rt.tick()
	check(h.timers.has(3), "timer 3 was set")
	check(h.timers[3]["value"] > 0, "timer 3 still running after 5 s: %s" % [h.timers.get(3)])
	check(h.globals[227] == 0, "thief scene has not started after 5 s (g227=%d)" % h.globals[227])
	check(not h.tag_enabled.get(568, false), "hiding-place tag not yet switched on")
	for i in 17 * 24: rt.tick()
	check(h.globals[227] == 1, "after ~22 s the timer has run out and the script moved on (g227=%d)" % h.globals[227])
	# PASTANKH entered with the thief clock already at 16 s: the scene script must declare actor 74 before the
	# entrance script stands/walks it, so the thief is on the map and moving.
	var pa := -1
	for i in rm.handles.entries.size():
		if rm.handles.entries[i].name.to_upper() == "PASTANKH.SCN": pa = i
	var r2 := TinselSceneRuntime.new()
	r2.start(rm, pa, 1)
	r2.host.timers[3] = {"value": 16, "up": false, "frame": false, "acc": 0}
	var moved := false
	for i in 8 * 24:
		r2.tick()
		var m := r2.host.movers.get_mover(74)
		if m != null and m.active and m.moving: moved = true
	check(moved, "PASTANKH: the thief (actor 74) appears and walks around")
	print("test_step17b_timers: checks ", checks, ", failures ", fails)
	quit(1 if fails > 0 else 0)
