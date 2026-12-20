extends SceneTree
## Step 20: Death's block capitals (R29), per-speaker subtitle colours (R26), scenes start with control off (R10 etc.),
## subtitles clamped on screen (R17). Needs --data=<folder>.
var fails := 0
var checks := 0
func check(c: bool, msg: String) -> void:
	checks += 1
	if not c:
		fails += 1
		print("FAIL: ", msg)

func _text_colours(t) -> Dictionary:
	var img: Image = t.image
	var cols := {}
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			if c.a > 0 and c != Color.BLACK:
				cols[c.to_html(false)] = true
	return cols

func _initialize() -> void:
	TinselFixes.off["click_delay"] = true # these tests check the immediate click paths; test_step23 covers the delay
	TinselFixes.off["inv_place"] = true
	TinselFixes.off["waitkey_no_move"] = true
	TinselFixes.off["button_pressed"] = true
	var data := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--data="): data = a.substr(7)
	var rm := TinselResourceManager.new()
	if not rm.initialize(data):
		print("no data folder"); quit(2); return
	var rt := TinselSceneRuntime.new()
	rt.start(rm, rm.handles.find_by_name("RINCEROO.SCN"), 1)
	rt.tick()
	var h := rt.host
	# R29
	check(h.strings.get_text(5753) == "SEE YOU SOON.", "5753 in capitals: %s" % h.strings.get_text(5753))
	check(h.strings.get_text(5759).begins_with("IT'S ON NIGHTS") and h.strings.get_text(5759).ends_with("GOOD CURRY."), "5759 in capitals")
	check(h.strings.get_text(5752) != h.strings.get_text(5752).to_upper(), "5752 (outside the range) untouched")
	check(h.strings.get_text(5760) == "Aaahhhhh.", "5760 untouched")
	TinselFixes.off["death_caps"] = true
	check(h.strings.get_text(5753) == "See you soon.", "death_caps can be switched off")
	TinselFixes.off.erase("death_caps")
	# R10 etc.: control off until the entrance script says CONTROL(1)
	check(not h.control_on, "RINCEROO entrance 1 starts with control off")
	var seen_apprentice := false
	for i in 1500:
		rt.tick()
		for t in h.text_items:
			var cols := _text_colours(t)
			if not seen_apprentice and cols.has("0040ff"):
				seen_apprentice = true
	check(seen_apprentice, "the apprentice's line is in his own colour (0,64,255)")
	check(h.control_on, "RINCEROO entrance 1 gives control back at its end")
	var rt2 := TinselSceneRuntime.new()
	rt2.start(rm, rm.handles.find_by_name("STREET.SCN"), 1)
	for i in 200: rt2.tick()
	check(rt2.host.control_on, "STREET entrance 1 (calls CONTROL(1)) has control")
	var rt3 := TinselSceneRuntime.new()
	rt3.start(rm, rm.handles.find_by_name("LSPACE.SCN"), 1)
	for i in 400: rt3.tick()
	check(not rt3.host.control_on, "LSPACE never gives control during its walk-through")
	# switch off
	TinselFixes.off["start_off"] = true
	var rt4 := TinselSceneRuntime.new()
	rt4.start(rm, rm.handles.find_by_name("LSPACE.SCN"), 1)
	rt4.tick()
	check(rt4.host.control_on, "start_off can be switched off")
	TinselFixes.off.erase("start_off")
	# R56: double click on an inventory item = ACTION (use), the first click of the pair has picked it up
	var rt5 := TinselSceneRuntime.new()
	rt5.start(rm, rm.handles.find_by_name("STREET.SCN"), 1)
	for i in 200: rt5.tick()
	var h5 := rt5.host
	h5.control_on = true
	h5.add_to_inventory(2, 274)
	h5.inventory_open = 2
	for i in 12: rt5.tick()
	var s0 := rt5.inventory_ui.slot_rect(0).get_center()
	rt5.pointer_move(s0.x, s0.y)
	for i in 3: rt5.tick()
	var before5 := rt5.inventory_ui.events_sent.size()
	rt5.pointer_click(TinselInteraction.Click.LEFT)
	for i in 2: rt5.tick()
	check(h5.held_object == 274, "first click picks the item up")
	var rd5 := rt5.pointer_click(TinselInteraction.Click.DOUBLE)
	var acted := false
	for e in rt5.inventory_ui.events_sent.slice(before5):
		if e["object"] == 274 and e["event"] == TinselInteraction.EV_ACTION: acted = true
	check(rd5 == "inventory" and acted and h5.held_object == -1 and h5.inventory[2].has(274), "double click uses the item and puts it back (%s, acted %s, held %d)" % [rd5, acted, h5.held_object])
	# --- round 3 (BugsDecomp 06-12) ---
	var rt6 := TinselSceneRuntime.new()
	rt6.start(rm, rm.handles.find_by_name("SPIRE.SCN"), 2)
	for i in 60: rt6.tick()
	var h6 := rt6.host
	h6.control_on = true
	var tf = h6.play_film(0x4604200C, 80, 50, 0, false, true)
	check(tf != null and tf.screen_fixed, "TOPPLAY films are screen-fixed (R53)")
	h6.call_library_name_value("TOPWINDOW", [1])
	check(h6.top_window, "TOPWINDOW(1) opens the narration panel (R60)")
	h6.call_library_name_value("TOPWINDOW", [2])
	check(not h6.top_window, "TOPWINDOW(2) closes it")
	var scr := Image.create(320, 200, false, Image.FORMAT_RGBA8)
	scr.fill(Color8(200, 180, 120))
	rt6.inventory_ui.translucent_panel(scr, Rect2i(10, 10, 40, 40), 5)
	var pc := scr.get_pixel(20, 20)
	check(pc.r8 == 0 and pc.b8 > 40 and pc.b8 < 90 and pc.g8 < 10, "panel is the original's near-black blue (%s)" % pc)
	# R57: hand glyph centred on its tag (no ani_x)
	var f6 = h6.font_for(h6.tag_font_handle)
	var lay := TinselTextLayout.layout(f6, PackedByteArray([6]), Color.WHITE)
	check(lay.image.get_width() == 25, "hand glyph image is its own width, not shifted by ani_x (%d)" % lay.image.get_width())
	# R61: pause menu hover clears
	var pm := TinselPauseMenu.new(TinselAudioSettings.new())
	pm.open(h6)
	var el: Dictionary = pm.elements()[2]
	pm.point(el["rect"].get_center())
	check(pm.selected == 2, "hover selects")
	pm.point(Vector2i(1, 1))
	check(pm.selected == -1, "leaving the box clears the highlight (R61)")
	pm.close() if pm.has_method("close") else null
	# R65/R66/R67 on Rincewind's window
	var rt7 := TinselSceneRuntime.new()
	rt7.start(rm, rm.handles.find_by_name("STREET.SCN"), 1)
	for i in 200: rt7.tick()
	var h7 := rt7.host
	h7.control_on = true
	var n := 0
	for id in h7.obj_table.entries.keys():
		if h7.obj_table.entries[id].icon_film != 0 and n < 14 and not TinselSceneHost.UI_OBJECT_IDS.has(id):
			h7.add_to_inventory(2, id)
			n += 1
	h7.inventory_open = 2
	var ui7 := rt7.inventory_ui
	for i in 5: rt7.tick()
	var img7 := Image.create(320, 200, false, Image.FORMAT_RGBA8)
	ui7.compose(img7, Vector2i(-1000, -1000))
	var wr0 := ui7.window_rect()
	# R65: window does not follow the lead
	var lead := h7.movers.get_mover(TinselMoverSystem.LEAD_ACTOR)
	if lead != null:
		lead.obj_x += 60
		check(ui7.window_rect().position.x == wr0.position.x, "window stays where it opened (R65)")
		lead.obj_x -= 60
	h7.inventory_open = 1
	for id in h7.inventory[2].duplicate():
		h7.inventory[2].erase(id)
		h7.add_to_inventory(1, id)
	for i in 5: rt7.tick()
	var bp0 := ui7.ball_pos()
	ui7.scroll_by(1)
	check(ui7.total_rows() > ui7.grid().y and ui7.ball_pos().y > bp0.y, "scroll ball moves down the groove with the scroll (R66): rows %d grid %s" % [ui7.total_rows(), ui7.grid()])
	ui7.scroll_by(-1)
	# R67: resize outline
	var g0 := ui7.grid()
	var wr1 := ui7.window_rect()
	var edge := Vector2i(wr1.end.x - 1, wr1.end.y - 1)
	if ui7.begin_drag(edge):
		ui7.drag_to(edge + Vector2i(30, 30))
		check(ui7.grid() == g0, "grid unchanged while dragging (outline only)")
		ui7.compose(img7, edge)
		ui7.end_drag()
		check(ui7.grid() != g0, "grid snaps on release: %s -> %s" % [g0, ui7.grid()])
	else:
		check(false, "resize handle at the corner")
	# the original cursor (DECCURSOR): reel 0 cross + 5 round-robin sparkle trails that die when their reel ends
	var cur := TinselCursor.create(rm, h7.cursor_film)
	check(cur != null and cur.trails.size() == 5, "cursor film has a main reel and 5 trail reels")
	var m := Vector2i(50, 100)
	cur.tick(m, true)
	var moved_active := 0
	for i in 6:
		m += Vector2i(4, 0)
		cur.tick(m, true)
	for t in cur.trails:
		if t != null: moved_active += 1
	check(moved_active == 5, "moving spawns trails round-robin (%d active)" % moved_active)
	for i in 40: cur.tick(m, true)
	var left := 0
	for t in cur.trails:
		if t != null: left += 1
	check(left == 0, "still mouse: trails finish and are removed (%d left)" % left)
	var shot := Image.create(320, 200, false, Image.FORMAT_RGBA8)
	cur.compose(shot, Vector2i(100, 100))
	var drawn := 0
	for y in range(90, 112):
		for x in range(90, 112):
			if shot.get_pixel(x, y).a > 0: drawn += 1
	check(drawn > 4, "the shining cross is drawn at the pointer (%d px)" % drawn)
	cur.tick(Vector2i(0, 0), false)
	var gone := 0
	for t in cur.trails:
		if t != null: gone += 1
	check(gone == 0, "hiding the cursor removes its trails")
	print("test_step20_recomp2: checks %d, failures %d" % [checks, fails])
	quit(1 if fails > 0 else 0)
