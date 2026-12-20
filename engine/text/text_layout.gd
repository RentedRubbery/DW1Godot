class_name TinselTextLayout
extends RefCounted

## Lays a string out with a TinselFont into one RGBA image (ObjectTextOut with
## TXT_CENTER, simplified): lines split at 0x0A, each centred on the anchor x;
## the anchor y is the top of the first line.
## `offset` is the image's top-left relative to the anchor.

var image: Image
var offset: Vector2i = Vector2i.ZERO

## Horizontal glyph offset. Only the eight pointing-hand glyphs (1..8) carry a non-zero ani_x (2..17). Measured against an
## original PALENT screenshot (R57) the hand is centred on the tag position with that offset ignored (ours sat 13 px to
## the right with it applied), so it is skipped (fix hand_ani_x).
static func _ax(g) -> int:
	return 0 if TinselFixes.on(TinselFixes.HAND_ANI_X) else g.ani_x

static func advance_of(font: TinselFont, code: int) -> int:
	if code == 32:
		return font.space_size
	var g := font.glyph(code)
	if g == null:
		return 0
	return g.width + font.x_spacing

static func line_width(font: TinselFont, line: PackedByteArray) -> int:
	var w := 0
	for c in line:
		w += advance_of(font, c)
	return maxi(w - font.x_spacing, 0) if w > 0 else 0

static func split_lines(text: PackedByteArray) -> Array:
	var lines: Array = []
	var cur := PackedByteArray()
	for c in text:
		if c == 10:
			lines.append(cur)
			cur = PackedByteArray()
		else:
			cur.append(c)
	lines.append(cur)
	return lines

static func layout(font: TinselFont, text: PackedByteArray, colour: Color) -> TinselTextLayout:
	var lines := split_lines(text)
	var widths: Array[int] = []
	var total_w := 0
	for l in lines:
		var w := line_width(font, l)
		widths.append(w)
		total_w = maxi(total_w, w)
	# one pixel of slack each side for glyph overhang
	var img_w := maxi(total_w + 2, 1)
	var img_h := maxi(lines.size() * font.line_height + 2, 1)
	# Glyphs are drawn at pen + ani; some stick out of the box above (the exit hand in the tag font is 25 px wide and
	# sits at ani_x +17), so grow the image to hold every glyph instead of clipping it.
	var min_x := 0
	var max_x := img_w
	var min_y := 0
	var max_y := img_h
	for li in lines.size():
		var x := 1 + (total_w - widths[li]) / 2
		var y := li * font.line_height
		for c in lines[li]:
			if c != 32:
				var g := font.glyph(c)
				if g != null:
					min_x = mini(min_x, x + _ax(g))
					max_x = maxi(max_x, x + _ax(g) + g.width)
					min_y = mini(min_y, y - g.ani_y)
					max_y = maxi(max_y, y - g.ani_y + g.height)
			x += advance_of(font, c)
	var pad_l := -min_x
	var pad_t := -min_y
	var img := Image.create(max_x - min_x, max_y - min_y, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for li in lines.size():
		var x := 1 + (total_w - widths[li]) / 2
		var y := li * font.line_height
		for c in lines[li]:
			if c != 32:
				var g := font.glyph(c)
				if g != null:
					_blit(img, font, g, pad_l + x + _ax(g), pad_t + y - g.ani_y, colour)
			x += advance_of(font, c)
	var t := TinselTextLayout.new()
	t.image = img
	t.offset = Vector2i(-(img_w / 2) - pad_l, -pad_t)
	return t

static func _blit(img: Image, font: TinselFont, g: TinselFont.Glyph, ox: int, oy: int, colour: Color) -> void:
	for yy in g.height:
		var py := oy + yy
		if py < 0 or py >= img.get_height():
			continue
		for xx in g.width:
			var v := g.values[yy * g.width + xx]
			if v == 0:
				continue
			var px := ox + xx
			if px < 0 or px >= img.get_width():
				continue
			img.set_pixel(px, py, font.colour_of(v, colour))
