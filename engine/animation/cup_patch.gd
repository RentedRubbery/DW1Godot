class_name TinselCupPatch
extends RefCounted

## Rincewind holding the cup under the drainpipe (film 1D010624, frames 10-23, all the same picture): the glass is redrawn
## so it looks see-through. Only the 47 pixels that differ are kept here ([x, y, 0xRRGGBB] in the frame's own 47x77
## picture); the rest of the picture is decoded from the player's own game files and nothing else is stored.

const FILM := 0x1D010624
const FILMS := [0x1D010624, 0x1880419C] ## the second is the same scene held in HIDEOUT (frames 10-23, same 47x77 picture)
const FIRST_FRAME := 10
const LAST_FRAME := 23
const WIDTH := 47
const HEIGHT := 77
const PIXELS := [
	[44, 17, 0xCBDBFC],
	[36, 18, 0xCBDBFC],
	[37, 18, 0xCBDBFC],
	[38, 18, 0xCBDBFC],
	[39, 18, 0xCBDBFC],
	[40, 18, 0xCBDBFC],
	[41, 18, 0xCBDBFC],
	[42, 18, 0xCBDBFC],
	[43, 18, 0x9BADB7],
	[44, 18, 0xCBDBFC],
	[36, 19, 0xAB5F4F],
	[37, 19, 0xD38B67],
	[38, 19, 0xAB5F4F],
	[39, 19, 0xD38B67],
	[40, 19, 0xD38B67],
	[41, 19, 0xAB5F4F],
	[42, 19, 0xAB5F4F],
	[43, 19, 0xAB5F4F],
	[44, 19, 0xCBDBFC],
	[36, 20, 0x9BADB7],
	[37, 20, 0x9BADB7],
	[38, 20, 0x9BADB7],
	[39, 20, 0x9BADB7],
	[40, 20, 0x9BADB7],
	[41, 20, 0x9BADB7],
	[42, 20, 0x9BADB7],
	[43, 20, 0x9BADB7],
	[44, 20, 0xCBDBFC],
	[35, 21, 0x9BADB7],
	[37, 21, 0xFFBF83],
	[38, 21, 0xD38B67],
	[39, 21, 0xAB5F4F],
	[40, 21, 0xAB5F4F],
	[41, 21, 0xFFBF83],
	[44, 21, 0xCBDBFC],
	[36, 22, 0x9BADB7],
	[37, 22, 0x9BADB7],
	[38, 22, 0xCBDBFC],
	[39, 22, 0xCBDBFC],
	[40, 22, 0xCBDBFC],
	[41, 22, 0xCBDBFC],
	[44, 22, 0xCBDBFC],
	[45, 22, 0x9BADB7],
	[42, 23, 0xCBDBFC],
	[43, 23, 0xCBDBFC],
	[44, 23, 0xCBDBFC],
	[45, 23, 0x9BADB7],
]

static var _handles: Dictionary = {}
static var _loaded_for: Object = null

## True if this image (a frame of the cup film, frames 10-23) gets the see-through glass.
static func applies_to(rm: TinselResourceManager, image_handle: int) -> bool:
	if _loaded_for != rm:
		_loaded_for = rm
		_handles = {}
		for fh in FILMS:
			var film := TinselStructs.read_film(rm, fh)
			if film == null or film.reels.is_empty():
				continue
			var rd = rm.reader_at(film.reels[0].script_handle)
			var idx := 0
			for k in 40:
				var w: int = rd.u32()
				if w < 0x10000000 or w > 0x2FFFFFFF:
					continue
				if idx >= FIRST_FRAME and idx <= LAST_FRAME:
					for ih in TinselStructs.read_frame(rm, w):
						_handles[ih] = true
				idx += 1
				if idx > LAST_FRAME:
					break
	return _handles.has(image_handle)

static func paint(im: Image) -> void:
	if im.get_width() != WIDTH or im.get_height() != HEIGHT:
		return
	for p in PIXELS:
		var c: int = p[2]
		im.set_pixel(p[0], p[1], Color8((c >> 16) & 0xFF, (c >> 8) & 0xFF, c & 0xFF, 255))
