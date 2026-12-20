extends SceneTree
## Step 31: Load / Save dialog in the Esc menu. Needs --data=<folder>. Writes /tmp/claude-0/savemenu_*.png.
var fails := 0
var checks := 0
func check(c: bool, msg: String) -> void:
	checks += 1
	if not c:
		fails += 1
		print("FAIL: ", msg)

func _wipe() -> void:
	var d := DirAccess.open(TinselQuickSave.dir())
	if d != null:
		for f in d.get_files():
			DirAccess.remove_absolute(TinselQuickSave.dir() + "/" + f)

func _initialize() -> void:
	TinselFixes.off["click_delay"] = true
	TinselFixes.off["button_pressed"] = true
	var data := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--data="): data = a.substr(7)
	var rm := TinselResourceManager.new()
	if not rm.initialize(data):
		print("no data"); quit(2); return
	var bak := "user://saves_backup_test31"
	_wipe()
	var s := TinselSession.new()
	s.start(rm, rm.handles.find_by_name("DINING.SCN"), 1)
	for i in 200: s.tick()
	var h := s.runtime.host
	var ui := s.runtime.inventory_ui
	var m := TinselPauseMenu.new(TinselAudioSettings.new())

	# empty store: Load opens on an empty list, Save on the new line
	m.save_reason = TinselQuickSave.refusal(s)
	check(m.save_reason == "", "can save here: " + m.save_reason)
	m.open(h)
	check(m.elements()[0]["enabled"] and m.elements()[1]["enabled"], "Load and Save are open")
	m.selected = 1
	m.key(KEY_ENTER)
	check(m.page == TinselPauseMenu.Page.SAVE and m.window_rect() == Rect2i(20, 16, 279, 179), "Save window %s" % m.window_rect())
	check(m._rows() == [""], "empty store: only the new line")
	check(m.elements()[0]["rect"] == Rect2i(252, 59, 23, 19) and m.elements()[1]["rect"] == Rect2i(252, 108, 23, 19), "tick / cross positions")
	check(m.row_rect(0) == Rect2i(46, 45, 169, 13) and m.row_rect(1).position.y == 60, "row layout %s" % m.row_rect(0))
	# nothing typed: tick does nothing
	m.press(m.elements()[0]["rect"].get_center())
	check(m.is_open() and m.pending == "", "tick with no name does nothing")
	# type a name
	for ch in "test":
		m.typed(ch.unicode_at(0))
	check(m.edit == "test", "typed: " + m.edit)
	m.key(KEY_BACKSPACE)
	m.typed("t".unicode_at(0))
	m.typed(7) # control characters are ignored
	check(m.edit == "test", "backspace + retype")
	for i in 80:
		m.typed("W".unicode_at(0))
	check(m.edit.length() < 40, "the line stops growing: %d chars" % m.edit.length())
	m.edit = "test"
	m.compose(Image.create(320, 200, false, Image.FORMAT_RGBA8), ui)
	m.press(m.elements()[0]["rect"].get_center())
	check(not m.is_open() and m.take_action() == "save", "tick saves and closes the menu")
	var id := m.action_id
	check(id == "save_001" and m.action_desc == "test", "new save gets the first free id: %s / %s" % [id, m.action_desc])
	var msg := TinselQuickSave.save(s, id, m.action_desc)
	check(msg.begins_with("saved"), msg)

	# second save, from a different state
	h.globals[300] = 5
	TinselQuickSave.save(s, TinselQuickSave.new_id(), "ACT3")
	var l := TinselQuickSave.list()
	check(l.size() == 2 and l[0]["desc"] == "ACT3" and l[1]["desc"] == "test", "list is newest first: %s" % [l.map(func(e): return e["desc"])])
	# Save dialog with entries: line 0 new, then the saves; clicking one copies its name
	m.open(h)
	m._go(TinselPauseMenu.Page.SAVE, 0)
	check(m._rows() == ["", "ACT3", "test"], "save rows %s" % [m._rows()])
	m.press(m.row_rect(2).get_center())
	check(m.sel == 2 and m.edit == "test", "clicking a save selects it and takes its name")
	m.key(KEY_UP)
	check(m.sel == 1 and m.edit == "ACT3", "arrow keys move the selection")
	m.key(KEY_UP)
	check(m.sel == 0 and m.edit == "", "back on the new line")
	m.sel = 2
	m.edit = "renamed"
	m.key(KEY_ENTER)
	check(m.take_action() == "save" and m.action_id == l[1]["id"] and m.action_desc == "renamed", "overwrites the chosen save (same file)")

	# Load dialog
	m.open(h)
	m._go(TinselPauseMenu.Page.LOAD, 0)
	check(m._rows() == ["ACT3", "test"] and m.sel == 0, "load rows: newest selected")
	m.press(m.row_rect(1).get_center())
	check(m.sel == 1, "click selects")
	m.press(m.row_rect(5).get_center())
	check(m.sel == 1, "an empty row selects nothing")
	m.press(m.elements()[0]["rect"].get_center())
	check(m.take_action() == "load" and m.action_id == l[1]["id"], "tick loads the selected save")
	# cross goes back
	m.open(h)
	m._go(TinselPauseMenu.Page.LOAD, 0)
	m.press(m.elements()[1]["rect"].get_center())
	check(m.page == TinselPauseMenu.Page.MAIN and m.selected == 0, "cross returns to the main menu on Load")

	# long list scrolls
	for i in 12:
		TinselQuickSave.save(s, TinselQuickSave.new_id(), "s%d" % i)
	m.open(h)
	m._go(TinselPauseMenu.Page.LOAD, 0)
	check(m._rows().size() == 14 and m._max_first() == 5, "14 saves, five off screen")
	m.key(KEY_END)
	check(m.sel == 13 and m.first == 5, "End shows the last row")
	m.wheel(-1)
	check(m.first == 2, "wheel scrolls 3 rows")
	m.press(m.arrow_rect(false).get_center())
	check(m.first == 3, "down arrow scrolls one row")
	m.press(Vector2i(m.ball_pos().x + 3, m.ball_track().y + 4))
	check(m.is_dragging() and m.first == 5, "pressing the groove low pulls the ball down: %d" % m.first)
	m.point(Vector2i(m.ball_pos().x + 3, m.ball_track().x - 30))
	check(m.first == 0, "dragging up to the top: %d" % m.first)
	m.release()
	check(not m.is_dragging(), "release ends the drag")

	# greyed Save explains itself
	var m2 := TinselPauseMenu.new(TinselAudioSettings.new())
	m2.save_reason = "no control (a cutscene is running)"
	m2.open(h)
	check(not m2.elements()[1]["enabled"], "Save greyed while refused")
	m2.press(m2.elements()[1]["rect"].get_center())
	check(m2.note.begins_with("Can't save now") and m2.page == TinselPauseMenu.Page.MAIN, "pressing it shows why")

	# drawing
	for pg in [TinselPauseMenu.Page.SAVE, TinselPauseMenu.Page.LOAD]:
		m.open(h)
		m._go(pg, 0)
		m.entries = m.entries.slice(0, 3)
		m.edit = "tes"
		var img := Image.create(320, 200, false, Image.FORMAT_RGBA8)
		img.fill(Color8(10, 20, 30))
		var before := img.get_data().duplicate()
		m.compose(img, ui)
		check(img.get_data() != before and Rect2i(0, 0, 320, 200).encloses(m.window_rect()), "page %d draws inside the screen" % pg)
		img.save_png("/tmp/claude-0/savemenu_%d.png" % pg)
	_wipe()
	print("step31: ", checks, " checks, ", fails, " failed")
	quit(1 if fails > 0 else 0)
