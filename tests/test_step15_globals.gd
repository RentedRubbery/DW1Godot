extends SceneTree
## Step 15: global write log, notes and the globals panel logic. Needs --data=<folder>.
var fails := 0
var checks := 0
func check(c: bool, msg: String) -> void:
	checks += 1
	if not c:
		fails += 1
		print("FAIL: ", msg)

var rm: TinselResourceManager

func wait_until(s: TinselSession, cond: Callable, max_ticks: int = 3000) -> bool:
	var n := 0
	while not cond.call() and n < max_ticks:
		s.tick()
		n += 1
	return cond.call()

func entries_for(h: TinselSceneHost, n: int) -> Array:
	return h.global_log.filter(func(e): return e["n"] == n)

func _initialize() -> void:
	TinselFixes.off["click_delay"] = true # these tests check the immediate click paths; test_step23 covers the delay
	TinselFixes.off["waitkey_no_move"] = true
	TinselFixes.off["button_pressed"] = true
	var data := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--data="): data = a.substr(7)
	rm = TinselResourceManager.new()
	if not rm.initialize(data):
		print("no data"); quit(2); return

	# ---- new game: the start script's writes are logged and match the workbook's "ON ACT I START" capture
	var s0 := TinselSession.new()
	s0.start_game(rm)
	var h0 := s0.runtime.host
	var changes := h0.global_log.filter(func(e): return e["old"] != e["new"])
	check(changes.size() == 53, "53 start-up writes change a value (workbook: 53), got %d" % changes.size())
	var e283 := entries_for(h0, 283)
	check(e283.size() >= 1 and e283[0]["old"] == 0 and e283[0]["new"] == 101, "g283 0 -> 101 logged")
	check(entries_for(h0, 281)[0]["new"] == 1 and entries_for(h0, 325)[0]["new"] == 135, "g281 -> 1 and g325 -> 135 logged")
	var line := TinselVmHost.format_global_entry(e283[0])
	check(line.contains("GSTORE global[283] 0 -> 101") and line.contains("scene="), "entry formats like the workbook: %s" % line)

	# ---- UNIGARD conversation: the hand-wriggles flag (g373 0 -> 1) shows up in the log with its scene and script
	var s := TinselSession.new()
	s.start(rm, rm.handles.find_by_name("UNIGARD.SCN"), 1)
	var rt := s.runtime
	var h := rt.host
	for i in 60:
		s.tick()
	var pn := TinselGlobalsPanel.new(h, TinselGlobalNotes.new())
	pn.set_value(370, 1) # the panel's edit path
	check(h.globals[370] == 1 and h.global_log.back()["script"] == "debug", "panel edit stores the value and logs it as 'debug'")
	var poly := -1
	for p in rt.info.polygons:
		if p.type == TinselSceneTables.TYPE_TAG and p.id == 407:
			poly = p.index
	var ctx := rt.interaction.run_poly(poly, TinselInteraction.EV_ACTION)
	wait_until(s, func(): return h.inventory_open == 3, 3000)
	var ui := rt.inventory_ui
	var idx: int = ui.items().find(328)
	rt.pointer_move(ui.slot_rect(idx).get_center().x, ui.slot_rect(idx).get_center().y)
	rt.pointer_click(TinselInteraction.Click.LEFT)
	wait_until(s, func(): return ui.is_open() or not h.conv_active, 6000)
	var e373 := entries_for(h, 373)
	check(e373.size() >= 1 and e373[0]["old"] == 0 and e373[0]["new"] == 1, "g373 0 -> 1 when the hand wriggles are learned (workbook note)")
	check(e373.size() >= 1 and str(e373[0]["scene"]).to_lower().begins_with("unigard"), "...logged in scene UNIGARD: %s" % [e373[0]["scene"] if e373.size() > 0 else "-"])
	check(entries_for(h, 372).any(func(e): return e["new"] == 1), "g372 set too")

	# ---- the log is one continuous record across scenes
	var h2 := TinselSceneHost.new()
	h2.setup(rm, rt.info)
	h2.carry_from(h)
	check(h2.global_log == h.global_log and h2.log_tick_offset >= h.tick_now, "log and clock carry to the next scene")

	# ---- notes file
	var csv_path := "/tmp/claude-0/globals_notes_test.csv"
	var f := FileAccess.open(csv_path, FileAccess.WRITE)
	f.store_line("global,description,notes")
	f.store_line("373,0 -> 1 when hand wriggles learned,\"Used in 1 room(s), UNIGARD\"")
	f.store_line("383,133 -> 0 when Luggage is woken up,")
	f.close()
	var notes := TinselGlobalNotes.load_csv(csv_path)
	check(notes.description.size() == 2 and notes.text_of(373).begins_with("0 -> 1"), "notes CSV loads (commas inside quotes ok)")
	var found := TinselGlobalNotes.find(["/nonexistent", "/tmp/claude-0"])
	check(found.source_path == "" or found.source_path.ends_with("globals_notes.csv"), "find() tolerates missing folders")

	# ---- panel logic
	var p2 := TinselGlobalsPanel.new(h, notes)
	check(p2.rows().size() == h.globals.size(), "all globals listed")
	p2.filter = "37"
	check(p2.rows().all(func(r): return str(r["n"]).begins_with("37")), "numeric filter is a prefix match")
	p2.filter = "luggage"
	var r2 := p2.rows()
	check(r2.size() == 1 and r2[0]["n"] == 383, "word filter searches the notes")
	p2.filter = ""
	p2.only_nonzero = true
	check(p2.rows().all(func(r): return r["value"] != 0) and p2.rows().size() > 0, "non-zero filter")
	p2.only_nonzero = false
	p2.filter = "383"
	var before: int = h.globals[383]
	p2.key(KEY_RIGHT, 0, false)
	check(h.globals[383] == before + 1, "Right adds 1")
	p2.key(KEY_LEFT, 0, true)
	check(h.globals[383] == before - 9, "Shift+Left subtracts 10")
	p2.key(KEY_ENTER, 0, false)
	check(p2.editing, "Enter starts editing")
	for ch in "256":
		p2.key(KEY_NONE, ch.unicode_at(0), false)
	p2.key(KEY_ENTER, 0, false)
	check(h.globals[383] == 256 and not p2.editing, "typed value stored (256, as when the leash goes on)")
	p2.key(KEY_TAB, 0, false)
	var lr := p2.rows()
	check(p2.view == TinselGlobalsPanel.View.LOG and lr.size() > 0 and lr[0]["entry"]["new"] == 256 and lr[0]["entry"]["script"] == "debug", "log view lists the newest write first")
	check(h.global_log_text(true).contains("global[383]"), "log text export")
	p2.filter = "abc"
	var first_esc := p2.key(KEY_ESCAPE, 0, false)
	var second_esc := p2.key(KEY_ESCAPE, 0, false)
	check(first_esc and p2.filter == "" and not second_esc, "first Esc clears the filter, second asks to close")
	print("checks %d, failures %d" % [checks, fails])
	quit(1 if fails > 0 else 0)
