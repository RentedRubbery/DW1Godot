class_name TinselFont
extends RefCounted

## A Tinsel 1 font (a FONT chunk record in DW.SCN, as given to DECTAGFONT /
## DECTALKFONT). Layout verified against the real data:
##   int32[0..4]  xSpacing, ySpacing, xShadow, yShadow, spaceSize
##   int32[5..10] OBJ_INIT of the font object (hObjImg, flags, id, x, y, z)
##   int32[11..]  (see next line)
##   int32[11..]  hObjImg[256]: image handle per character code (0 = none)
## Glyphs are ordinary images; a glyph is drawn with its top at
## line_y - ani_y (so ani_y -2 pushes a lowercase letter down onto the baseline). Pixel value 1 is the outline (black) and value
## 232 is the text colour slot, which the original overwrites in the palette
## with the speaker's colour (SetTextPal); other values keep the font palette.

const TEXT_COLOUR_INDEX := 232 ## the tag font's text colour slot
const TALK_COLOUR_INDEX := 233 ## the talk font's text colour slot (R26): its only non-outline value, so the per-speaker colour goes here. Unverified that this is the exact slot the original overwrites; the original video shows speakers in different colours
const MAX_CHARS := 256

var x_spacing: int = 0
var y_spacing: int = 0
var x_shadow: int = 0
var y_shadow: int = 0
var space_size: int = 0
var handles: PackedInt32Array = PackedInt32Array()
var rm: TinselResourceManager
var _glyphs: Dictionary = {} ## code -> Glyph
var _palette: TinselStructs.Palette
var line_height: int = 0

class Glyph extends RefCounted:
	var width: int = 0
	var height: int = 0
	var ani_x: int = 0
	var ani_y: int = 0
	var values: PackedByteArray = PackedByteArray() ## width*height raw pixel values, 0 = transparent

static func load_font(p_rm: TinselResourceManager, handle: int) -> TinselFont:
	var f := TinselFont.new()
	f.rm = p_rm
	var data := TinselVmCode.chunk_bytes_at(p_rm, handle)
	if data.size() < 44 + MAX_CHARS * 4:
		p_rm.errors.append("font 0x%X: record too small" % handle)
		return null
	f.x_spacing = data.decode_s32(0)
	f.y_spacing = data.decode_s32(4)
	f.x_shadow = data.decode_s32(8)
	f.y_shadow = data.decode_s32(12)
	f.space_size = data.decode_s32(16)
	f.handles.resize(MAX_CHARS)
	for i in MAX_CHARS:
		f.handles[i] = data.decode_s32(44 + i * 4)
	f._measure()
	return f

func has_glyph(code: int) -> bool:
	return code >= 0 and code < MAX_CHARS and handles[code] != 0

func glyph(code: int) -> Glyph:
	if not has_glyph(code):
		return null
	if _glyphs.has(code):
		return _glyphs[code]
	var g := _decode(handles[code])
	_glyphs[code] = g
	return g

func _decode(handle: int) -> Glyph:
	var hd := TinselStructs.read_image(rm, handle)
	if hd == null:
		return null
	if _palette == null:
		_palette = TinselStructs.read_palette(rm, hd.palette_handle)
	# Decode with an identity palette so each pixel's red channel is its raw value.
	var ident := TinselStructs.Palette.new()
	for i in 255:
		ident.colors.append(Color8(i + 1, 0, 0))
	var r := TinselImageDecoder.decode(rm, hd, ident)
	if r == null:
		return null
	var g := Glyph.new()
	g.width = hd.width
	g.height = hd.height
	g.ani_x = hd.ani_x
	g.ani_y = hd.ani_y
	g.values.resize(g.width * g.height)
	for y in g.height:
		for x in g.width:
			var c := r.image.get_pixel(x, y)
			g.values[y * g.width + x] = c.r8 if c.a8 > 0 else 0
	return g

func _measure() -> void:
	# Line pitch: height of a capital + ySpacing. The original's exact value is
	# unverified (font.cpp is not in the source set).
	var a := glyph(65)
	line_height = (a.height if a != null else 9) + y_spacing

## Palette colour for a raw pixel value (1-based, like the image decoder).
func colour_of(v: int, text_colour: Color) -> Color:
	if v == TEXT_COLOUR_INDEX or v == TALK_COLOUR_INDEX:
		return text_colour
	if _palette != null and v >= 1 and v <= _palette.colors.size():
		return _palette.colors[v - 1]
	return Color.BLACK
