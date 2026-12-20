extends SceneTree
## Addition 4: the hint sheet (conditions, the button, revealing, persistence). Writes /tmp/claude-0/hints_*.png.
var fails := 0
func ck(c: bool, m: String) -> void:
	if not c:
		fails += 1
		print("FAIL ", m)
func _compose(menu: TinselPauseMenu, rt: TinselSceneRuntime, path: String) -> void:
	var img := Image.create(320, 200, false, Image.FORMAT_RGBA8); img.fill(Color(0.1, 0.1, 0.2))
	for o in rt.host.draw_list():
		for p in o.player.pieces():
			img.blend_rect(p.image, Rect2i(Vector2i.ZERO, p.image.get_size()), p.top_left - rt.host.scroll)
	menu.compose(img, rt.inventory_ui)
	img.resize(960, 600, Image.INTERPOLATE_NEAREST)
	img.save_png(path)
func _initialize() -> void:
	TinselAdditions.off.erase(TinselAdditions.HINT_SHEET) # parked by default; these tests need it on
	DirAccess.remove_absolute(TinselHints.save_path())
	TinselHints.revealed.clear(); TinselHints._loaded = false
	var rm := TinselResourceManager.new(); rm.initialize("data/DISCWLD")
	var menu := TinselPauseMenu.new(TinselAudioSettings.new())
	# the title: no button
	var tr := TinselSceneRuntime.new()
	tr.start(rm, rm.handles.find_by_name("TITLE.SCN"), 1)
	menu.open(tr.host)
	ck(not menu._index_of("hints") > 0 or menu.elements().filter(func(e): return e["id"] == "hints").is_empty(), "no hint button on the title")
	menu.close()
	# LIBRARY, act 3, book available
	var rt := TinselSceneRuntime.new()
	rt.start(rm, rm.handles.find_by_name("LIBRARY.SCN"), -1, PackedInt32Array(), true, null)
	rt.host.globals[281] = 3; rt.host.globals[150] = 0
	menu.open(rt.host)
	var btn := menu.elements().filter(func(e): return e["id"] == "hints")
	ck(btn.size() == 1 and btn[0]["rect"] == Rect2i(0, 0, 23, 19), "the hint button is at the very top-left: %s" % [btn])
	menu.press(Vector2i(5, 5)); menu.release()
	ck(menu.page == TinselPauseMenu.Page.HINTS, "clicking it opens the hints")
	ck(String(menu._hint_meta[0]["id"]) == "magic_book", "magic book listed (and first: it is this room's)")
	ck(menu._hint_meta.filter(func(m): return m["kind"] == "text").is_empty(), "no hint shown before asking")
	menu.key(KEY_ESCAPE); _compose(menu, rt, "/tmp/claude-0/hints_main.png"); menu.press(Vector2i(5, 5)); menu.release()
	_compose(menu, rt, "/tmp/claude-0/hints_0.png")
	menu.key(KEY_ENTER)
	menu.key(KEY_ENTER)
	var texts := menu._hint_meta.filter(func(m): return m["kind"] == "text" and m["id"] == "magic_book")
	ck(not texts.is_empty() and TinselHints.level("magic_book") == 2, "two asked for: level %d" % TinselHints.level("magic_book"))
	_compose(menu, rt, "/tmp/claude-0/hints_2.png")
	# they stay: close and reopen
	menu.key(KEY_ESCAPE)
	ck(menu.page == TinselPauseMenu.Page.MAIN, "Esc goes back to the main page")
	menu.press(Vector2i(5, 5)); menu.release()
	ck(TinselHints.level("magic_book") == 2 and menu._hint_texts.size() > 4, "revealed hints are still there")
	menu.key(KEY_ENTER)
	ck(TinselHints.level("magic_book") == 3 and menu._hint_meta.filter(func(m): return m["kind"] == "more" and m["id"] == "magic_book").is_empty(), "all three, no 'More help' left")
	menu.key(KEY_ENTER)
	ck(TinselHints.level("magic_book") == 3, "no fourth hint")
	_compose(menu, rt, "/tmp/claude-0/hints_3.png")
	# persistence
	TinselHints.revealed.clear(); TinselHints._loaded = false
	ck(TinselHints.level("magic_book") == 3, "remembered on disk")
	# solved: gone
	rt.host.globals[150] = 1
	menu.close(); menu.open(rt.host)
	menu.press(Vector2i(5, 5)); menu.release()
	ck(menu._hint_meta.filter(func(m): return m["id"] == "magic_book").is_empty(), "solved puzzle is gone")
	ck(String(menu._hint_meta[0]["kind"]) == "none", "nothing left to help with")
	# worm in the square, and ordering by room
	rt.host.globals[168] = 115; rt.host.globals[281] = 1; rt.host.globals[348] = 1; rt.host.globals[338] = 2
	var ids: Array = TinselHints.active(rt.host).map(func(e): return e["id"])
	ck(ids.has("detector_parts") and ids.has("worm"), "act 1 puzzles listed: %s" % [ids])
	# a new game forgets
	TinselHints.reset()
	ck(TinselHints.level("worm") == 0 and TinselHints.level("magic_book") == 0, "reset forgets")
	# our own "visited" flags
	TinselHints.reset()
	ck(not TinselHints.has_visited("ALSHOP.SCN"), "not visited after a new game")
	TinselHints.note_scene("alshop.scn")
	ck(TinselHints.has_visited("ALSHOP.SCN") and TinselHints.holds_all(rt.host, [["visited", "ALSHOP.SCN"]]), "visited once noted")
	TinselHints.revealed.clear(); TinselHints.visited.clear(); TinselHints._loaded = false
	ck(TinselHints.has_visited("ALSHOP.SCN"), "visited is remembered on disk")
	TinselHints.reset()
	var vr := TinselSceneRuntime.new(); vr.start(rm, rm.handles.find_by_name("ALSHOP.SCN"), -1, PackedInt32Array(), true, null)
	ck(TinselHints.has_visited("ALSHOP.SCN"), "starting the scene marks it visited")
	TinselHints.reset()
	# staged puzzle: the imp
	rt.host.globals[281] = 1; rt.host.globals[348] = 1; rt.host.globals[3] = 447; rt.host.globals[45] = 0
	var imp: Dictionary = TinselHintsData.ENTRIES.filter(func(e): return e["id"] == "imp")[0]
	var st: Array = TinselHints.stages(rt.host, imp)
	ck(st.size() == 1, "imp: before visiting the alchemist shop only the 'find' stage is listed: %d" % st.size())
	TinselHints.note_scene("ALSHOP.SCN")
	st = TinselHints.stages(rt.host, imp)
	ck(st.size() == 2 and st[0]["more"] and not st[1]["more"], "imp: find and camera are current, only the first offers more: %d" % st.size())
	ck(st[1]["texts"].size() == 3, "'try looking at it' applies while the plunger is unused")
	TinselHints.reveal_next("imp/find", 2); TinselHints.reveal_next("imp/find", 2)
	st = TinselHints.stages(rt.host, imp)
	ck(st[0]["shown"] == 2 and not st[0]["more"] and st[1]["more"], "after two, the camera stage opens")
	rt.host.globals[45] = 1
	st = TinselHints.stages(rt.host, imp)
	ck(st[1]["texts"].size() == 2, "hint skipped once the cable release was used")
	rt.host.globals[3] = 171
	st = TinselHints.stages(rt.host, imp)
	var keys: Array = st.map(func(x): return x["key"])
	ck(keys == ["imp/find", "imp/escaped", "imp/worm_need"], "escaped, no worm: %s" % [keys])
	rt.host.inventory[2].append(323)
	st = TinselHints.stages(rt.host, imp)
	keys = st.map(func(x): return x["key"])
	ck(keys == ["imp/find", "imp/escaped", "imp/worm_have", "imp/string"], "escaped, worm and no string: %s" % [keys])
	rt.host.inventory[2].append(305)
	keys = TinselHints.stages(rt.host, imp).map(func(x): return x["key"])
	ck(not keys.has("imp/string"), "string in hand: no string stage")
	rt.host.globals[3] = 106
	ck(not TinselHints.active(rt.host).any(func(e): return e["id"] == "imp"), "imp caught: puzzle gone")
	# the page itself, through the menu
	TinselHints.reset(); TinselHints.note_scene("ALSHOP.SCN"); rt.host.globals[3] = 447; rt.host.globals[45] = 0
	menu.close(); menu.open(rt.host)
	menu.press(Vector2i(5, 5)); menu.release()
	menu.key(KEY_ENTER); menu.key(KEY_ENTER); menu.key(KEY_ENTER)
	ck(TinselHints.level("imp/find") == 2 and TinselHints.level("imp/camera") == 1, "menu: asks through the stages in order")
	_compose(menu, rt, "/tmp/claude-0/hints_imp.png")
	# switched off
	TinselAdditions.off[TinselAdditions.HINT_SHEET] = true
	menu.close(); menu.open(rt.host)
	ck(menu.elements().filter(func(e): return e["id"] == "hints").is_empty(), "no button when switched off")
	print("TEST S74 ", "OK" if fails == 0 else "FAILED %d" % fails)
	quit()
