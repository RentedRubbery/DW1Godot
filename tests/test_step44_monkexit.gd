extends SceneTree
## S44: clicking PASTMONK's exit 2 twice in quick succession no longer leaves the lead frozen with control off.
func _run(on: bool) -> int:
	TinselFixes.off.erase("walk_back_into_path")
	if not on: TinselFixes.off["walk_back_into_path"] = true
	var rm := TinselResourceManager.new(); rm.initialize("data/DISCWLD")
	var stuck := 0
	for delay in [3, 6, 9]:
		var s := TinselSession.new()
		s.start(rm, rm.handles.find_by_name("PASTMONK.SCN"), 2)
		var rt = s.runtime; var h = rt.host
		for i in 300: s.tick()
		var poly := -1
		for p in rt.info.polygons:
			if p.type == TinselSceneTables.TYPE_EXIT and p.id == 2: poly = p.index
		rt.interaction.run_poly(poly, TinselInteraction.EV_WALKTO)
		for i in delay: s.tick()
		rt.interaction.run_poly(poly, TinselInteraction.EV_ACTION)
		var done := false
		for i in 300:
			s.tick()
			if not h.scene_request.is_empty(): done = true; break
		if not done: stuck += 1
	return stuck
func _initialize() -> void:
	var a := _run(true); var b := _run(false)
	print("stuck: fix on ", a, " off ", b)
	print("TEST S44 OK" if a == 0 and b == 3 else "TEST S44 FAIL")
	quit()
