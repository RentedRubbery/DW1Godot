extends SceneTree
## Addition 17: SQUARE's worm is two pictures that swap and stay put; its tag is a little bigger than the picture.
var fails := 0
func ck(c: bool, m: String) -> void:
	if not c:
		fails += 1
		print("FAIL ", m)
func _initialize() -> void:
	var rm := TinselResourceManager.new(); rm.initialize("data/DISCWLD")
	for on in [true, false]:
		TinselAdditions.off.erase(TinselAdditions.WORM_SPOT)
		if not on: TinselAdditions.off[TinselAdditions.WORM_SPOT] = true
		var rt := TinselSceneRuntime.new()
		rt.start(rm, rm.handles.find_by_name("SQUARE.SCN"), -1, PackedInt32Array(), true, null)
		var o := rt.host.play_film(TinselAdditions.WORM_FILM, -1, -1)
		var shots: Array = []
		var tops: Array = []
		for t in 60:
			rt.tick()
			if t == 5 or t == 30 or t == 55:
				var ps := o.player.pieces()
				shots.append(ps[0].image.get_data() if on else ps[0].image)
				tops.append(ps[0].top_left)
		var tag = null
		for p in rt.info.polygons:
			if p.id == 556: tag = p
		if on:
			ck(tops[0] == TinselAdditions.worm_top_left() and tops[1] == tops[0] and tops[2] == tops[0], "stays in place %s" % [tops])
			ck(shots[0] != shots[1] and shots[0] == shots[2], "two pictures swap every 24 ticks: %s" % [shots])
			var tl := TinselAdditions.worm_top_left()
			var im: Image = TinselAdditions.worm_images()[0]
			ck(tag.contains_point(tl.x, tl.y) and tag.contains_point(tl.x + im.get_width() - 1, tl.y + im.get_height() - 1), "tag covers the worm")
			ck(not tag.contains_point(tl.x - 4, tl.y + 3) and not tag.contains_point(tl.x + 3, tl.y + im.get_height() + 4), "tag is only a little bigger")
		else:
			ck(tag.cx[0] == 531, "tag untouched when off")
	print("TEST S71 ", "OK" if fails == 0 else "FAILED %d" % fails)
	quit()
