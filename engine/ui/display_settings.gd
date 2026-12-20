class_name TinselDisplaySettings
extends RefCounted

## The player's display choices (the pause menu's "Display" page), kept in display.cfg (in the game's data/user folder) [display].
##   window size   a multiple of the picture's base size (1x .. 4x); only the sizes that fit the screen are offered
##   full screen   the same picture, centred
##   picture       sharp (hard pixel edges), smooth (blended), whole (only whole-number zooms: always crisp, may leave a border)
##   side bars     what fills the space beside the picture when the window is not the picture's shape:
##                 black, or a blurred, darkened copy of the current scene ("faint" / "bright" art)
## The game itself always runs at its own pace and 320x200 art; only the picture is scaled.

signal changed

static func cfg_path() -> String:
	return TinselPaths.config("display.cfg")
const SCALES := [1.0, 1.5, 2.0, 2.5, 3.0, 4.0]
const FILTERS := ["sharp", "smooth", "whole"]
const FILTER_NAMES := ["Sharp", "Smooth", "Whole numbers"]
const ASPECTS := ["square", "4:3"]
const ASPECT_NAMES := ["16:10 Art Match", "4:3 Original"]
const ORIGINAL_STRETCH := 1.2 ## 320x200 shown on a 4:3 monitor: every pixel was 1.2 times taller than wide
const BARS := ["black", "faint", "bright"]
const BAR_NAMES := ["Black", "Faint art", "Bright art"]
const BAR_DIM := {"black": 0.0, "faint": 0.22, "bright": 0.5} ## brightness of the side-bar art

var fullscreen := false
var scale_index := 1 ## 1.5x, the size the game has always opened at
var filter := "sharp" ## how the game has always looked
var bars := "black"
var aspect := "square" ## "4:3" = the picture is stretched up and down by 1.2, as the original looked on a 4:3 monitor
var base := Vector2i(640, 480) ## the picture's own size (set by the game)
var screen := Vector2i(100000, 100000) ## the room on the monitor (set by the game); sizes that do not fit are not offered

func scale_value() -> float:
	return SCALES[clampi(scale_index, 0, SCALES.size() - 1)]

## How much taller than wide a picture pixel is drawn.
func stretch() -> float:
	return ORIGINAL_STRETCH if aspect == "4:3" else 1.0

func aspect_text() -> String:
	return ASPECT_NAMES[maxi(0, ASPECTS.find(aspect))]

func window_size() -> Vector2i:
	return Vector2i((Vector2(base.x, base.y * stretch()) * scale_value()).round())

## Indices into SCALES whose window fits the screen (1x always does).
func available_scales() -> Array:
	var out: Array = []
	for i in SCALES.size():
		var s := Vector2i((Vector2(base.x, base.y * stretch()) * float(SCALES[i])).round())
		if i == 0 or (s.x <= screen.x and s.y <= screen.y):
			out.append(i)
	return out

func scale_text() -> String:
	var s := window_size()
	var v := scale_value()
	return "%s x %s (%sx)" % [s.x, s.y, ("%d" % int(v)) if is_equal_approx(v, round(v)) else ("%.1f" % v)]

func filter_text() -> String:
	return FILTER_NAMES[maxi(0, FILTERS.find(filter))]

func bars_text() -> String:
	return BAR_NAMES[maxi(0, BARS.find(bars))]

func bars_dim() -> float:
	return float(BAR_DIM.get(bars, 0.0))

## Step one choice forwards (dir 1) or back (dir -1). key: "size", "full", "filter" or "bars".
func cycle(key: String, dir: int = 1, remember: bool = true) -> void:
	match key:
		"size":
			var ok := available_scales()
			var at := maxi(0, ok.find(scale_index))
			scale_index = ok[(at + dir + ok.size()) % ok.size()]
		"full":
			fullscreen = not fullscreen
		"filter":
			filter = FILTERS[(maxi(0, FILTERS.find(filter)) + dir + FILTERS.size()) % FILTERS.size()]
		"bars":
			bars = BARS[(maxi(0, BARS.find(bars)) + dir + BARS.size()) % BARS.size()]
		"aspect":
			aspect = ASPECTS[(maxi(0, ASPECTS.find(aspect)) + dir + ASPECTS.size()) % ASPECTS.size()]
		_:
			return
	changed.emit()
	if remember:
		save()

func load_saved(path: String = "") -> void:
	if path == "":
		path = cfg_path()
	var c := ConfigFile.new()
	if c.load(path) != OK:
		return
	fullscreen = bool(c.get_value("display", "fullscreen", false))
	var si := int(c.get_value("display", "scale_index", 1))
	scale_index = clampi(si, 0, SCALES.size() - 1)
	var f := str(c.get_value("display", "filter", "sharp"))
	filter = f if FILTERS.has(f) else "sharp"
	var b := str(c.get_value("display", "bars", "black"))
	bars = b if BARS.has(b) else "black"
	var a := str(c.get_value("display", "aspect", "square"))
	aspect = a if ASPECTS.has(a) else "square"

func save(path: String = "") -> void:
	if path == "":
		path = cfg_path()
	var c := ConfigFile.new()
	c.load(path)
	c.set_value("display", "fullscreen", fullscreen)
	c.set_value("display", "scale_index", scale_index)
	c.set_value("display", "filter", filter)
	c.set_value("display", "bars", bars)
	c.set_value("display", "aspect", aspect)
	c.save(path)

## Put the choices into effect on a window. Window size and position are only touched in windowed mode. The engine's own content
## scaling is switched off: the game scales and centres the picture itself (see `layout`), so the mouse maths is ours and exact.
## There is no window size choice: the window opens at 1.5x and the player drags its edge (or goes full screen); the picture always
## scales to fit and the bars fill the rest. The window is only sized when the game opens (and again when it comes back from full screen).
var _sized := false
var _sized_aspect := "square"
var _windowed_size := Vector2i.ZERO

func apply(win: Window) -> void:
	RenderingServer.set_default_clear_color(Color.BLACK)
	win.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	win.unresizable = false
	if fullscreen:
		if win.mode != Window.MODE_FULLSCREEN:
			_windowed_size = win.size
			win.mode = Window.MODE_FULLSCREEN
		return
	var came_back := win.mode == Window.MODE_FULLSCREEN
	if came_back:
		win.mode = Window.MODE_WINDOWED
	if _sized and not came_back and aspect == _sized_aspect:
		return # an ordinary change (side bars, picture): the window stays as the player left it
	var reshaped := _sized and aspect != _sized_aspect # the shape changed: the window takes the new shape
	_sized = true
	_sized_aspect = aspect
	var size := _windowed_size if (came_back and _windowed_size.x > 0 and not reshaped) else window_size()
	win.size = size
	var area := DisplayServer.screen_get_usable_rect(win.current_screen)
	if area.size.x > 0:
		win.position = area.position + (area.size - size) / 2

## How the picture sits in a window: {scale, origin}. The picture is as big as fits (whole numbers only when `whole`), centred.
## `stretch` is how much taller than wide a picture pixel is (1.0, or 1.2 for the original 4:3 look); "scale" is the width factor and
## "scale_y" the height factor.
static func layout(window_size_px: Vector2, base_size: Vector2i, whole: bool, stretch: float = 1.0) -> Dictionary:
	var eff := Vector2(base_size.x, base_size.y * stretch)
	var fit := minf(window_size_px.x / eff.x, window_size_px.y / eff.y)
	var s := maxf(fit, 0.05)
	if whole and fit >= 1.0:
		s = floorf(fit)
	var origin := ((window_size_px - eff * s) / 2.0).floor()
	return {"scale": s, "scale_y": s * stretch, "origin": origin}
