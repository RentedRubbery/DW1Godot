extends SceneTree
## S64 (addition): the mallet gets your main brown (131,83,0) plus light-and-shadow shading; outline and shape are untouched.
var failures := 0
func check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
	print(("ok   " if ok else "FAIL "), what)
func decode(rm, pal_handle: int, dim: float) -> Image:
	var hd := TinselStructs.read_image(rm, 0x48814500)
	var pal := TinselStructs.read_palette(rm, pal_handle)
	if dim != 1.0:
		for i in pal.colors.size():
			var c: Color = pal.colors[i]
			pal.colors[i] = Color(c.r * dim, c.g * dim, c.b * dim)
	return TinselImageDecoder.decode(rm, hd, pal).image
func colours(im: Image) -> Dictionary:
	var d := {}
	for y in im.get_height():
		for x in im.get_width():
			var c := im.get_pixel(x, y)
			if c.a > 0.5:
				var k := "%d,%d,%d" % [c.r8, c.g8, c.b8]
				d[k] = d.get(k, 0) + 1
	return d
func _initialize() -> void:
	var rm := TinselResourceManager.new()
	rm.initialize("data/DISCWLD")
	var hd := TinselStructs.read_image(rm, 0x48814500)
	check(hd.bits_handle == TinselAdditions.MALLET_BITS and hd.palette_handle == TinselAdditions.MALLET_PALETTE, "image header matches the Discovery Tool (bits 0x48812EE6, palette 0x48812F18)")
	TinselAdditions.off[TinselAdditions.MALLET_COLOUR] = true
	var orig := decode(rm, hd.palette_handle, 1.0)
	var co := colours(orig)
	check(co.get("91,47,0", 0) == 89, "off: the original has 89 pixels of 91,47,0")
	TinselAdditions.off.erase(TinselAdditions.MALLET_COLOUR)
	var im := decode(rm, hd.palette_handle, 1.0)
	var cn := colours(im)
	print("   new colours: ", cn)
	check(not cn.has("91,47,0") and not cn.has("139,75,0") and not cn.has("183,119,0"), "on: none of the old browns are left")
	check(cn.get("131,83,0", 0) > 0, "on: your 131,83,0 is used")
	check(cn.get("92,56,0", 0) > 0 and cn.get("166,108,8", 0) > 0, "on: the main brown has light and shadow sides")
	check(cn.get("0,0,0", 0) == co.get("0,0,0", 0), "on: the black is unchanged")
	var same_shape := true
	for y in orig.get_height():
		for x in orig.get_width():
			if orig.get_pixel(x, y).a != im.get_pixel(x, y).a:
				same_shape = false
	check(same_shape and im.get_size() == orig.get_size(), "on: exactly the same pixels are drawn")
	var total := 0
	for k in cn:
		total += cn[k]
	check(co.get("91,47,0", 0) + co.get("139,75,0", 0) + co.get("183,119,0", 0) == total - cn.get("0,0,0", 0), "on: every brown pixel was repainted")
	var dim := decode(rm, hd.palette_handle, 0.5)
	var cd := colours(dim)
	check(cd.has("66,42,0") or cd.has("65,42,0"), "a dimmed (half-light) scene gets the half-bright version of 131,83,0")
	print("TEST S64 OK" if failures == 0 else "TEST S64 FAIL (%d)" % failures)
	quit()
