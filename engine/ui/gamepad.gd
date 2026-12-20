class_name TinselGamepad
extends RefCounted

## Controller support and the "Game Controls" page's choices (kept in controls.cfg (in the game's data/user folder) [controls]).
##   device   "kbm" (keyboard and mouse) or "controller"
##   pad      "xbox" or "playstation": only changes the names shown; the buttons are the same places on either
## Layout (the same on every controller):
##   right stick   moves the cursor
##   bottom button (A / Cross)    single click: move / select
##   left button   (X / Square)   double click: use
##   top button    (Y / Triangle) right click: look at
##   right button  (B / Circle)   skip the scene or the line being spoken
##   Start (Options)              pause menu (in the menu: close it)
## In the pause menu the D-pad moves the highlight, A (after the D-pad) picks it, B goes back.
## Godot names the buttons by position (JOY_BUTTON_A is the bottom one on both makes), so one table serves both.

signal changed

static func cfg_path() -> String:
	return TinselPaths.config("controls.cfg")
const DEVICES := ["kbm", "controller"]
const DEVICE_NAMES := ["Keyboard and mouse", "Controller"]
const PADS := ["xbox", "playstation"]
const PAD_NAMES := ["Xbox", "PlayStation"]
const DEAD_ZONE := 0.22
const CURSOR_SPEED := 320.0 ## picture pixels (of the 640-wide base) a second at full tilt

var device := "kbm"
var pad := "xbox"

func device_text() -> String:
	return DEVICE_NAMES[maxi(0, DEVICES.find(device))]

func pad_text() -> String:
	return PAD_NAMES[maxi(0, PADS.find(pad))]

func using_controller() -> bool:
	return device == "controller"

func cycle(key: String, dir: int = 1, remember: bool = true) -> void:
	match key:
		"device": device = DEVICES[(maxi(0, DEVICES.find(device)) + dir + DEVICES.size()) % DEVICES.size()]
		"pad": pad = PADS[(maxi(0, PADS.find(pad)) + dir + PADS.size()) % PADS.size()]
		_: return
	changed.emit()
	if remember:
		save()

func load_saved(path: String = "") -> void:
	if path == "":
		path = cfg_path()
	var c := ConfigFile.new()
	if c.load(path) != OK:
		return
	var d := str(c.get_value("controls", "device", "kbm"))
	device = d if DEVICES.has(d) else "kbm"
	var p := str(c.get_value("controls", "pad", "xbox"))
	pad = p if PADS.has(p) else "xbox"

func save(path: String = "") -> void:
	if path == "":
		path = cfg_path()
	var c := ConfigFile.new()
	c.load(path)
	c.set_value("controls", "device", device)
	c.set_value("controls", "pad", pad)
	c.save(path)

## The action a controller button stands for: "click", "double", "right", "skip", "pause", or a D-pad direction; "" for the rest.
static func action_for_button(button: int) -> String:
	match button:
		JOY_BUTTON_A: return "click"
		JOY_BUTTON_X: return "double"
		JOY_BUTTON_Y: return "right"
		JOY_BUTTON_B: return "skip"
		JOY_BUTTON_START: return "pause"
		JOY_BUTTON_DPAD_UP: return "up"
		JOY_BUTTON_DPAD_DOWN: return "down"
		JOY_BUTTON_DPAD_LEFT: return "left"
		JOY_BUTTON_DPAD_RIGHT: return "right_dpad"
	return ""

## How far the cursor moves (picture pixels) for a stick tilt held for `dt` seconds: nothing inside the dead zone, then a
## curve that gives fine control for small tilts and full speed at the rim.
static func stick_step(tilt: Vector2, dt: float) -> Vector2:
	var m := tilt.length()
	if m <= DEAD_ZONE:
		return Vector2.ZERO
	var t := clampf((m - DEAD_ZONE) / (1.0 - DEAD_ZONE), 0.0, 1.0)
	return tilt / m * pow(t, 2.0) * CURSOR_SPEED * dt

## Button names for the page and the tests: action -> label.
static func button_label(action: String, pad_style: String) -> String:
	var ps := pad_style == "playstation"
	match action:
		"click": return "X" if ps else "A"
		"double": return "Square" if ps else "X"
		"right": return "Triangle" if ps else "Y"
		"skip": return "Circle" if ps else "B"
		"pause": return "Options" if ps else "Start"
		"stick": return "Right Stick"
	return ""

## The lines the Game Controls page shows: [input, what it does].
static func help_lines(device_id: String, pad_style: String) -> Array:
	if device_id == "controller":
		return [
			[button_label("stick", pad_style), "Moves the cursor"],
			[button_label("click", pad_style), "Single click: move / select"],
			[button_label("double", pad_style), "Double click: use"],
			[button_label("right", pad_style), "Right click: look at"],
			[button_label("skip", pad_style), "Skip scene / dialogue"],
			[button_label("pause", pad_style), "Pause menu"],
		]
	return [
		["Left click", "Move / select"],
		["Double click", "Use"],
		["Right click", "Look at (also skips scenes)"],
		["Esc", "Pause menu"],
	]
