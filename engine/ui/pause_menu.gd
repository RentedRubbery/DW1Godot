class_name TinselPauseMenu
extends RefCounted

## The original game's options menu (ScummVM dialogs.cpp, Tinsel 1 values), step 16.
## Pages: MAIN (the F1 menu: eight text boxes), SOUND ("mixing desk": three sliders with the big
## golden ball), SUBTITLES (tick/cross toggle), RESTART and QUIT (heading + cross/tick buttons).
## Text comes from the game itself: DECCSTRINGS hands over 20 string ids (host.config_strings).
## All art is the DECINVW film the inventory windows use (groove reel 30, ball reel 34,
## cross 40/41/42, tick 46/47/48). While open the game clock is frozen (caller checks is_open()).
##
## Taken from ScummVM, UNVERIFIED on the real game: window sizes/positions, box colours (TBLUE1 is
## a palette index we have not read), what clicking outside a window does.
## Ours: Esc as the way to open it (the original used F1); Load/Save/Controls greyed until they
## exist; the Subtitles page has no text-speed slider (the engine has no such setting yet) so
## its toggle sits at the top; volumes are whole percents with a linear curve.

enum Page { CLOSED, MAIN, SOUND, SUBTITLES, RESTART, QUIT, LOAD, SAVE, HINTS, DISPLAY, CONTROLS }

const CELL := 26
const TL_W := 5 ## IX_TL width (window frame corner reels 15..18)
const TR_W := 40
const TL_H := 26
const BL_H := 23
const BOX_X := 15 ## FBX / FBY / EDIT_BOX1_WIDTH / BOX_HEIGHT
const BOX_Y := 20
const BOX_W := 145
const BOX_H := 13
const BOX_PITCH := 15 ## BOX_HEIGHT + 2
const GROOVE_W := 115
const GROOVE_H := 25
const SLIDE_RANGE := 81
const SLIDE_MINX := 8
const KNOB_W := 18
const BTN_W := 23
const BTN_H := 19
const STEP := 5
const REEL_GROOVE := 30
const REEL_KNOB := 34
const REEL_CROSS := 40
const REEL_TICK := 46
const TEXT_COL := Color(0.0, 0.702, 1.0)
const BOX_FILL := Color8(0, 0, 31) ## R62: flat colours measured from the original's menu (rows 0,0,31; hovered row 0,0,75)
const BOX_HOT := Color8(0, 0, 75)
const BOX_OFF := Color8(0, 0, 14) ## unverified: no greyed row in the screenshot

## Load / Save dialog (step 31). Window 10x6 cells at (20,16) = 279x179 (ScummVM t1ciSave/t1ciLoad {10, 6, 20, 16}); the inner
## positions below were MEASURED off a recording of the original (ScummVM, Discworld CD/DOS), not read from code:
## list frame (20,24)-(212,171), nine rows of 169x13 at (26,29) pitch 15, tick (232,43), cross (232,92).
const SL_ROWS := 9
const SL_FRAME := Rect2i(20, 24, 192, 147)
const SL_ROW_X := 26
const SL_ROW_Y := 29
const SL_ROW_W := 169
const SL_TICK := Vector2i(232, 43)
const SL_CROSS := Vector2i(232, 92)
const SL_TEXT_X := 2 ## text starts 2-3 px inside a row (measured)
const SL_HEAD_Y := 1 ## measured to about a pixel

## Display page and Game Controls page (ours): rows of "choice" boxes (click, or Left/Right, to step through the values).
const DISP_ROW_X := 16
const DISP_ROW_W := 195
const CTRL_ROW_X := 30
const CTRL_ROW_W := 219
const AUTOSAVE_ROW_Y := 56 ## the autosave row under the subtitles switch, from the window top
const SOUND_ROW_Y := 140 ## the music renderer row under the three sliders, from the window top
const CTRL_HELP_Y := 58 ## first line of the controls list, from the window top
const CTRL_HELP_PITCH := 13
const CTRL_HELP_ACTION_X := 100 ## where the second column starts, from the window left
const DISPLAY_LABEL := "Display"
const DISPLAY_NOTES := {
	"full": "The picture scales to fit; bars fill the rest (drag the window edge to resize it)",
	"filter:sharp": "Hard pixel edges (the original look)",
	"filter:smooth": "Blends the pixels; a little softer",
	"filter:whole": "Whole-number zoom only: crisp, may leave a border",
	"bars": "What fills the space beside the picture",
}

## Hint page (addition 4): a wider window (11 cells = 305 px) with the same list frame, scroll column and tick/cross column as Load/Save.
## The button that opens it sits at the very top-left of the screen (not of the window), shown on the main page while a game is on.
const HINT_FRAME := Rect2i(14, 24, 224, 147)
const HINT_ROW_X := 20
const HINT_ROW_W := 201
const HINT_TICK := Vector2i(258, 43) ## "one more hint"
const HINT_CROSS := Vector2i(258, 92)
const HINT_BUTTON := Vector2i(0, 0)
const HINT_LABEL := "Hints" ## drawn to the right of the button; "" for no label
const HINT_TITLE_COL := Color(1.0, 0.85, 0.3)
const HINT_HEAD := "Hints"
const HINT_NONE := "Nothing to help with right now."
const HINT_MORE := "More help"

## Indices into the DECCSTRINGS list.
const CS_LOAD := 0
const CS_SAVE := 1
const CS_RESTART := 2
const CS_SOUND := 3
const CS_CONTROL := 4
const CS_SUBTITLES := 5
const CS_QUIT := 6
const CS_RESUME := 7
const CS_LOAD_HEADING := 8 ## "Load Game" / "Save Game" (verified in the user's data: strings 5905 / 5906)
const CS_SAVE_HEADING := 9
const CS_RESTART_HEADING := 10
const CS_MUSIC := 11
const CS_SFX := 12
const CS_VOICE := 13
const CS_DISPLAY_SUBS := 18
const CS_QUIT_HEADING := 19

## English wording used only if the game's strings cannot be read.
const FALLBACK := {
	0: "Load a Game", 1: "Save this Game", 2: "Start a new Game", 3: "Sound Control",
	4: "Game Controls", 5: "Subtitles", 6: "Quit Playing", 7: "Resume Playing",
	8: "Load Game", 9: "Save Game", 10: "Restart Game", 11: "Music Volume", 12: "Sound Effects Volume", 13: "Voice Volume",
	18: "Display Subtitles", 19: "Quit Game",
}

var page: int = Page.CLOSED
var selected := 0
var settings: TinselAudioSettings
var host: TinselSceneHost
var pending := "" ## "quit", "restart", "save" or "load" once confirmed; the caller takes it with take_action()
var action_id := "" ## save/load: which save (TinselQuickSave id)
var action_desc := "" ## save: the name typed
var entries: Array = [] ## saves on disk, newest first (TinselQuickSave.list()), read when the dialog opens
var save_reason := "" ## why saving is not possible right now ("" = it is); the caller sets it before open()
var title_mode := false ## opened over the title screen: "Start a new game" needs no "are you sure", it just goes on to the opening
var note := "" ## a line under the window (why Save is greyed)
var first := 0 ## list dialogs: first visible row
var sel := 0 ## list dialogs: selected row (Save: row 0 is the empty "new save" line)
var edit := "" ## Save: the name being typed
var _drag_id := ""
var _text_cache: Dictionary = {}
var _hint_texts: Array = [] ## hint page: what each line says ...
var _hint_meta: Array = [] ## ... and {kind title|text|more|gap|none, id, count}
var _piece_cache: Dictionary = {}
var display: TinselDisplaySettings ## the Display page's choices (the game applies them when `changed` fires)
var gamepad: TinselGamepad ## the Game Controls page's choices
var audio: TinselAudioSystem ## the Sound page's music renderer row (null = no row)
var game: TinselGameSettings ## the Subtitles page's autosave row (null = no row)

func _init(p_settings: TinselAudioSettings, p_display: TinselDisplaySettings = null, p_gamepad: TinselGamepad = null) -> void:
	settings = p_settings
	display = p_display if p_display != null else TinselDisplaySettings.new()
	gamepad = p_gamepad if p_gamepad != null else TinselGamepad.new()

func is_open() -> bool:
	return page != Page.CLOSED

func open(p_host: TinselSceneHost) -> void:
	host = p_host
	_text_cache.clear()
	_piece_cache.clear()
	_go(Page.MAIN, 0)

func close() -> void:
	page = Page.CLOSED
	_drag_id = ""
	note = ""

func take_action() -> String:
	var a := pending
	pending = ""
	return a

func _go(p: int, p_sel: int) -> void:
	page = p
	selected = p_sel
	_drag_id = ""
	note = ""
	if p == Page.LOAD or p == Page.SAVE:
		entries = TinselQuickSave.list(p == Page.LOAD) # the autosave can be loaded, not saved over
		first = 0
		sel = 0
		edit = ""
		_str_cache.clear()
	if p == Page.HINTS:
		first = 0
		sel = 0
		_str_cache.clear()
		_build_hint_rows()
	var list := elements()
	if selected >= 0 and selected < list.size() and not list[selected]["enabled"]:
		_step_selection(1) # never rest on a greyed box

# ------------------------------------------------------------------ layout

## [x, y, cells across, cells down] of each page's window (t1ciOption, t1ciSound, ciSubtitles, t1ciRestart/Quit).
func _spec() -> Array:
	match page:
		Page.SOUND: return [20, 16, 10, 6] # the game's own window is 5 cells; one more for the renderer row (ours)
		Page.SUBTITLES: return [20, 16, 10, 3]
		Page.RESTART, Page.QUIT: return [98, 53, 4, 2]
		Page.LOAD, Page.SAVE: return [20, 16, 10, 6]
		Page.HINTS: return [7, 10, 11, 6]
		Page.DISPLAY: return [47, 40, 8, 3]
		Page.CONTROLS: return [20, 16, 10, 6]
	return [72, 10, 6, 6] # nine boxes now (Display is ours), so the window is one cell taller and sits higher

func window_rect() -> Rect2i:
	var s := _spec()
	return Rect2i(s[0], s[1], TL_W + (s[2] - 1) * CELL + TR_W, TL_H + (s[3] - 1) * CELL + BL_H)

## The things on the current page, in selection order:
## {id, kind box|slider|toggle|button, rect (frame coordinates), enabled, cs (string index), key}
func elements() -> Array:
	var wr := window_rect()
	var out: Array = []
	match page:
		Page.MAIN:
			var rows := [
				["load", CS_LOAD, true], ["save", CS_SAVE, save_reason == ""], ["restart", CS_RESTART, true],
				["display", -1, true], ["sound", CS_SOUND, true], ["control", CS_CONTROL, true], ["subtitles", CS_SUBTITLES, true],
				["quit", CS_QUIT, true], ["resume", CS_RESUME, true]]
			for i in rows.size():
				var box := {"id": rows[i][0], "kind": "box", "enabled": rows[i][2], "cs": rows[i][1],
					"rect": Rect2i(wr.position.x + BOX_X, wr.position.y + BOX_Y + i * BOX_PITCH, BOX_W, BOX_H)}
				if rows[i][0] == "display":
					box["text"] = DISPLAY_LABEL
				out.append(box)
			if hints_available():
				out.append({"id": "hints", "kind": "button", "enabled": true, "cs": -1, "reel": REEL_TICK,
					"rect": Rect2i(HINT_BUTTON, Vector2i(BTN_W, BTN_H))})
		Page.SOUND:
			var keys := ["music", "sfx", "speech"]
			for i in 3:
				out.append({"id": keys[i], "kind": "slider", "enabled": true, "cs": CS_MUSIC + i, "key": keys[i],
					"rect": Rect2i(wr.position.x + 142, wr.position.y + 25 + 40 * i, GROOVE_W, GROOVE_H)})
			if audio != null:
				out.append({"id": "renderer", "kind": "choice", "enabled": audio.driver_ids().size() > 1, "cs": -1,
					"text": "Music: " + TinselAudioSystem.driver_short(audio.current_driver_id()),
					"rect": Rect2i(wr.position.x + CTRL_ROW_X, wr.position.y + SOUND_ROW_Y, CTRL_ROW_W, BOX_H)})
		Page.DISPLAY:
			var dv := [["full", "Full screen: " + ("On" if display.fullscreen else "Off"), true],
				["filter", "Picture: " + display.filter_text(), true], ["bars", "Side bars: " + display.bars_text(), true]]
			for i in dv.size():
				out.append({"id": dv[i][0], "kind": "choice", "enabled": dv[i][2], "cs": -1, "text": dv[i][1],
					"rect": Rect2i(wr.position.x + DISP_ROW_X, wr.position.y + BOX_Y + i * BOX_PITCH, DISP_ROW_W, BOX_H)})
		Page.CONTROLS:
			out.append({"id": "device", "kind": "choice", "enabled": true, "cs": -1, "text": "Input: " + gamepad.device_text(),
				"rect": Rect2i(wr.position.x + CTRL_ROW_X, wr.position.y + BOX_Y, CTRL_ROW_W, BOX_H)})
			out.append({"id": "pad", "kind": "choice", "enabled": gamepad.using_controller(), "cs": -1, "text": "Controller: " + gamepad.pad_text(),
				"rect": Rect2i(wr.position.x + CTRL_ROW_X, wr.position.y + BOX_Y + BOX_PITCH, CTRL_ROW_W, BOX_H)})
		Page.SUBTITLES:
			out.append({"id": "subs", "kind": "toggle", "enabled": true, "cs": CS_DISPLAY_SUBS,
				"rect": Rect2i(wr.position.x + 142, wr.position.y + 20, BTN_W, BTN_H)})
			if game != null:
				out.append({"id": "autosave", "kind": "choice", "enabled": true, "cs": -1, "text": "Autosave: " + ("On" if game.autosave else "Off"),
					"rect": Rect2i(wr.position.x + CTRL_ROW_X, wr.position.y + AUTOSAVE_ROW_Y, CTRL_ROW_W, BOX_H)})
		Page.LOAD, Page.SAVE:
			out.append({"id": "tick", "kind": "button", "enabled": true, "cs": -1, "reel": REEL_TICK,
				"rect": Rect2i(wr.position + SL_TICK, Vector2i(BTN_W, BTN_H))})
			out.append({"id": "cross", "kind": "button", "enabled": true, "cs": -1, "reel": REEL_CROSS,
				"rect": Rect2i(wr.position + SL_CROSS, Vector2i(BTN_W, BTN_H))})
		Page.HINTS:
			out.append({"id": "tick", "kind": "button", "enabled": true, "cs": -1, "reel": REEL_TICK,
				"rect": Rect2i(wr.position + HINT_TICK, Vector2i(BTN_W, BTN_H))})
			out.append({"id": "cross", "kind": "button", "enabled": true, "cs": -1, "reel": REEL_CROSS,
				"rect": Rect2i(wr.position + HINT_CROSS, Vector2i(BTN_W, BTN_H))})
		Page.RESTART, Page.QUIT:
			out.append({"id": "cross", "kind": "button", "enabled": true, "cs": -1, "reel": REEL_CROSS,
				"rect": Rect2i(wr.position.x + 30, wr.position.y + 28, BTN_W, BTN_H)})
			out.append({"id": "tick", "kind": "button", "enabled": true, "cs": -1, "reel": REEL_TICK,
				"rect": Rect2i(wr.position.x + 70, wr.position.y + 28, BTN_W, BTN_H)})
	return out

## Knob left edge for a slider at this percent (groove x + SLIDE_MINX + 81 * v / 100).
func knob_x(groove: Rect2i, pct: int) -> int:
	return groove.position.x + SLIDE_MINX + SLIDE_RANGE * pct / 100

func _element_at(p: Vector2i) -> int:
	var list := elements()
	for i in list.size():
		if list[i]["rect"].has_point(p):
			return i
	return -1

## Position of a box on the main page (looked up as if the main page were showing: `_back` calls it while another page is).
func _main_index(id: String) -> int:
	var keep := page
	page = Page.MAIN
	var i := _index_of(id)
	page = keep
	return i

func _index_of(id: String) -> int:
	var list := elements()
	for i in list.size():
		if list[i]["id"] == id:
			return i
	return 0

# ------------------------------------------------------------------ actions

func activate(i: int) -> void:
	var list := elements()
	if i < 0 or i >= list.size() or not list[i]["enabled"]:
		return
	match list[i]["id"]:
		"resume": close()
		"load": _go(Page.LOAD, 0)
		"save": _go(Page.SAVE, 0)
		"hints": _go(Page.HINTS, 0)
		"sound": _go(Page.SOUND, 0)
		"display": _go(Page.DISPLAY, 0)
		"control": _go(Page.CONTROLS, 0)
		"size", "full", "filter", "bars", "device", "pad", "renderer", "autosave": _cycle_choice(String(list[i]["id"]), 1)
		"subtitles": _go(Page.SUBTITLES, 0)
		"restart":
			if title_mode:
				pending = "restart"
				close()
			else:
				_go(Page.RESTART, 0) # cross first = the safe choice
		"quit": _go(Page.QUIT, 0)
		"subs":
			if host != null:
				host.subtitles = not host.subtitles
		"cross": _back()
		"tick":
			if page == Page.LOAD or page == Page.SAVE or page == Page.HINTS:
				_confirm()
				return
			pending = "restart" if page == Page.RESTART else "quit"
			close()

## Leave the current page for the main menu, selecting the row that opened it.
func _back() -> void:
	var from := page
	match from:
		Page.SOUND: _go(Page.MAIN, _main_index("sound"))
		Page.DISPLAY: _go(Page.MAIN, _main_index("display"))
		Page.CONTROLS: _go(Page.MAIN, _main_index("control"))
		Page.SUBTITLES: _go(Page.MAIN, _main_index("subtitles"))
		Page.LOAD: _go(Page.MAIN, 0)
		Page.SAVE: _go(Page.MAIN, 1)
		Page.RESTART: _go(Page.MAIN, 2)
		Page.QUIT: _go(Page.MAIN, _main_index("quit"))
		Page.HINTS: _go(Page.MAIN, _main_index("hints"))
		_: close()

func adjust(i: int, dir: int, fine: bool = false) -> void:
	var list := elements()
	if i < 0 or i >= list.size():
		return
	if list[i]["kind"] == "slider":
		var k: String = list[i]["key"]
		settings.set_percent(k, settings.get_percent(k) + dir * (1 if fine else STEP))
	elif list[i]["kind"] == "toggle":
		activate(i)
	elif list[i]["kind"] == "choice" and list[i]["enabled"]:
		_cycle_choice(String(list[i]["id"]), dir)

func _cycle_choice(id: String, dir: int) -> void:
	match id:
		"size", "full", "filter", "bars": display.cycle(id, dir)
		"device", "pad": gamepad.cycle(id, dir)
		"autosave":
			if game != null:
				game.toggle_autosave()
		"renderer":
			if audio != null and audio.driver_ids().size() > 1:
				var n := audio.driver_ids().size()
				audio.set_driver((audio.current_driver() + dir + n) % n)

func _step_selection(dir: int) -> void:
	var list := elements()
	var n := list.size()
	if selected < 0:
		selected = -1 if dir > 0 else 0
	for _i in n:
		selected = (selected + dir + n) % n
		if list[selected]["enabled"]:
			return

func key(keycode: int, shift: bool = false) -> void:
	if page == Page.LOAD or page == Page.SAVE or page == Page.HINTS:
		_list_key(keycode)
		return
	match keycode:
		KEY_ESCAPE:
			_back()
		KEY_UP:
			_step_selection(-1)
		KEY_DOWN:
			_step_selection(1)
		KEY_LEFT:
			if page == Page.RESTART or page == Page.QUIT:
				_step_selection(-1)
			else:
				adjust(selected, -1, shift)
		KEY_RIGHT:
			if page == Page.RESTART or page == Page.QUIT:
				_step_selection(1)
			else:
				adjust(selected, 1, shift)
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
			if selected >= 0:
				activate(selected)

## Mouse: hover selects, press clicks / starts a slider drag, release ends it.
func point(p: Vector2i) -> void:
	_last_point = p
	if _scroll_drag:
		_scroll_to_y(p.y)
		return
	if _drag_id != "":
		_set_from_x(_drag_id, p.x)
		return
	var i := _element_at(p)
	if i >= 0 and elements()[i]["enabled"]:
		selected = i
	elif i < 0 and TinselFixes.on(TinselFixes.MENU_UNHOVER):
		selected = -1 # R61: leaving a box un-highlights it (the arrow keys start again from the top/bottom)

func press(p: Vector2i) -> void:
	_last_point = p
	if page == Page.LOAD or page == Page.SAVE or page == Page.HINTS:
		if _list_press(p):
			return
	var i := _element_at(p)
	if i >= 0 and not elements()[i]["enabled"] and elements()[i]["id"] == "save" and save_reason != "":
		note = "Can't save now: " + save_reason
		return
	if i < 0:
		if not window_rect().has_point(p):
			_back() # a click outside the window closes it (unverified)
		return
	var el: Dictionary = elements()[i]
	if not el["enabled"]:
		return
	selected = i
	if el["kind"] == "slider":
		_drag_id = el["key"]
		_set_from_x(_drag_id, p.x)
	elif (el["kind"] == "button" or el["kind"] == "toggle") and TinselFixes.on(TinselFixes.BUTTON_PRESSED):
		_pressed = i # acts when the mouse is let go over it
	else:
		activate(i)

var _pressed: int = -1
var _last_point: Vector2i

func release() -> void:
	_drag_id = ""
	_scroll_drag = false
	if _pressed >= 0:
		var i := _pressed
		_pressed = -1
		if _element_at(_last_point) == i:
			activate(i)

func is_dragging() -> bool:
	return _drag_id != "" or _scroll_drag

# ------------------------------------------------------------------ load / save dialog (step 31)

var _scroll_drag := false
var _str_cache: Dictionary = {}

func _rows() -> Array: ## what each list line says (Save: line 0 is the new, empty one)
	if page == Page.HINTS:
		return _hint_texts
	var out: Array = []
	if page == Page.SAVE:
		out.append("")
	for e in entries:
		out.append(String(e["desc"]))
	return out

func _max_first() -> int:
	return maxi(0, _rows().size() - SL_ROWS)

func _frame_abs() -> Rect2i:
	var fr := HINT_FRAME if page == Page.HINTS else SL_FRAME
	return Rect2i(window_rect().position + fr.position, fr.size)

func row_rect(vis: int) -> Rect2i: ## frame coordinates of visible row `vis`
	var wr := window_rect()
	if page == Page.HINTS:
		return Rect2i(wr.position.x + HINT_ROW_X, wr.position.y + SL_ROW_Y + vis * BOX_PITCH, HINT_ROW_W, BOX_H)
	return Rect2i(wr.position.x + SL_ROW_X, wr.position.y + SL_ROW_Y + vis * BOX_PITCH, SL_ROW_W, BOX_H)

func arrow_rect(up: bool) -> Rect2i:
	var f := _frame_abs()
	return Rect2i(f.end.x - 12, f.position.y if up else f.end.y - 14, 12, 14)

## The scroll ball rides the groove from 11 px under the frame top (about where it rests with nothing to scroll in the recording) to 20 px
## above its foot (the inventory's measurement; unverified here).
func ball_track() -> Vector2i:
	var f := _frame_abs()
	return Vector2i(f.position.y + 11, f.end.y - 20)

func ball_pos() -> Vector2i:
	var f := _frame_abs()
	var tr := ball_track()
	var mf := maxi(1, _max_first())
	return Vector2i(f.end.x - 12 + (2 if TinselFixes.on(TinselFixes.SCROLL_BALL_CENTRED) else -2), tr.x + (tr.y - tr.x) * first / mf)

func _scroll_to_y(y: int) -> void:
	var tr := ball_track()
	var f := clampf(float(y - 4 - tr.x) / float(maxi(1, tr.y - tr.x)), 0.0, 1.0)
	first = roundi(f * _max_first())

func _show_sel() -> void:
	if sel < first:
		first = sel
	elif sel >= first + SL_ROWS:
		first = sel - SL_ROWS + 1
	first = clampi(first, 0, _max_first())

func _select(a: int) -> void:
	var n := _rows().size()
	if n == 0:
		return
	sel = clampi(a, 0, n - 1)
	if page == Page.SAVE:
		edit = "" if sel == 0 else String(entries[sel - 1]["desc"]).left(TinselQuickSave.DESC_MAX)
	_show_sel()

func wheel(dir: int) -> void:
	if page == Page.LOAD or page == Page.SAVE or page == Page.HINTS:
		first = clampi(first + dir * 3, 0, _max_first())

func _list_press(p: Vector2i) -> bool:
	if arrow_rect(true).has_point(p):
		first = clampi(first - 1, 0, _max_first())
		return true
	if arrow_rect(false).has_point(p):
		first = clampi(first + 1, 0, _max_first())
		return true
	var f := _frame_abs()
	if p.x >= f.end.x - 12 and f.has_point(p):
		_scroll_drag = true # the groove between the arrows: the ball follows the pointer
		_scroll_to_y(p.y)
		return true
	for v in SL_ROWS:
		if row_rect(v).has_point(p):
			if first + v < _rows().size():
				_select(first + v)
				if page == Page.HINTS and _hint_meta[sel]["kind"] == "more":
					_confirm()
			return true
	return false

func _list_key(keycode: int) -> void:
	match keycode:
		KEY_ESCAPE: _back()
		KEY_UP: _select(sel - 1)
		KEY_DOWN: _select(sel + 1)
		KEY_PAGEUP: _select(sel - SL_ROWS)
		KEY_PAGEDOWN: _select(sel + SL_ROWS)
		KEY_HOME: _select(0)
		KEY_END: _select(_rows().size() - 1)
		KEY_BACKSPACE:
			if page == Page.SAVE and edit.length() > 0:
				edit = edit.left(edit.length() - 1)
		KEY_ENTER, KEY_KP_ENTER: _confirm()

## A typed character (Save only).
func typed(unicode: int) -> void:
	if page != Page.SAVE or unicode < 32 or unicode > 126 or edit.length() >= TinselQuickSave.DESC_MAX:
		return
	var t := _text_img(edit + char(unicode) + "-")
	if t != null and t.get_width() > SL_ROW_W - 2 * SL_TEXT_X - 2:
		return # the line is full
	edit += char(unicode)

## Tick: Save writes the name typed (over the highlighted save, or as a new one); Load loads the highlighted save.
func _confirm() -> void:
	if page == Page.HINTS:
		_hint_more()
		return
	if page == Page.SAVE:
		var name := edit.strip_edges()
		if name == "":
			return # nothing typed (unverified: the original may do the same)
		var id := TinselQuickSave.new_id() if sel == 0 else String(entries[sel - 1]["id"])
		if id == "":
			note = "No free save slot (%d are used)" % TinselQuickSave.MAX_SAVES
			return
		action_id = id
		action_desc = name
		pending = "save"
		close()
	elif page == Page.LOAD:
		if sel >= entries.size():
			return
		action_id = String(entries[sel]["id"])
		pending = "load"
		close()

func _text_img(t: String, col: Color = TEXT_COL) -> Image:
	if t == "":
		return null
	var key := t if col == TEXT_COL else t + "#" + col.to_html()
	if not _str_cache.has(key):
		if _str_cache.size() > 3000:
			_str_cache.clear()
		var tt := host._make_text(t.to_ascii_buffer(), host.font_for(host.tag_font_handle), col, 0, 0, "tag")
		_str_cache[key] = tt.image if tt != null else null
	return _str_cache[key]

func _set_from_x(key_id: String, x: int) -> void:
	for el in elements():
		if el["kind"] == "slider" and el["key"] == key_id:
			var g: Rect2i = el["rect"]
			# the ball follows the pointer by its centre
			var pct := roundi(100.0 * (x - KNOB_W / 2 - (g.position.x + SLIDE_MINX)) / float(SLIDE_RANGE))
			settings.set_percent(key_id, pct)

# ------------------------------------------------------------------ text and art

func _string_bytes(cs: int) -> PackedByteArray:
	if host != null and host.strings != null and host.config_strings.size() > cs and cs >= 0:
		var b := host.strings.get_bytes(host.config_strings[cs])
		if not b.is_empty():
			return b
	return String(FALLBACK.get(cs, "")).to_ascii_buffer()

func _label(cs: int) -> Image:
	if not _text_cache.has(cs):
		var bytes := _string_bytes(cs)
		var t := host._make_text(bytes, host.font_for(host.tag_font_handle), TEXT_COL, 0, 0, "tag") if not bytes.is_empty() else null
		_text_cache[cs] = t.image if t != null else null
	return _text_cache[cs]

## {image, top_left} for a DECINVW reel (first frame), or null.
func _piece(reel: int) -> Variant:
	if _piece_cache.has(reel):
		return _piece_cache[reel]
	var res: Variant = null
	if host != null and host.inv_window_film != 0:
		var film := TinselStructs.read_film(host.rm, host.inv_window_film)
		if film != null and reel < film.reels.size():
			var pl := TinselReelPlayer.for_film_reel(host.rm, film, reel)
			if pl != null:
				pl.tick()
				var ps := pl.pieces()
				if not ps.is_empty():
					res = {"image": ps[0].image, "top_left": ps[0].top_left}
	_piece_cache[reel] = res
	return res

func _blit(img: Image, src: Image, pos: Vector2i) -> void:
	if src != null:
		img.blend_rect(src, Rect2i(Vector2i.ZERO, src.get_size()), pos)

func _blit_piece(img: Image, reel: int, pos: Vector2i) -> void:
	var p: Variant = _piece(reel)
	if p != null:
		_blit(img, p["image"], pos + p["top_left"])

func _fill(img: Image, r: Rect2i, c: Color) -> void:
	if r.size.x <= 0 or r.size.y <= 0:
		return
	var f := Image.create(r.size.x, r.size.y, false, Image.FORMAT_RGBA8)
	f.fill(c)
	img.blend_rect(f, Rect2i(Vector2i.ZERO, r.size), r.position)

## Draw over the finished frame. `ui` supplies the window frame (the same lines and corners as the inventory).
func compose(img: Image, ui: TinselInventoryUI) -> void:
	if not is_open() or host == null:
		return
	var wr := window_rect()
	ui.translucent_panel(img, wr, ui.rt.scheduler.tick_count) if ui != null else _fill(img, wr, TinselInventoryUI.BODY_FILL)
	if ui != null:
		ui._draw_border(img, wr)
		ui._draw_corners(img, wr, true)
	if page == Page.RESTART or page == Page.QUIT:
		var head := _label(CS_RESTART_HEADING if page == Page.RESTART else CS_QUIT_HEADING)
		if head != null:
			_blit(img, head, Vector2i(wr.position.x + (wr.size.x - head.get_width()) / 2, wr.position.y + 11))
	if page == Page.LOAD or page == Page.SAVE or page == Page.HINTS:
		_compose_list(img, ui, wr)
	if page == Page.CONTROLS:
		_compose_help(img, wr)
	var shown_note := note if note != "" else _page_note()
	if shown_note != "":
		var nt := _text_img(shown_note)
		if nt != null:
			_blit(img, nt, Vector2i(wr.position.x + (wr.size.x - nt.get_width()) / 2, wr.end.y + 4))
	var list := elements()
	for i in list.size():
		var el: Dictionary = list[i]
		var r: Rect2i = el["rect"]
		var hot := i == selected
		match el["kind"]:
			"box", "choice":
				_fill(img, r, BOX_OFF if not el["enabled"] else (BOX_HOT if hot else BOX_FILL))
				var t := _text_img(String(el["text"])) if el.has("text") else _label(el["cs"])
				if t != null:
					_blit(img, t, Vector2i(r.position.x + (r.size.x - t.get_width()) / 2, r.position.y))
			"slider":
				_blit_piece(img, REEL_GROOVE, r.position)
				var pct: int = settings.get_percent(el["key"])
				_blit_piece(img, REEL_KNOB, Vector2i(knob_x(r, pct), r.position.y))
				_right_label(img, el["cs"], r)
			"toggle":
				var base := REEL_TICK if host.subtitles else REEL_CROSS
				_blit_piece(img, base + (1 if i == _pressed else (2 if hot else 0)), r.position) # R70: pressed picture while held
				_right_label(img, el["cs"], r)
			"button":
				_blit_piece(img, el["reel"] + (1 if i == _pressed else (2 if hot else 0)), r.position)
				if el["id"] == "hints" and HINT_LABEL != "":
					_blit(img, _text_img(HINT_LABEL), Vector2i(r.end.x + 3, r.position.y + 6))

## A Load/Save line that fits its row: too wide and "Autosave: " becomes "Auto: ", and if that is still too wide it is cut with "...".
func _fit_row(t: String, col: Color) -> Image:
	var max_w := SL_ROW_W - 2 * SL_TEXT_X
	var ti := _text_img(t, col)
	if ti == null or ti.get_width() <= max_w:
		return ti
	if t.begins_with("Autosave: "):
		t = "Auto: " + t.substr(10)
		ti = _text_img(t, col)
		if ti.get_width() <= max_w:
			return ti
	var cut := t
	while cut.length() > 4:
		cut = cut.left(cut.length() - 1)
		ti = _text_img(cut.strip_edges() + "...", col)
		if ti.get_width() <= max_w:
			return ti
	return ti

func _compose_list(img: Image, ui: TinselInventoryUI, wr: Rect2i) -> void:
	var head := _text_img(HINT_HEAD) if page == Page.HINTS else _label(CS_SAVE_HEADING if page == Page.SAVE else CS_LOAD_HEADING)
	if head != null:
		_blit(img, head, Vector2i(wr.position.x + (wr.size.x - head.get_width()) / 2, wr.position.y + SL_HEAD_Y))
	var rows := _rows()
	for v in SL_ROWS:
		var r := row_rect(v)
		var a := first + v
		var lit := a == sel and a < rows.size()
		if page == Page.HINTS and a < rows.size() and sel < _hint_meta.size() and String(_hint_meta[a]["kind"]) != "gap":
			lit = String(_hint_meta[a]["id"]) == String(_hint_meta[sel]["id"]) and String(_hint_meta[sel]["id"]) != "" # the whole puzzle lights up
		_fill(img, r, BOX_HOT if lit else BOX_FILL)
		if a < rows.size():
			var t := String(rows[a])
			if page == Page.SAVE and a == sel:
				t = edit + "-" # the typing mark
			var col := TEXT_COL
			if page == Page.HINTS and String(_hint_meta[a]["kind"]) == "title":
				col = HINT_TITLE_COL
			var ti := _text_img(t, col) if page == Page.HINTS else _fit_row(t, col)
			if ti != null:
				var tx := r.position.x + SL_TEXT_X
				if page == Page.HINTS and String(_hint_meta[a]["kind"]) == "more":
					tx = r.position.x + (r.size.x - ti.get_width()) / 2
				_blit(img, ti, Vector2i(tx, r.position.y))
	# The list's own frame with its scroll column, as the recording shows it: border, a groove line the full height, the small
	# ^ and v caps at its ends (cut from the inventory window's corner reels 16 / 18, whose title divider the original's
	# list does not have), white corner dots, the ball (reel 0) under the top cap.
	var f := _frame_abs()
	if ui != null:
		ui._draw_border(img, f)
		ui._line_v(img, f.end.x - 12, f.position.y + 2, f.size.y - 4)
		var p15: Image = ui._win_piece(15)
		var p16: Image = ui._win_piece(16)
		var p17: Image = ui._win_piece(17)
		var p18: Image = ui._win_piece(18)
		if p15 != null:
			_blit(img, p15.get_region(Rect2i(0, 0, 5, 3)), f.position)
		if p17 != null:
			_blit(img, p17.get_region(Rect2i(0, p17.get_height() - 3, 5, 3)), Vector2i(f.position.x, f.end.y - 3))
		if p16 != null:
			_blit(img, p16.get_region(Rect2i(p16.get_width() - 5, 0, 5, 3)), Vector2i(f.end.x - 5, f.position.y))
			_blit(img, p16.get_region(Rect2i(28, 17, 12, 5)), Vector2i(f.end.x - 12, f.position.y + 3)) # ^
		if p18 != null:
			_blit(img, p18.get_region(Rect2i(p18.get_width() - 5, p18.get_height() - 3, 5, 3)), Vector2i(f.end.x - 5, f.end.y - 3))
			_blit(img, p18.get_region(Rect2i(28, 16, 12, 4)), Vector2i(f.end.x - 12, f.end.y - 6)) # v
		var bi: Image = ui._win_piece(0)
		if bi != null:
			_blit(img, bi, ball_pos())

## The controls list under the two choices on the Game Controls page.
func _compose_help(img: Image, wr: Rect2i) -> void:
	var lines := TinselGamepad.help_lines(gamepad.device, gamepad.pad)
	for i in lines.size():
		var y := wr.position.y + CTRL_HELP_Y + i * CTRL_HELP_PITCH
		_blit(img, _text_img(String(lines[i][0]), HINT_TITLE_COL), Vector2i(wr.position.x + CTRL_ROW_X, y))
		_blit(img, _text_img(String(lines[i][1])), Vector2i(wr.position.x + CTRL_HELP_ACTION_X, y))

## The line under the window that belongs to the page itself (the selected setting's explanation, a missing controller).
func _page_note() -> String:
	if page == Page.DISPLAY:
		var list := elements()
		if selected >= 0 and selected < list.size():
			var id := String(list[selected]["id"])
			if id == "filter":
				return String(DISPLAY_NOTES["filter:" + display.filter])
			return String(DISPLAY_NOTES.get(id, ""))
	elif page == Page.SUBTITLES and game != null:
		return "Saves when you arrive somewhere new. The white Luggage shows when it does."
	elif page == Page.SOUND and audio != null:
		var sl := elements()
		if selected >= 0 and selected < sl.size() and String(sl[selected]["id"]) == "renderer":
			return audio.driver_note(audio.current_driver_id())
	elif page == Page.CONTROLS and gamepad.using_controller() and Input.get_connected_joypads().is_empty():
		return "No controller found: plug one in"
	return ""

## Label right-aligned to end 4 px left of the control (MDTEXT_XOFF / MDTEXT_YOFF).
func _right_label(img: Image, cs: int, r: Rect2i) -> void:
	var t := _label(cs)
	if t != null:
		_blit(img, t, Vector2i(r.position.x - 4 - t.get_width(), r.position.y + 6))

# ------------------------------------------------------------------ hint page (addition 4)

## Is the hint button offered: during the game, not on the title (or the opening, or the credits).
func hints_available() -> bool:
	if host == null or host.info == null or not TinselAdditions.on(TinselAdditions.HINT_SHEET):
		return false
	return not TinselAdditions.HINT_NO_BUTTON_SCENES.has(host.info.name.to_upper())

## Break `text` into lines no wider than `max_w` pixels.
func _wrap(text: String, max_w: int, col: Color) -> Array:
	var lines: Array = []
	var cur := ""
	for word in text.split(" ", false):
		var tryl := word if cur == "" else cur + " " + word
		var im := _text_img(tryl, col)
		if cur != "" and im != null and im.get_width() > max_w:
			lines.append(cur)
			cur = word
		else:
			cur = tryl
	if cur != "":
		lines.append(cur)
	return lines

## The page's lines: for every open puzzle its title, the hints asked for so far, and a "More help" line while there are more.
func _build_hint_rows() -> void:
	_hint_texts = []
	_hint_meta = []
	var w := HINT_ROW_W - 2 * SL_TEXT_X - 8
	var open := TinselHints.active(host)
	for e in open:
		var id: String = e["id"]
		for ln in _wrap(String(e["title"]), w, HINT_TITLE_COL):
			_hint_texts.append(ln)
			_hint_meta.append({"kind": "title", "id": id, "key": "", "count": 0})
		for st in TinselHints.stages(host, e):
			var texts: Array = st["texts"]
			for k in int(st["shown"]):
				var first_line := true
				for ln in _wrap("%s" % texts[k], w, TEXT_COL):
					_hint_texts.append(ln if first_line else "   " + ln)
					_hint_meta.append({"kind": "text", "id": id, "key": st["key"], "count": texts.size()})
					first_line = false
			if st["more"]:
				_hint_texts.append(HINT_MORE)
				_hint_meta.append({"kind": "more", "id": id, "key": st["key"], "count": texts.size()})
		_hint_texts.append("")
		_hint_meta.append({"kind": "gap", "id": "", "key": "", "count": 0})
	if open.is_empty():
		for ln in _wrap(HINT_NONE, w, TEXT_COL):
			_hint_texts.append(ln)
			_hint_meta.append({"kind": "none", "id": "", "key": "", "count": 0})

## One more hint for the puzzle of the selected line (the tick button, Enter, or a click on its "More help" line).
func _hint_more() -> void:
	if sel < 0 or sel >= _hint_meta.size():
		return
	# whatever line is highlighted: ask for the next hint of its puzzle's open stage (the one with the "More help" line)
	var id := String(_hint_meta[sel]["id"])
	var key := ""
	for m in _hint_meta:
		if String(m["id"]) == id and String(m["kind"]) == "more":
			key = String(m["key"])
	if id == "" or key == "":
		return
	var count := 0
	for m in _hint_meta:
		if String(m["key"]) == key and String(m["kind"]) == "more":
			count = int(m["count"])
	if count == 0 or TinselHints.level(key) >= count:
		return
	TinselHints.reveal_next(key, count)
	_build_hint_rows()
	# keep the newest hint in view: select the last hint line of this stage
	for i in range(_hint_meta.size() - 1, -1, -1):
		if String(_hint_meta[i]["key"]) == key and String(_hint_meta[i]["kind"]) == "text":
			sel = i
			break
	_show_sel()
