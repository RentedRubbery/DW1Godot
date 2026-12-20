class_name TinselSaveIcon
extends RefCounted

## The "saving" picture: the Luggage, all white, walking on the spot in the bottom left corner of the screen.
## Its frames are read from the player's own game files when the game starts (the Luggage's side-on walking film as it is drawn
## in CITYGATE, the 26-pixel-high one; checked in the CD v2 English release) and turned into white shapes, so nothing is stored
## with the game. If the film cannot be read there is simply no picture.

const FILM := 0x53D3C ## the Luggage walking to the right (mover direction RIGHTREEL, scale 2)
const SHOW_SECONDS := 2.5
const MARGIN := 6
const TICK_SECONDS := 1.0 / 24.0
const FADE_SECONDS := 0.3 ## it fades in at the start and out at the end

var frames: Array = [] ## [{image: Image, seconds: float}]
var left := 0.0
var _clock := 0.0

func load_frames(rm: TinselResourceManager) -> bool:
	frames.clear()
	if rm == null:
		return false
	var film := TinselStructs.read_film(rm, FILM)
	if film == null or film.reels.is_empty():
		return false
	var player := TinselReelPlayer.for_film_reel(rm, film, 0)
	if player == null:
		return false
	var steps: Array = [] # {tick, pieces}
	var seen := {}
	var end_tick := 0
	for t in 600:
		end_tick = t
		if player.tick():
			var key: int = player.stepper.frame_handle if player.is_visible() else -1
			if seen.has(key):
				break # the walk has come round again
			seen[key] = true
			steps.append({"tick": t, "pieces": player.pieces()})
		if player.stepper.finished:
			break
	if steps.size() < 2:
		return false
	var box := Rect2i()
	var first := true
	for st in steps:
		for p in st["pieces"]:
			var r := Rect2i(p.top_left, p.image.get_size())
			box = r if first else box.merge(r)
			first = false
	if box.size.x <= 0 or box.size.y <= 0:
		return false
	for i in steps.size():
		var im := Image.create(box.size.x, box.size.y, false, Image.FORMAT_RGBA8)
		for p in steps[i]["pieces"]:
			var src: Image = p.image
			im.blend_rect(src, Rect2i(Vector2i.ZERO, src.get_size()), p.top_left - box.position)
		im = whiten(im)
		var next_tick: int = steps[i + 1]["tick"] if i + 1 < steps.size() else end_tick
		frames.append({"image": im, "seconds": maxf(1, next_tick - int(steps[i]["tick"])) * TICK_SECONDS})
	return true

## The Luggage as a white shape: its light pixels become white, its dark lines (the strap, the lock, the gaps between the legs) are left
## see-through so it still reads as the Luggage, and a soft dark shadow one pixel down and right keeps it visible on a bright picture.
## The result is one pixel wider and taller than `im`.
const DARK_CUT := 0.22 ## brightness (0..1) below which a pixel is left see-through
const SHADOW := Color(0.0, 0.0, 0.0, 0.65)

static func whiten(im: Image) -> Image:
	var w := im.get_width()
	var h := im.get_height()
	var out := Image.create(w + 1, h + 1, false, Image.FORMAT_RGBA8)
	var lit := PackedByteArray()
	lit.resize(w * h)
	for y in h:
		for x in w:
			var c := im.get_pixel(x, y)
			if c.a > 0.0 and (0.3 * c.r + 0.59 * c.g + 0.11 * c.b) >= DARK_CUT:
				lit[y * w + x] = 1
	for y in h:
		for x in w:
			if lit[y * w + x] == 1:
				out.set_pixel(x + 1, y + 1, SHADOW)
	for y in h:
		for x in w:
			if lit[y * w + x] == 1:
				out.set_pixel(x, y, Color.WHITE)
	return out

func size() -> Vector2i:
	return Vector2i.ZERO if frames.is_empty() else (frames[0]["image"] as Image).get_size()

func cycle_seconds() -> float:
	var s := 0.0
	for f in frames:
		s += float(f["seconds"])
	return s

## The frame to show `clock` seconds into the walk.
func frame_at(clock: float) -> Image:
	if frames.is_empty():
		return null
	var t := fposmod(clock, cycle_seconds())
	for f in frames:
		t -= float(f["seconds"])
		if t < 0.0:
			return f["image"]
	return frames.back()["image"]

func show() -> void:
	left = SHOW_SECONDS
	_clock = 0.0

func is_showing() -> bool:
	return left > 0.0 and not frames.is_empty()

func tick(delta: float) -> void:
	if left > 0.0:
		left = maxf(0.0, left - delta)
		_clock += delta

## Draw into the 320x200 picture while it is showing.
## 0..1: how solid the icon is `clock` seconds after it appeared, with `remaining` seconds still to go.
static func fade(clock: float, remaining: float) -> float:
	return clampf(minf(clock, remaining) / FADE_SECONDS, 0.0, 1.0)

static func faded(im: Image, k: float) -> Image:
	if k >= 1.0:
		return im
	var out := im.duplicate() as Image
	for y in out.get_height():
		for x in out.get_width():
			var c := out.get_pixel(x, y)
			if c.a > 0.0:
				c.a *= k
				out.set_pixel(x, y, c)
	return out

func compose(img: Image) -> void:
	if not is_showing():
		return
	var f := faded(frame_at(_clock), fade(_clock, left))
	var at := Vector2i(MARGIN, img.get_height() - MARGIN - f.get_height())
	img.blend_rect(f, Rect2i(Vector2i.ZERO, f.get_size()), at)
