extends SceneTree
## S42 (sheet R91): a save remembers the size the player gave the Luggage window (and the other window layout state).
func _initialize() -> void:
	var rm := TinselResourceManager.new(); rm.initialize("data/DISCWLD")
	var s := TinselSession.new()
	s.start(rm, rm.handles.find_by_name("RINCEROO.SCN"), 1)
	for i in 20: s.tick()
	var h = s.runtime.host
	h.inv_size[1] = Vector2i(5, 4)
	h.inv_window_pos[1] = Vector2i(40, 33)
	h.inv_scroll[1] = 1
	h.inv_config[2]["max"] = Vector2i(3, 2) # as a SETINVSIZE would
	var d := TinselQuickSave.capture(s, "t")
	d = JSON.parse_string(JSON.stringify(d)) # through a file, as the real thing
	var s2 := TinselSession.new()
	var why := TinselQuickSave.restore(s2, rm, d)
	var h2 = s2.runtime.host
	print("restore: '", why, "' size ", h2.inv_size.get(1), " pos ", h2.inv_window_pos.get(1), " scroll ", h2.inv_scroll.get(1), " box2 max ", h2.inv_config[2]["max"])
	var ok: bool = why == "" and h2.inv_size.get(1) == Vector2i(5, 4) and h2.inv_window_pos.get(1) == Vector2i(40, 33) and h2.inv_scroll.get(1) == 1 and h2.inv_config[2]["max"] == Vector2i(3, 2)
	print("TEST S42 OK" if ok else "TEST S42 FAIL")
	quit()
