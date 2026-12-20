extends SceneTree
## S38 (sheet R85): the chimney sweep keeps to his new spot (x ~ 550) through his whole talk
var minx := 99999
func _dump(h, tag):
	var d := []
	for o in h.objects:
		if o.actor_id == 42 and not o.finished:
			var ps = o.player.pieces()
			if not ps.is_empty(): minx = mini(minx, ps[0].top_left.x)
			d.append("%X col%d z%d %s" % [o.film_handle, o.column, o.z, ("%s %dx%d" % [ps[0].top_left, ps[0].image.get_width(), ps[0].image.get_height()]) if not ps.is_empty() else "nopieces"])
func _initialize():
	var rm := TinselResourceManager.new(); rm.initialize("data/DISCWLD")
	var s := TinselSession.new()
	s.start(rm, rm.handles.find_by_name("ROOFTOPS.SCN"), 1)
	for i in 5: s.tick()
	var rt = s.runtime; var h = rt.host
	h.globals[8] = 456; h.globals[79] = 2; h.globals[330] = 0
	h.pending_actor_starts.append(42)
	for i in 5: s.tick()
	_dump(h, "start")
	var poly := -1
	for p in rt.info.polygons:
		if p.type == TinselSceneTables.TYPE_TAG and p.id == 487: poly = p.index
	print("poly ", poly)
	h.conv_active = true; h.conv_icon = 327
	rt.interaction.run_poly(poly, 7)
	for i in 1500:
		s.tick()
		if i % 10 == 0: _dump(h, "t%d" % i)
	print("TEST S38 OK" if minx >= 500 else "TEST S38 FAIL minx %d" % minx)
	quit()
