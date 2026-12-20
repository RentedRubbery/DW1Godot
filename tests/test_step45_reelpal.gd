extends SceneTree
## S45 (sheet R90): in SPIRE's jump sequence the actors' later frames use the background palette too.
func _run(on: bool) -> Dictionary:
	TinselFixes.off.erase("object_palette_from_first")
	if not on: TinselFixes.off["object_palette_from_first"] = true
	var rm := TinselResourceManager.new(); rm.initialize("data/DISCWLD")
	var s := TinselSession.new()
	s.start(rm, rm.handles.find_by_name("SPIRE.SCN"), 1)
	for i in 30: s.tick()
	var rt = s.runtime; var h = rt.host
	h.globals[245] = 572; h.globals[311] = 0; h.globals[29] = 436
	h.held_object = 290
	var poly := -1
	for p in rt.info.polygons:
		if p.type == TinselSceneTables.TYPE_TAG and p.id == 4: poly = p.index
	rt.interaction.run_poly(poly, TinselInteraction.EV_ACTION)
	var seen := {}
	for t in range(1, 1000):
		s.tick()
		if t % 3 != 0: continue
		for o in h.objects:
			if o.actor_id in [10, 283] and not o.is_background:
				for p in o.player.pieces():
					seen[p.image.get_data().hex_encode().hash()] = true
	return seen
func _initialize() -> void:
	var a := _run(true); var b := _run(false)
	var diff := 0
	for k in a: if not b.has(k): diff += 1
	print("distinct pictures on ", a.size(), " off ", b.size(), " only-with-fix ", diff)
	print("TEST S45 OK" if diff > 0 else "TEST S45 FAIL")
	quit()
