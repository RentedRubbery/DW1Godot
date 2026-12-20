extends SceneTree
## Step 7: movers, pathfinding, walking. Needs --data=<folder>.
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
		if rm.handles.entries[i].name.to_upper() == "RINCEROO.SCN": fi = i
	# entrance 1: lead declared, no standing Rincewind next to the sleeping one
	var rt := TinselSceneRuntime.new()
	check(rt.start(rm, fi, 1), "entrance 1 starts")
	for t in 60: rt.tick()
	var m := rt.host.movers.get_mover(-2)
	check(m != null, "lead mover exists")
	check(rt.host.objects.size() == 9, "9 objects at tick 60 (%d)" % rt.host.objects.size())
	# entrance 2: SWALK(-2,10,173,98,177) ends at (98,177)
	var rt2 := TinselSceneRuntime.new()
	check(rt2.start(rm, fi, 2), "entrance 2 starts")
	for t in 60: rt2.tick()
	var lead := rt2.host.movers.get_mover(-2)
	check(lead != null and lead.active, "lead active")
	if lead != null:
		check(lead.obj_x == 98 and lead.obj_y == 177, "lead at (98,177): (%d,%d)" % [lead.obj_x, lead.obj_y])
		check(not lead.moving, "lead stopped")
		check(lead.scale >= 1, "scale set (%d)" % lead.scale)
	check(rt2.faults().is_empty(), "no faults: %s" % [rt2.faults()])
	# sweep every scene, all entrances 1..2, 80 ticks
	var runs := 0
	var bad: Array[String] = []
	for i in rm.handles.entries.size():
		var n: String = rm.handles.entries[i].name.to_upper()
		if not n.ends_with(".SCN") or n == "DW.SCN": continue
		for e in [1, 2]:
			var r := TinselSceneRuntime.new()
			if not r.start(rm, i, e): continue
			for t in 80: r.tick()
			runs += 1
			if not r.faults().is_empty(): bad.append("%s/%d" % [n, e])
	check(bad.is_empty(), "sweep faults: %s" % [bad])
	print("sweep runs: ", runs)
	print("%d checks, %d failures" % [checks, fails])
	rm.free()
	quit(1 if fails else 0)
