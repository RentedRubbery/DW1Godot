extends SceneTree
## Step 14: conversation window (topic icons, CONVERSE events). Needs --data=<folder>.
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
	var s := TinselSession.new()
	check(s.start(rm, rm.handles.find_by_name("UNIGARD.SCN"), 1), "UNIGARD starts: %s" % [s.errors])
	var rt := s.runtime
	var h := rt.host
	for i in 60:
		s.tick()
	var sorted3: Array = h.inventory[3].duplicate()
	sorted3.sort()
	check(sorted3 == [327, 328, 329, 330, 331], "CONVTOPIC filled the conversation box: %s" % [h.inventory[3]])
	var poly := -1
	for p in rt.info.polygons:
		if p.type == TinselSceneTables.TYPE_TAG and p.id == 407:
			poly = p.index
	check(poly >= 0, "found the gate keeper's tag (407)")
	h.globals[370] = 1 # skip the one-off intro so ACTION starts a conversation
	var ctx := rt.interaction.run_poly(poly, TinselInteraction.EV_ACTION)
	check(wait_until(s, func(): return h.conv_active or ctx.is_finished(), 600), "CONVERSATION(0) reached")
	check(h.conv_active and h.conv_icon == -2, "conversation active, nothing chosen yet (icon %d)" % h.conv_icon)
	# the opening CONVERSE run (icon -2) plays, then the window appears
	check(wait_until(s, func(): return h.inventory_open == 3), "window opens after the opening line (control %s)" % h.control_on)
	var ui := rt.inventory_ui
	check(ui.is_open() and ui.items().size() >= 4, "window shows the topic icons: %s" % [ui.items()])
	var wr := ui.window_rect()
	check(wr.position.y + wr.size.y <= 198 and wr.position.x >= 2, "window on screen %s" % wr)
	var img := Image.create(320, 200, false, Image.FORMAT_RGBA8)
	ui.compose(img, Vector2i(160, 100))
	img.save_png("/tmp/claude-0/conv_window.png")
	# pointing swaps the icon picture (POINTED -> INVDEPICT), leaving restores it (UNPOINTED)
	var first: int = ui.items()[0]
	var film0: int = h.obj_table.entries[first].icon_film
	var c0 := ui.slot_rect(0).get_center()
	rt.pointer_move(c0.x, c0.y)
	s.tick(); s.tick()
	check(h.obj_table.entries[first].icon_film != film0, "pointing at icon %d highlights it" % first)
	var hi_film: int = h.obj_table.entries[first].icon_film
	rt.pointer_move(1, 1)
	s.tick(); s.tick()
	check(h.obj_table.entries[first].icon_film != hi_film, "leaving the icon swaps the highlight back off")
	print("INFO open=", h.inventory_open, " conv_active=", h.conv_active, " control=", h.control_on, " items=", ui.items())
	# choose the Question icon (328): script runs with CONVERSE and SCANICON = 328
	var before_items: Array = ui.items().duplicate()
	rt.pointer_move(ui.slot_rect(1).get_center().x, ui.slot_rect(1).get_center().y)
	var r := rt.pointer_click(TinselInteraction.Click.LEFT)
	check(r == "inventory" and h.conv_icon == before_items[1] and h.inventory_open == 0, "clicking an icon selects it and hides the window")
	var chosen := h.conv_icon
	s.tick()
	check(rt.interaction.events_sent.back()["event"] == 7, "the keeper's script got CONVERSE (7)")
	check(wait_until(s, func(): return h.inventory_open == 3 or not h.conv_active, 4000), "window returns after the answer")
	print("INFO chosen icon ", chosen, " g373=", h.globals[373], " icons now ", h.inventory[3], " conv_active ", h.conv_active)
	# the story beat: ask the keeper the Question topic (328) and see the script progress (globals 370-373)
	if h.conv_active and not ui.is_open():
		wait_until(s, func(): return ui.is_open() or not h.conv_active, 4000)
	if h.conv_active and ui.is_open() and ui.items().has(328):
		var idx: int = ui.items().find(328)
		var g_before := [h.globals[370], h.globals[371], h.globals[372], h.globals[373]]
		rt.pointer_move(ui.slot_rect(idx).get_center().x, ui.slot_rect(idx).get_center().y)
		rt.pointer_click(TinselInteraction.Click.LEFT)
		wait_until(s, func(): return ui.is_open() or not h.conv_active, 6000)
		print("INFO after Question: globals 370-373 ", g_before, " -> ", [h.globals[370], h.globals[371], h.globals[372], h.globals[373]], " icons ", h.inventory[3], " active ", h.conv_active, " errors ", rt.faults())
	# leave: click outside -> -1 -> goodbye + CONVERSATION(2)
	if h.conv_active and ui.is_open():
		rt.pointer_move(2, 2)
		rt.pointer_click(TinselInteraction.Click.LEFT)
		check(h.conv_icon == -1, "click outside sends -1")
		check(wait_until(s, func(): return not h.conv_active, 3000), "the script ends the conversation (CONVERSATION(2))")
		check(h.inventory_open == 0, "window closed")
	print("checks %d, failures %d" % [checks, fails])
	quit(1 if fails > 0 else 0)
