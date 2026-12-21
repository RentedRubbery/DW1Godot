extends SceneTree
## ARCH: after Act I the Chancellor's empty (redrawn) chair stands where he sat; in Act I nothing is added.
func _chair(g: int, rm) -> Array:
	var s := TinselSession.new()
	s.start(rm, rm.handles.find_by_name("ARCH.SCN"), 1)
	s.runtime.host.globals[281] = g
	s.runtime.host.globals[363] = 1 # the first-visit talk has been had
	for i in 40: s.tick()
	var found := []
	for o in s.runtime.host.objects:
		if o.actor_id == 77:
			for p in o.player.pieces():
				found.append([p.image_handle, p.top_left, p.image])
	return found
func _initialize() -> void:
	var rm := TinselResourceManager.new(); rm.initialize("data/DISCWLD")
	var a1 := _chair(1, rm)
	var a2 := _chair(2, rm)
	var ok1: bool = a1.size() == 1 and a1[0][0] != 0x1E01C7D0
	var ok2: bool = a2.size() == 1 and a2[0][0] == 0x1E01C7D0 and a2[0][1] == Vector2i(45, 74)
	var im: Image = a2[0][2] if a2.size() == 1 else null
	var pix := 0
	var seated := 0
	if im != null:
		for y in im.get_height():
			for x in im.get_width():
				if im.get_pixel(x, y).a > 0.5: pix += 1
	var want := Image.load_from_file("/mnt/user-data/uploads/40f6aea1-image.png")
	var diff := 0
	if im != null and want != null:
		want.convert(Image.FORMAT_RGBA8)
		for y in 67:
			for x in 63:
				var w := want.get_pixel(x, y)
				var g := im.get_pixel(x, y)
				var wb: bool = w.r < 0.01 and w.g < 0.01 and w.b < 0.01
				var gb: bool = g.a < 0.5 or (g.r < 0.01 and g.g < 0.01 and g.b < 0.01)
				if wb != gb or (not wb and (absf(w.r - g.r) > 0.01 or absf(w.g - g.g) > 0.01 or absf(w.b - g.b) > 0.01)):
					diff += 1
					print("DIFF ", x, ",", y, " want ", w, " got ", g)
	print("TEST S125 ", "OK" if ok1 and ok2 and diff == 0 else "FAIL", " act1=", a1.size(), " act2=", a2.size(), " opaque=", pix, " diff=", diff)
	quit()
