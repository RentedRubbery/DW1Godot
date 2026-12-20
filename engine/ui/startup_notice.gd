class_name TinselStartupNotice
extends RefCounted

## The start-up message box ("Checking for Discworld game files..."). It is shown before any game file has been read, so it uses nothing
## from the game: the gold frame, the dark blue see-through panel and the lettering are all drawn here, from scratch, to sit beside the
## game's own menus. The picture is 320x200 like the game's, and is scaled up by whoever shows it.

const W := 320
const H := 200
const TEXT_W := 224 ## widest line of text (pixels); longer lines wrap
const LINE_H := 12
const PAD_X := 14
const PAD_Y := 12
const GLYPH_H := 9

const GOLD := Color8(171, 131, 0) ## outer line of the frame
const GOLD_DARK := Color8(131, 83, 0) ## inner line
const GOLD_GLINT := Color8(255, 222, 120) ## the studs in the corners
const PANEL := Color(0.0, 0.004, 0.12, 0.88) ## dark blue, a little see-through (the backdrop shows faintly)
const TEXT := Color8(0, 179, 255)
const TEXT_SHADOW := Color8(0, 0, 40)
const WARN := Color8(255, 196, 64) ## the first line of a problem report

## Five columns by nine rows per letter, "|" between rows. Rows 0-6 are the capitals; small letters sit on rows 2-6 and the tails of
## g j p q y hang to rows 7-8. Drawn for this project; narrower letters (i, l, the full stop) lose their empty columns when printed.
const GLYPHS := {
	"A": ".###.|#...#|#...#|#####|#...#|#...#|#...#|.....|.....",
	"B": "####.|#...#|#...#|####.|#...#|#...#|####.|.....|.....",
	"C": ".###.|#...#|#....|#....|#....|#...#|.###.|.....|.....",
	"D": "####.|#...#|#...#|#...#|#...#|#...#|####.|.....|.....",
	"E": "#####|#....|#....|####.|#....|#....|#####|.....|.....",
	"F": "#####|#....|#....|####.|#....|#....|#....|.....|.....",
	"G": ".###.|#...#|#....|#.###|#...#|#...#|.####|.....|.....",
	"H": "#...#|#...#|#...#|#####|#...#|#...#|#...#|.....|.....",
	"I": ".###.|..#..|..#..|..#..|..#..|..#..|.###.|.....|.....",
	"J": "..###|...#.|...#.|...#.|...#.|#..#.|.##..|.....|.....",
	"K": "#...#|#..#.|#.#..|##...|#.#..|#..#.|#...#|.....|.....",
	"L": "#....|#....|#....|#....|#....|#....|#####|.....|.....",
	"M": "#...#|##.##|#.#.#|#.#.#|#...#|#...#|#...#|.....|.....",
	"N": "#...#|##..#|##..#|#.#.#|#..##|#..##|#...#|.....|.....",
	"O": ".###.|#...#|#...#|#...#|#...#|#...#|.###.|.....|.....",
	"P": "####.|#...#|#...#|####.|#....|#....|#....|.....|.....",
	"Q": ".###.|#...#|#...#|#...#|#.#.#|#..#.|.##.#|.....|.....",
	"R": "####.|#...#|#...#|####.|#.#..|#..#.|#...#|.....|.....",
	"S": ".####|#....|#....|.###.|....#|....#|####.|.....|.....",
	"T": "#####|..#..|..#..|..#..|..#..|..#..|..#..|.....|.....",
	"U": "#...#|#...#|#...#|#...#|#...#|#...#|.###.|.....|.....",
	"V": "#...#|#...#|#...#|#...#|#...#|.#.#.|..#..|.....|.....",
	"W": "#...#|#...#|#...#|#.#.#|#.#.#|##.##|#...#|.....|.....",
	"X": "#...#|#...#|.#.#.|..#..|.#.#.|#...#|#...#|.....|.....",
	"Y": "#...#|#...#|.#.#.|..#..|..#..|..#..|..#..|.....|.....",
	"Z": "#####|....#|...#.|..#..|.#...|#....|#####|.....|.....",
	"a": ".....|.....|.###.|....#|.####|#...#|.####|.....|.....",
	"b": "#....|#....|####.|#...#|#...#|#...#|####.|.....|.....",
	"c": ".....|.....|.###.|#...#|#....|#...#|.###.|.....|.....",
	"d": "....#|....#|.####|#...#|#...#|#...#|.####|.....|.....",
	"e": ".....|.....|.###.|#...#|#####|#....|.###.|.....|.....",
	"f": "..##.|.#...|####.|.#...|.#...|.#...|.#...|.....|.....",
	"g": ".....|.....|.####|#...#|#...#|#...#|.####|....#|.###.",
	"h": "#....|#....|#.##.|##..#|#...#|#...#|#...#|.....|.....",
	"i": "..#..|.....|.##..|..#..|..#..|..#..|.###.|.....|.....",
	"j": "...#.|.....|..##.|...#.|...#.|...#.|...#.|#..#.|.##..",
	"k": "#....|#....|#..#.|#.#..|##...|#.#..|#..#.|.....|.....",
	"l": ".##..|..#..|..#..|..#..|..#..|..#..|.###.|.....|.....",
	"m": ".....|.....|##.#.|#.#.#|#.#.#|#.#.#|#.#.#|.....|.....",
	"n": ".....|.....|#.##.|##..#|#...#|#...#|#...#|.....|.....",
	"o": ".....|.....|.###.|#...#|#...#|#...#|.###.|.....|.....",
	"p": ".....|.....|####.|#...#|#...#|#...#|####.|#....|#....",
	"q": ".....|.....|.####|#...#|#...#|#...#|.####|....#|....#",
	"r": ".....|.....|#.##.|##..#|#....|#....|#....|.....|.....",
	"s": ".....|.....|.####|#....|.###.|....#|####.|.....|.....",
	"t": ".#...|.#...|####.|.#...|.#...|.#..#|..##.|.....|.....",
	"u": ".....|.....|#...#|#...#|#...#|#..##|.##.#|.....|.....",
	"v": ".....|.....|#...#|#...#|#...#|.#.#.|..#..|.....|.....",
	"w": ".....|.....|#...#|#...#|#.#.#|#.#.#|.#.#.|.....|.....",
	"x": ".....|.....|#...#|.#.#.|..#..|.#.#.|#...#|.....|.....",
	"y": ".....|.....|#...#|#...#|#...#|.####|....#|#...#|.###.",
	"z": ".....|.....|#####|...#.|..#..|.#...|#####|.....|.....",
	"0": ".###.|#...#|#..##|#.#.#|##..#|#...#|.###.|.....|.....",
	"1": "..#..|.##..|..#..|..#..|..#..|..#..|.###.|.....|.....",
	"2": ".###.|#...#|....#|...#.|..#..|.#...|#####|.....|.....",
	"3": "####.|....#|....#|.###.|....#|....#|####.|.....|.....",
	"4": "...#.|..##.|.#.#.|#..#.|#####|...#.|...#.|.....|.....",
	"5": "#####|#....|####.|....#|....#|#...#|.###.|.....|.....",
	"6": ".###.|#....|#....|####.|#...#|#...#|.###.|.....|.....",
	"7": "#####|....#|...#.|..#..|.#...|.#...|.#...|.....|.....",
	"8": ".###.|#...#|#...#|.###.|#...#|#...#|.###.|.....|.....",
	"9": ".###.|#...#|#...#|.####|....#|....#|.###.|.....|.....",
	".": ".....|.....|.....|.....|.....|.....|..#..|.....|.....",
	",": ".....|.....|.....|.....|.....|.....|..#..|..#..|.#...",
	"!": "..#..|..#..|..#..|..#..|..#..|.....|..#..|.....|.....",
	"?": ".###.|#...#|....#|...#.|..#..|.....|..#..|.....|.....",
	":": ".....|.....|.....|..#..|.....|.....|..#..|.....|.....",
	";": ".....|.....|.....|..#..|.....|.....|..#..|..#..|.#...",
	"'": "..#..|..#..|.#...|.....|.....|.....|.....|.....|.....",
	"\"": ".#.#.|.#.#.|.....|.....|.....|.....|.....|.....|.....",
	"-": ".....|.....|.....|.....|.###.|.....|.....|.....|.....",
	"(": "...#.|..#..|.#...|.#...|.#...|..#..|...#.|.....|.....",
	")": ".#...|..#..|...#.|...#.|...#.|..#..|.#...|.....|.....",
	"/": "....#|....#|...#.|..#..|.#...|#....|#....|.....|.....",
	"_": ".....|.....|.....|.....|.....|.....|.....|.....|#####",
	"%": "##..#|##..#|...#.|..#..|.#...|#..##|#..##|.....|....."
}

static var _cache: Dictionary = {}

## {rows: Array[int] (one bitmask per row), x0, w} of a glyph, empty columns trimmed.
static func _glyph(ch: String) -> Dictionary:
	if _cache.has(ch):
		return _cache[ch]
	var spec: String = GLYPHS.get(ch, "")
	var out := {"rows": [], "w": 0, "x0": 0}
	if spec != "":
		var rows := spec.split("|")
		var lo := 5
		var hi := -1
		for r in rows:
			for x in 5:
				if r[x] == "#":
					lo = mini(lo, x)
					hi = maxi(hi, x)
		out = {"rows": rows, "w": hi - lo + 1, "x0": lo}
	_cache[ch] = out
	return out

static func text_width(s: String) -> int:
	var w := 0
	for i in s.length():
		var ch := s[i]
		w += 4 if ch == " " else int(_glyph(ch)["w"]) + 1
	return maxi(w - 1, 0)

## Break text into lines no wider than max_w, on spaces.
static func wrap_text(s: String, max_w: int = TEXT_W) -> PackedStringArray:
	var out := PackedStringArray()
	for para in s.split("\n"):
		var line := ""
		for word in para.split(" ", false):
			var trial := word if line == "" else line + " " + word
			if line != "" and text_width(trial) > max_w:
				out.append(line)
				line = word
			else:
				line = trial
		out.append(line)
	return out

static func _put(img: Image, x: int, y: int, c: Color) -> void:
	if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height():
		img.set_pixel(x, y, c)

## Draw one line, left edge at x, top at y.
static func draw_text(img: Image, s: String, x: int, y: int, col: Color = TEXT) -> void:
	var cx := x
	for pass_i in 2: # shadow first, then the letters over it
		cx = x
		for i in s.length():
			var ch := s[i]
			if ch == " ":
				cx += 4
				continue
			var gl := _glyph(ch)
			var rows: Array = gl["rows"]
			for ry in rows.size():
				for rx in 5:
					if rows[ry][rx] == "#":
						var px: int = cx + rx - int(gl["x0"])
						if pass_i == 0:
							_put(img, px + 1, y + ry + 1, TEXT_SHADOW)
						else:
							_put(img, px, y + ry, col)
			cx += int(gl["w"]) + 1

## The golden frame with its see-through dark blue panel, drawn over whatever is in `img`.
static func draw_frame(img: Image, r: Rect2i) -> void:
	img.fill_rect(Rect2i(r.position + Vector2i(1, 1), r.size), Color.BLACK) # shadow, right and below
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var below := img.get_pixel(x, y)
			img.set_pixel(x, y, below.blend(PANEL))
	var rr := r
	for c in [GOLD, GOLD_DARK, Color.BLACK]: # three lines, one inside the other
		for x in range(rr.position.x, rr.end.x):
			_put(img, x, rr.position.y, c)
			_put(img, x, rr.end.y - 1, c)
		for y in range(rr.position.y, rr.end.y):
			_put(img, rr.position.x, y, c)
			_put(img, rr.end.x - 1, y, c)
		rr = rr.grow(-1)
	for corner in [r.position, Vector2i(r.end.x - 1, r.position.y), Vector2i(r.position.x, r.end.y - 1), r.end - Vector2i(1, 1)]:
		img.fill_rect(Rect2i(corner - Vector2i(1, 1), Vector2i(3, 3)), GOLD)
		_put(img, corner.x, corner.y, GOLD_GLINT)

## A faint backdrop so the panel has something to be see-through over: a dark blue glow, darker at the edges.
static func draw_backdrop(img: Image) -> void:
	for y in H:
		for x in W:
			var dx := (x - W * 0.5) / (W * 0.5)
			var dy := (y - H * 0.5) / (H * 0.5)
			var d := clampf(1.0 - (dx * dx + dy * dy) * 0.55, 0.0, 1.0)
			img.set_pixel(x, y, Color(0.0, 0.03 * d, 0.14 * d, 1.0))

## The whole picture for a message. The first line is the heading when `heading` is set (shown in the warm colour).
static func render(message: String, heading: bool = false) -> Image:
	return render_slot(message, heading, 0)["image"]

## Same, with a blank band of `reserve` pixels above the text inside the frame (for a picture drawn by the caller). Returns
## {image, slot} where slot is the band (frame width, so centre the picture in it).
static func render_slot(message: String, heading: bool, reserve: int) -> Dictionary:
	var img := Image.create(W, H, false, Image.FORMAT_RGBA8)
	draw_backdrop(img)
	var lines := wrap_text(message)
	var widest := 0
	for l in lines:
		widest = maxi(widest, text_width(l))
	var gap := 8 if reserve > 0 else 0
	var pw := clampi(widest + PAD_X * 2, 150, W - 20)
	var ph := lines.size() * LINE_H + PAD_Y * 2 - (LINE_H - GLYPH_H) + reserve + gap
	var r := Rect2i((W - pw) / 2, (H - ph) / 2, pw, ph)
	draw_frame(img, r)
	for i in lines.size():
		var lw := text_width(lines[i])
		draw_text(img, lines[i], r.position.x + (pw - lw) / 2, r.position.y + PAD_Y + reserve + gap + i * LINE_H, WARN if (heading and i == 0) else TEXT)
	return {"image": img, "slot": Rect2i(r.position.x, r.position.y + PAD_Y, pw, reserve)}
