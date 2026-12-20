class_name TinselGlobalsPanel
extends RefCounted

## Logic of the in-game globals panel (drawing lives in play_scene.gd).
## Two views: VALUES (all globals, filterable, editable) and LOG (every write, newest first).
## Typing filters (number or words from the notes); Up/Down/PageUp/PageDown move; Left/Right change the selected
## value by 1 (Shift: 10); Enter starts typing an exact value, Enter again stores it, Esc cancels; Tab switches view;
## F6 (handled by the caller) toggles "only non-zero".

enum View { VALUES, LOG }

var host: TinselSceneHost
var notes: TinselGlobalNotes
var view: int = View.VALUES
var filter: String = ""
var only_nonzero: bool = false
var selected: int = 0
var editing: bool = false
var edit_text: String = ""

func _init(p_host: TinselSceneHost, p_notes: TinselGlobalNotes) -> void:
	host = p_host
	notes = p_notes

## Rows for the current view: VALUES -> {n, value, text}; LOG -> {n, entry, text}.
func rows() -> Array:
	var out: Array = []
	var f := filter.strip_edges().to_lower()
	if view == View.VALUES:
		for i in host.globals.size():
			if only_nonzero and host.globals[i] == 0:
				continue
			if not _matches(i, f):
				continue
			out.append({"n": i, "value": host.globals[i], "text": notes.text_of(i)})
	else:
		for k in range(host.global_log.size() - 1, -1, -1):
			var e: Dictionary = host.global_log[k]
			if not _matches(e["n"], f) and not (f != "" and (str(e["scene"]).to_lower().contains(f) or str(e["script"]).to_lower().contains(f))):
				continue
			out.append({"n": e["n"], "entry": e, "text": TinselVmHost.format_global_entry(e)})
			if out.size() >= 500:
				break
	return out

func _matches(n: int, f: String) -> bool:
	if f == "":
		return true
	if f.is_valid_int():
		return str(n).begins_with(f)
	var t := notes.text_of(n).to_lower()
	for word in f.split(" ", false):
		if not t.contains(word):
			return false
	return true

func selected_global() -> int:
	var r := rows()
	if r.is_empty():
		return -1
	selected = clampi(selected, 0, r.size() - 1)
	return r[selected]["n"]

func set_value(n: int, value: int) -> void:
	if n >= 0 and n < host.globals.size():
		host.store_global(n, value, null) # logged with script "debug"

## Returns true if the key was used. `unicode` is the typed character (0 for none).
func key(keycode: int, unicode: int, shift: bool) -> bool:
	if editing:
		if keycode == KEY_ESCAPE:
			editing = false
		elif keycode == KEY_ENTER or keycode == KEY_KP_ENTER:
			var n := selected_global()
			if n >= 0 and edit_text.is_valid_int():
				set_value(n, int(edit_text))
			editing = false
		elif keycode == KEY_BACKSPACE:
			edit_text = edit_text.substr(0, edit_text.length() - 1)
		elif (unicode >= 48 and unicode <= 57) or (unicode == 45 and edit_text == ""):
			edit_text += char(unicode)
		return true
	match keycode:
		KEY_TAB:
			view = View.LOG if view == View.VALUES else View.VALUES
			selected = 0
		KEY_UP:
			selected = maxi(0, selected - 1)
		KEY_DOWN:
			selected += 1
			selected_global()
		KEY_PAGEUP:
			selected = maxi(0, selected - 15)
		KEY_PAGEDOWN:
			selected += 15
			selected_global()
		KEY_LEFT, KEY_RIGHT:
			var n := selected_global()
			if n >= 0 and view == View.VALUES:
				set_value(n, host.globals[n] + (10 if shift else 1) * (1 if keycode == KEY_RIGHT else -1))
		KEY_ENTER, KEY_KP_ENTER:
			if view == View.VALUES and selected_global() >= 0:
				editing = true
				edit_text = ""
		KEY_BACKSPACE:
			filter = filter.substr(0, filter.length() - 1)
			selected = 0
		KEY_ESCAPE:
			if filter != "":
				filter = ""
			else:
				return false # let the caller close the panel
		_:
			if unicode >= 32 and unicode < 127:
				filter += char(unicode)
				selected = 0
			else:
				return false
	return true
