extends SceneTree
## The cup frames (film 1D010624, 10-23) get the redrawn glass; the other frames are untouched.
var fails := 0
func ck(c: bool, m: String) -> void:
	if not c:
		fails += 1
		print("FAIL: ", m)
func _first_img(rm, film, idx: int) -> int:
	var rd = rm.reader_at(film.reels[0].script_handle)
	var n := 0
	for k in 40:
		var w: int = rd.u32()
		if w < 0x10000000 or w > 0x2FFFFFFF: continue
		if n == idx: return TinselStructs.read_frame(rm, w)[0]
		n += 1
	return 0
func _initialize() -> void:
	var rm := TinselResourceManager.new(); rm.initialize("data/DISCWLD")
	var film := TinselStructs.read_film(rm, 0x1D010624)
	var in10 := _first_img(rm, film, 10)
	var in23 := _first_img(rm, film, 23)
	var in9 := _first_img(rm, film, 9)
	ck(TinselCupPatch.applies_to(rm, in10) and TinselCupPatch.applies_to(rm, in23), "frames 10 and 23 are patched")
	ck(not TinselCupPatch.applies_to(rm, in9), "frame 9 is not")
	var h := TinselStructs.read_image(rm, in10)
	var dec := TinselImageDecoder.decode(rm, h, TinselStructs.read_palette(rm, h.palette_handle))
	var im: Image = dec.image.duplicate()
	im.convert(Image.FORMAT_RGBA8)
	var before := im.get_pixel(TinselCupPatch.PIXELS[0][0], TinselCupPatch.PIXELS[0][1])
	TinselCupPatch.paint(im)
	var p = TinselCupPatch.PIXELS[0]
	var c: int = p[2]
	ck(im.get_pixel(p[0], p[1]).to_html(false) == Color8((c >> 16) & 255, (c >> 8) & 255, c & 255).to_html(false), "first patched pixel has the new colour")
	# HIDEOUT's copy of the same moment (film 1880419C, frames 10-23)
	var hf := TinselStructs.read_film(rm, 0x1880419C)
	var h10 := _first_img(rm, hf, 10)
	var h23 := _first_img(rm, hf, 23)
	var h9 := _first_img(rm, hf, 9)
	ck(TinselCupPatch.applies_to(rm, h10) and TinselCupPatch.applies_to(rm, h23), "HIDEOUT frames 10 and 23 are patched")
	ck(not TinselCupPatch.applies_to(rm, h9), "HIDEOUT frame 9 is not")
	var hh := TinselStructs.read_image(rm, h10)
	var hd := TinselImageDecoder.decode(rm, hh, TinselStructs.read_palette(rm, hh.palette_handle))
	var him: Image = hd.image.duplicate()
	him.convert(Image.FORMAT_RGBA8)
	print("HIDEOUT size ", him.get_width(), "x", him.get_height())
	ck(him.get_width() == TinselCupPatch.WIDTH and him.get_height() == TinselCupPatch.HEIGHT, "HIDEOUT cup picture is 47x77")
	var changed := 0
	var ref: Image = dec.image.duplicate()
	ref.convert(Image.FORMAT_RGBA8)
	for q in TinselCupPatch.PIXELS:
		if him.get_pixel(q[0], q[1]) != ref.get_pixel(q[0], q[1]):
			changed += 1
	print("HIDEOUT pixels differing from the RINCEWIND cup picture: ", changed)
	ck(changed == 0, "HIDEOUT picture is identical to the first cup's at the patched pixels")
	print("TEST S120 ", "OK" if fails == 0 else "FAIL")
	quit()
