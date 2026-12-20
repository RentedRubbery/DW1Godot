extends SceneTree
## Step 13: inventory windows, held item, tagged actors. Needs --data=<folder>.
var fails := 0
var checks := 0
func check(c: bool, msg: String) -> void:
	checks += 1
	if not c:
		fails += 1
		print("FAIL: ", msg)

var rm: TinselResourceManager

func ticks(s: TinselSession, n: int) -> void:
	for i in n:
		s.tick()

func citygate() -> TinselSession:
	var s := TinselSession.new()
	var ok := s.start(rm, rm.handles.find_by_name("CITYGATE.SCN"), 1)
	if not ok:
		print("start failed ", s.errors)
	var h := s.runtime.host
	h.inventory[1] = [195, 305, 254, 293]
	h.inventory[2] = [284, 274, 208]
	ticks(s, 120)
	return s

func wait_control(s: TinselSession) -> void:
	var n := 0
	while not s.runtime.host.control_on and n < 1500:
		s.tick()
		n += 1

func lead_point(s: TinselSession) -> Vector2i:
	var h := s.runtime.host
	var mt: Vector2i = h._actor_mid_top(h.movers.lead_id)
	return Vector2i(mt.x, mt.y + 45)

func click_at(s: TinselSession, p: Vector2i, kind: int) -> String:
	var rt := s.runtime
	rt.pointer_move(p.x - rt.host.scroll.x, p.y - rt.host.scroll.y)
	return rt.pointer_click(kind)

func _initialize() -> void:
	TinselFixes.off["click_delay"] = true # these tests check the immediate click paths; test_step23 covers the delay
	TinselFixes.off["inv_place"] = true
	TinselFixes.off["waitkey_no_move"] = true
	TinselFixes.off["button_pressed"] = true
	var data := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--data="): data = a.substr(7)
	rm = TinselResourceManager.new()
	if not rm.initialize(data):
		print("no data"); quit(2); return

	# ---- object table
	var t := TinselObjectTable.load_table(rm)
	check(t.entries.size() == 151, "151 objects, got %d" % t.entries.size())
	check(t.entries[327].icon_film == 0x80C61C, "object 327 icon handle matches the workbook")
	check(t.attr(284) == 4 and t.attr(274) == 4 and t.attr(195) == 0, "pouch and Pickpocket have drop code, bloomers do not")
	for id in [284, 274, 208, 195, 305, 254, 293, 205]:
		var ic := t.icon(id)
		check(ic != null and ic.get_width() > 5 and ic.get_width() <= 40, "icon for %d decodes (%s)" % [id, ic.get_size() if ic != null else "null"])

	var s := citygate()
	var rt := s.runtime
	var h := rt.host
	print("INFO tags: ", h.actor_tags, " lead id ", h.movers.lead_id, " config ", h.inv_config.keys(), " win film 0x%X" % h.inv_window_film)
	check(h.inv_config.size() == 3 and h.inv_window_film != 0 and h.cursor_film != 0, "DECINV1/2/CONVW/INVW/CURSOR recorded")
	# the pockets become 2x2 when the scripts call SETINVSIZE(2, 2,2, 2,2, 2,2) (SQUARE etc.); DECINV2 itself says 2x1
	check(h.inv_config[2]["start"] == Vector2i(2, 1) and h.inv_config[1]["start"] == Vector2i(3, 2) and h.inv_config[3]["start"] == Vector2i(10, 1), "DECINV start sizes: %s %s %s" % [h.inv_config[1]["start"], h.inv_config[2]["start"], h.inv_config[3]["start"]])
	for k in ["min", "start", "max"]:
		h.inv_config[2][k] = Vector2i(2, 2)
	var lp := lead_point(s)
	var act := h.actor_at(lp.x, lp.y)
	print("INFO actor_at lead point ", lp, " -> ", act)
	check(act == h.movers.lead_id, "clicking Rincewind's sprite finds the lead actor")
	var res := click_at(s, lp, TinselInteraction.Click.LEFT)
	check(res == "event", "click on the lead runs his script (%s)" % res)
	ticks(s, 3)
	check(h.inventory_open == 2, "his WALKTO script calls INVENTORY(2): open = %d" % h.inventory_open)
	var ui := rt.inventory_ui
	check(ui.is_open() and ui.items() == [284, 274, 208], "window 2 shows Rincewind's three items")
	check(ui.grid() == Vector2i(2, 2), "2x2 grid, got %s" % ui.grid())
	var wr := ui.window_rect()
	check(wr.size == Vector2i(69, 73), "window rect for 2 cols x 2 rows is 69x73, got %s" % wr.size)
	check(TinselInventoryUI.new(rt).grid() == Vector2i(2, 2), "grid helper")
	# screen image draws without errors and puts pixels inside the window
	var img := Image.create(320, 200, false, Image.FORMAT_RGBA8)
	ui.compose(img, Vector2i(160, 100))
	check(img.get_pixel(wr.position.x + 10, wr.position.y + 30).a > 0.5, "window background drawn")
	check(img.save_png("/tmp/claude-0/inv_window.png") == OK, "window rendered to PNG")

	# point at slot 0: the pouch's POINTED script prints its name as a tag
	var sc := h.scroll
	var s0 := ui.slot_rect(0).get_center()
	rt.pointer_move(s0.x, s0.y)
	ticks(s, 2)
	check(h.printed_tag.has("object") and h.printed_tag["object"] == 284, "pointing at the pouch prints its tag: %s" % [h.printed_tag])
	check(h.text_items.size() >= 1, "tag text is on screen")

	# pick up the Pickpocket (slot 1): WALKTO -> OBJECTHELD(274), window closes
	var s1 := ui.slot_rect(1).get_center()
	rt.pointer_move(s1.x, s1.y)
	var r2 := rt.pointer_click(TinselInteraction.Click.LEFT)
	ticks(s, 3)
	check(r2 == "inventory", "click in window handled by inventory (%s)" % r2)
	check(h.held_object == 274, "Pickpocket is in hand: %d" % h.held_object)
	check(not h.inventory[2].has(274) and h.inventory[2] == [284, 208], "it left the box: %s" % [h.inventory[2]])
	check(h.inventory_open == 0, "picking up closes the window")
	check(h.call_library_name_value("INWHICHINV", [274]) == 0, "INWHICHINV says 0 while held")
	# the tail of a double click right after picking up must not fire in the world
	TinselFixes.off["inv_double_use"] = true # (with the R56 fix on, this second click means "use it": see test_step20)
	var rd := rt.pointer_click(TinselInteraction.Click.DOUBLE)
	TinselFixes.off.erase("inv_double_use")
	check(rd == "ignored", "second click of a double click is swallowed (%s)" % rd)
	img.fill(Color.BLACK)
	ui.compose(img, Vector2i(100, 100))
	var held_icon := h.obj_table.icon(274)
	check(img.get_pixel(100, 100).a > 0.5 and held_icon != null, "held item drawn at the cursor")

	# reopen via Rincewind and drop the held Pickpocket (has drop code): PUTDOWN -> script ADDOPENINV + OBJECTHELD(-1)
	ticks(s, 12)
	click_at(s, lead_point(s), TinselInteraction.Click.LEFT) # with something in hand a plain click is ACTION, not WALKTO
	ticks(s, 3)
	print("INFO after held click on Rincewind: open=", h.inventory_open, " held=", h.held_object)
	wait_control(s)
	check(h.control_on, "control returns after Rincewind's line")
	h.inventory_open = 2
	var blank := Vector2i(ui.window_rect().end.x - 6, ui.window_rect().position.y + 30) # the scroll column: free space
	rt.pointer_move(blank.x, blank.y)
	check(ui.object_at(blank) == -1 and ui.contains(blank), "free spot inside the window")
	var r3 := rt.pointer_click(TinselInteraction.Click.LEFT)
	ticks(s, 4)
	check(r3 == "inventory", "drop click handled")
	check(h.held_object == -1 and h.inventory[2].has(274), "Pickpocket dropped back into window 2: held=%d box=%s" % [h.held_object, h.inventory[2]])
	check(ui.events_sent.any(func(e): return e["event"] == 9 and e["object"] == 274), "its script got PUTDOWN (event 9)")

	# an object without drop code is dropped by the engine; ONLY_INV rules are respected
	h.inventory_open = 1
	h.hold_object(195)
	h.inventory_open = 1
	check(h.inventory[1] == [305, 254, 293], "bloomers left luggage")
	var blank1 := Vector2i(ui.window_rect().end.x - 6, ui.window_rect().position.y + 30)
	rt.pointer_move(blank1.x, blank1.y)
	rt.pointer_click(TinselInteraction.Click.LEFT)
	ticks(s, 2)
	check(h.held_object == -1 and h.inventory[1].has(195), "bloomers (no drop code) dropped by the engine into luggage")

	wait_control(s)
	# the pouch refuses to go into luggage (window 1): its own script says so
	h.inventory_open = 0
	h.hold_object(284)
	h.inventory_open = 1
	rt.pointer_move(ui.window_rect().end.x - 6, ui.window_rect().position.y + 30)
	rt.pointer_click(TinselInteraction.Click.LEFT)
	ticks(s, 3)
	wait_control(s)
	check(h.held_object == 284 and not h.inventory[1].has(284), "pouch is not accepted by luggage: held=%d" % h.held_object)

	# clicking outside a window closes it without side effects
	rt.pointer_move(5, 5)
	var r4 := rt.pointer_click(TinselInteraction.Click.LEFT)
	check(h.inventory_open == 0 and r4 == "inventory", "click outside closes the window")

	# using the held item on a world tag sends ACTION
	var before := rt.interaction.events_sent.size()
	h.hold_object(205)
	var poly_hit := -1
	for p in rt.info.polygons:
		if p.type == TinselSceneTables.TYPE_TAG and p.script_handle != 0 and h.is_tag_enabled(p):
			var cx := int((p.cx[0] + p.cx[2]) / 2)
			var cy := int((p.cy[0] + p.cy[2]) / 2)
			if rt.interaction.hit_test(cx, cy) == p.index:
				poly_hit = p.index
				rt.pointer_move(cx - h.scroll.x, cy - h.scroll.y)
				break
	if poly_hit >= 0:
		ticks(s, 12)
		rt.pointer_click(TinselInteraction.Click.DOUBLE)
		var evs := rt.interaction.events_sent.slice(before)
		check(evs.size() > 0 and evs[evs.size() - 1]["event"] == TinselInteraction.EV_ACTION, "held item + double click on a tag = ACTION")
	else:
		print("INFO no testable tag polygon found")
	# ---- scrolling, dragging, debug give-all, persistent Luggage tag
	h.inventory_open = 2
	h.debug_give_all(2)
	check(h.inventory[2].size() >= 120, "debug give-all fills window 2 (%d items)" % h.inventory[2].size())
	var ui_left := 0
	for id in TinselSceneHost.UI_OBJECT_IDS:
		if h.inventory[2].has(id): ui_left += 1
	check(ui_left == 0, "debug give-all leaves the conversation topics (UI objects) out (R59): %d given" % ui_left)
	check(ui.grid() == Vector2i(2, 2), "window stays 2x2 and scrolls: %s" % ui.grid())
	var first_visible := ui.object_at(ui.slot_rect(0).get_center())
	ui.scroll_by(3)
	check(ui.scroll_row() == 3 and ui.object_at(ui.slot_rect(0).get_center()) == h.inventory[2][6], "scrolled 3 rows: first visible is item index 6")
	ui.scroll_by(-10)
	check(ui.scroll_row() == 0, "scroll clamps at the top")
	ui.scroll_by(10000)
	check(ui.scroll_row() == ui.total_rows() - 2, "scroll clamps at the bottom")
	ui.scroll_by(-10000)
	var down := ui.arrow_rect(false).get_center()
	rt.pointer_move(down.x, down.y)
	rt.pointer_click(TinselInteraction.Click.LEFT)
	check(ui.scroll_row() == 1, "clicking the down arrow scrolls one row")
	var tr := ui.title_rect()
	var before_pos := ui.window_rect().position
	check(ui.begin_drag(tr.get_center()), "label can be grabbed")
	ui.drag_to(tr.get_center() + Vector2i(20, -5))
	ui.end_drag()
	var after_pos := ui.window_rect().position
	check(after_pos == before_pos + Vector2i(20, -5) and not ui.is_dragging(), "dragged window moved by (20, -5): %s -> %s" % [before_pos, after_pos])
	check(h.held_object == -1 and not ui.begin_drag(Vector2i(0, 0)), "clicking outside the label does not grab")
	# actor tags and window positions survive a scene change
	h.actor_tags[8] = {"text": 5883, "where": 1}
	var h2 := TinselSceneHost.new()
	h2.setup(rm, rt.info)
	h2.carry_from(h)
	check(h2.actor_tags.has(8) and h2.inv_window_pos.has(2), "tags and dragged positions carry to the next scene")
	print("checks %d, failures %d" % [checks, fails])
	quit(1 if fails > 0 else 0)
