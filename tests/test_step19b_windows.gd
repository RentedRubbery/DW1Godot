extends SceneTree
## Step 19b: the inventory/conversation windows against a recording of the original (resizable Luggage, fixed conversation
## strip along the top, animated icons, the exit hand glyph). Needs --data=<folder>.
var fails := 0
var checks := 0
func check(c: bool, msg: String) -> void:
	checks += 1
	if not c:
		fails += 1
		print("FAIL: ", msg)

func _initialize() -> void:
	var data := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--data="): data = a.substr(7)
	var rm := TinselResourceManager.new()
	if not rm.initialize(data):
		print("no data folder"); quit(2); return
	var rt := TinselSceneRuntime.new()
	rt.start(rm, rm.handles.find_by_name("RINCEROO.SCN"), 1)
	for i in 100: rt.tick()
	var h := rt.host
	var ui := rt.inventory_ui
	h.control_on = true
	h.add_to_inventory(1, 327)
	h.add_to_inventory(1, 328)
	h.inventory_open = 1
	check(ui.grid() == Vector2i(3, 2), "Luggage opens 3x2 (DECINV1 start): %s" % ui.grid())
	check(ui.min_size() == Vector2i(2, 1) and ui.max_size() == Vector2i(10, 6), "Luggage limits 2x1..10x6: %s %s" % [ui.min_size(), ui.max_size()])
	var wr := ui.window_rect()
	var corner := wr.end - Vector2i(1, 1)
	check(ui.resize_handle_at(corner) == Vector2i(1, 1) and ui.cursor_reel(corner) == 27, "bottom-right corner is a resize handle (reel 27)")
	check(ui.resize_handle_at(Vector2i(wr.end.x - 1, wr.position.y + 40)) == Vector2i(1, 0) and ui.cursor_reel(Vector2i(wr.end.x - 1, wr.position.y + 40)) == 24, "right edge: <-> (reel 24)")
	check(ui.resize_handle_at(Vector2i(wr.position.x + 30, wr.end.y - 1)) == Vector2i(0, 1), "bottom edge")
	check(ui.begin_drag(corner), "corner grabbed")
	ui.drag_to(corner + Vector2i(2 * 26, 26))
	ui.end_drag()
	check(ui.grid() == Vector2i(5, 3), "dragged one row and two columns bigger: %s" % ui.grid())
	check(ui.window_rect().position == wr.position, "growing from the bottom-right keeps the corner")
	var wr2 := ui.window_rect()
	check(ui.begin_drag(Vector2i(wr2.position.x + 1, wr2.position.y + 40)), "left edge grabbed")
	ui.drag_to(Vector2i(wr2.position.x + 1 + 26, wr2.position.y + 40))
	ui.end_drag()
	check(ui.grid().x == 4 and ui.window_rect().end.x == wr2.end.x, "shrinking from the left keeps the right edge: %s" % ui.grid())
	var wr3 := ui.window_rect()
	ui.begin_drag(wr3.end - Vector2i(1, 1))
	ui.drag_to(wr3.end + Vector2i(900, 900))
	ui.end_drag()
	check(ui.grid() == Vector2i(10, 6), "clamped to the maximum: %s" % ui.grid())
	ui.begin_drag(ui.window_rect().end - Vector2i(1, 1))
	ui.drag_to(Vector2i(0, 0))
	ui.end_drag()
	check(ui.grid() == Vector2i(2, 1), "clamped to the minimum: %s" % ui.grid())
	# the conversation strip
	h.inventory_open = 3
	h.add_to_inventory(3, 327)
	check(ui.grid() == Vector2i(10, 1), "conversation strip is 10x1 whatever it holds: %s" % ui.grid())
	check(ui.window_rect().position == Vector2i(21, 10) and ui.window_rect().size.x == 277, "centred along the top: %s" % ui.window_rect())
	check(not ui.begin_drag(ui.title_rect().get_center()) and not ui.has_scroll_column(), "strip can neither be moved nor scrolled")
	# animated icons
	var ot := h.obj_table
	var seen := {}
	for t in 120:
		var f := ot.icon_frame(340, t)
		if not f.is_empty():
			seen[hash(f["image"].get_data())] = true
	check(seen.size() > 1, "object 340's icon animates (%d distinct frames)" % seen.size())
	# the exit hand is one glyph of the tag font; it must not be clipped to the 1-char advance
	var f := h.font_for(h.tag_font_handle)
	var t := h._make_text(PackedByteArray([2]), f, TinselSceneHost.TAG_COLOUR, 0, 0, "tag")
	check(t != null and t.image.get_width() >= 25 and t.image.get_height() >= 11, "exit hand glyph keeps its full 25x11 size: %s" % (t.image.get_size() if t != null else null))
	print("test_step19b_windows: checks ", checks, ", failures ", fails)
	quit(1 if fails > 0 else 0)
