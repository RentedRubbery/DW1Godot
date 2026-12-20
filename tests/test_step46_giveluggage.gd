extends SceneTree
## S46: F12 prompt (game/play_scene.gd) puts a typed item id in the Luggage (box 1), not Rincewind's box.
func _initialize() -> void:
	var ps = load("res://game/play_scene.gd").new()
	var fails := 0
	var rm := TinselResourceManager.new(); rm.initialize("data/DISCWLD")
	var sess := TinselSession.new()
	sess.start(rm, rm.handles.find_by_name("RINCEROO.SCN"), 1)
	for i in 20: sess.tick()
	var h = sess.runtime.host
	ps.rt = sess.runtime
	for k in [KEY_2, KEY_2, KEY_3]:
		var e := InputEventKey.new(); e.pressed = true; e.keycode = k; e.unicode = k
		ps._give_key(e)
	var en := InputEventKey.new(); en.pressed = true; en.keycode = KEY_ENTER
	ps.give_typing = true
	ps._give_key(en)
	print(ps._save_note)
	if not h.inventory[1].has(223) or h.inventory[2].has(223): fails += 1
	print(ps._give_to_luggage(99999))
	print("TEST S46 ", "OK" if fails == 0 else "FAILED")
	quit()
