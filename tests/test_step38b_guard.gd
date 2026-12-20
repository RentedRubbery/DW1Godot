extends SceneTree
## S38 (sheet R87): CITYGATE's guard at tag 374 keeps one position through his idle and talk films
var xs := {}
func _rec(h):
	for o in h.objects:
		if o.actor_id == 24 and not o.finished:
			var ps = o.player.pieces()
			if not ps.is_empty():
				var k := "%X x%d" % [o.film_handle, ps[0].top_left.x]
				xs[k] = true
func _initialize():
	var rm := TinselResourceManager.new(); rm.initialize("data/DISCWLD")
	var s := TinselSession.new()
	s.start(rm, rm.handles.find_by_name("CITYGATE.SCN"), 1)
	for i in 5: s.tick()
	var rt = s.runtime; var h = rt.host
	h.globals[281] = 2
	h.pending_actor_starts.append(24)
	for i in 5: s.tick()
	_rec(h)
	var poly := -1
	for p in rt.info.polygons:
		if p.type == TinselSceneTables.TYPE_TAG and p.id == 374: poly = p.index
	print("poly ", poly)
	h.conv_active = true; h.conv_icon = 327
	rt.interaction.run_poly(poly, 7)
	for i in 1200:
		s.tick(); _rec(h)
	var ks := xs.keys(); ks.sort()
	print("POS ", ks)
	var xset := {}
	for k in ks: xset[k.split(" x")[1]] = true
	print("TEST S38b OK" if xset.size() == 1 else "TEST S38b FAIL")
	quit()
