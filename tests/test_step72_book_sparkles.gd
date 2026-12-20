extends SceneTree
## Addition 18: sparkles (and only sparkles) round LIBRARY's magic book while it can be taken.
var fails := 0
func ck(c: bool, m: String) -> void:
	if not c:
		fails += 1
		print("FAIL ", m)
func _run(rm: TinselResourceManager, g281: int, g150: int, on: bool) -> TinselSceneRuntime:
	TinselAdditions.off.erase(TinselAdditions.BOOK_SPARKLES)
	if not on: TinselAdditions.off[TinselAdditions.BOOK_SPARKLES] = true
	var rt := TinselSceneRuntime.new()
	rt.start(rm, rm.handles.find_by_name("LIBRARY.SCN"), -1, PackedInt32Array(), true, null)
	rt.host.globals[281] = g281
	rt.host.globals[150] = g150
	for i in 6: rt.tick()
	return rt
func _initialize() -> void:
	var rm := TinselResourceManager.new(); rm.initialize("data/DISCWLD")
	var rt := _run(rm, 3, 0, true)
	ck(rt.host.book_sparkle_obj != null, "sparkles while the book can be taken")
	if rt.host.book_sparkle_obj != null:
		var ps: Array = rt.host.book_sparkle_obj.player.pieces()
		var c := Vector2(ps[0].top_left) + Vector2(ps[0].image.get_size()) / 2.0
		ck(absf(c.x - 594.0) < 14.0 and absf(c.y - 138.0) < 14.0, "sparkles are round the tag: %s" % [c])
		var a: Image = ps[0].image
		var lit := 0
		for y in a.get_height():
			for x in a.get_width():
				if a.get_pixel(x, y).a > 0.0: lit += 1
		ck(lit > 3 and lit < 40, "only sparkles, no book: %d lit pixels" % lit)
		for i in 4: rt.tick()
		ck(rt.host.book_sparkle_obj.player.pieces()[0].image != a, "the sparkles move")
	rt.host.globals[150] = 1
	rt.tick()
	ck(rt.host.book_sparkle_obj == null, "gone once the book is taken")
	ck(_run(rm, 0, 0, true).host.book_sparkle_obj == null, "none before the book is available")
	ck(_run(rm, 3, 0, false).host.book_sparkle_obj == null, "none when switched off")
	print("TEST S72 ", "OK" if fails == 0 else "FAILED %d" % fails)
	quit()
