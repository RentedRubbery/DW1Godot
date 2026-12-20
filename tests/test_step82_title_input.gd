extends SceneTree
## S82: on the title screen a key or a click opens the menu (and does not start the opening); Start a new game goes on to the opening.
var fails := 0
var checks := 0
func check(c: bool, msg: String) -> void:
	checks += 1
	if not c:
		fails += 1
		print("FAIL: ", msg)

func _key(code: int) -> InputEventKey:
	var e := InputEventKey.new()
	e.keycode = code
	e.pressed = true
	return e

func _click(btn: int) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = btn
	e.pressed = true
	e.position = Vector2(320, 200)
	return e

func _initialize() -> void:
	var p = load("res://game/play_scene.gd").new()
	root.add_child(p)
	await process_frame
	await process_frame
	if p.rt == null:
		print("no data"); quit(2); return
	for i in 90: p.session.tick()
	check(p.rt.host.scene_label == "title.scn", "on the title: " + p.rt.host.scene_label)
	check(not p.menu.is_open(), "the menu is closed")
	# a key opens the menu and the title does not go on
	p._unhandled_input(_key(KEY_A))
	check(p.menu.is_open(), "a key press opens the menu")
	for i in 60: p.session.tick()
	check(p.rt.host.scene_label == "title.scn", "and the title is still there (no opening yet)")
	check(p.menu.save_reason != "", "Save has a reason to be blank: " + p.menu.save_reason)
	p.menu.close()
	p._pad_active = true # (puts the pointer inside the picture: a click out in the side bars does nothing)
	p._mouse_seen = p.get_viewport().get_mouse_position()
	p._pad_pos = p._origin + Vector2(100, 100) * p._scale_px
	# a click does the same, a wheel turn and a function key do not
	p._unhandled_input(_click(MOUSE_BUTTON_LEFT))
	check(p.menu.is_open(), "a click opens the menu")
	p.menu.close()
	p._unhandled_input(_key(KEY_SHIFT))
	check(not p.menu.is_open(), "a lone Shift does nothing")
	p._unhandled_input(_click(MOUSE_BUTTON_WHEEL_UP))
	check(not p.menu.is_open(), "the wheel does nothing")
	for i in 60: p.session.tick()
	check(p.rt.host.scene_label == "title.scn", "mouse and keys never reached the title's WAITKEY")
	# Start a new game from the menu
	p._unhandled_input(_key(KEY_ENTER))
	check(p.menu.is_open() and p.menu.title_mode, "menu open in title mode")
	var els: Array = p.menu.elements()
	for i in els.size():
		if els[i]["id"] == "restart": p.menu.selected = i
	p._unhandled_input(_key(KEY_ENTER))
	check(not p.menu.is_open(), "the menu closes")
	var n := 0
	while p.rt.host.scene_label == "title.scn" and n < 100:
		p.session.tick(); n += 1
	check(p.rt.host.scene_label == "turtle.scn", "Start a new game goes on to the opening: " + p.rt.host.scene_label)
	# the same keys in the game do not do any of this
	check(not TinselAdditions.title_menu_active("TURTLE.SCN"), "only the title")
	print("step82: %d checks, %d failed" % [checks, fails])
	quit(1 if fails > 0 else 0)
