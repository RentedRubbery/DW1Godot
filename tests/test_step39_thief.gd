extends SceneTree
## S39 (sheet R86): with the books swapped (g205 = 1) putting 223 on the shelf sets g263, which brings the thief in at once (the original script does it, no fix needed)
## swapping the book on PASTLIBR's shelf summons the thief (global 263).
func _run(on: bool) -> int:
	var rm := TinselResourceManager.new(); rm.initialize("data/DISCWLD")
	var s := TinselSession.new()
	s.start(rm, rm.handles.find_by_name("PASTLIBR.SCN"), 2)
	for i in 5: s.tick()
	var rt = s.runtime; var h = rt.host
	h.globals[263] = 0; h.globals[207] = 217; h.globals[205] = 1 # set by the swap (223 used on 217, object 217's script)
	s.tick()
	h.inventory[1].append(223)
	h.held_object = 223
	var poly := -1
	for p in rt.info.polygons:
		if p.type == TinselSceneTables.TYPE_TAG and p.id == 549: poly = p.index
	rt.interaction.run_poly(poly, TinselInteraction.EV_ACTION)
	for i in 400: s.tick()
	print("g207 ", h.globals[207], " g263 ", h.globals[263])
	return h.globals[263]
func _initialize() -> void:
	var a := _run(true); var b := _run(false)
	print("TEST S39 OK" if a == 1 and b == 1 else "TEST S39 FAIL %d %d" % [a, b])
	quit()
