extends SceneTree
## Step 32 (R74): OBJECTHELD(-1) with an item in hand puts it in the Luggage; switch off = the data's own consume.
var fails := 0
func check(c: bool, m: String) -> void:
	if not c:
		fails += 1; print("FAIL: ", m)
func _initialize() -> void:
	var data := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--data="): data = a.substr(7)
	var rm := TinselResourceManager.new()
	if not rm.initialize(data): print("no data"); quit(2); return
	var s := TinselSession.new()
	s.start(rm, rm.handles.find_by_name("DINING.SCN"), 1)
	for i in 200: s.tick()
	var h = s.runtime.host
	h.inventory[1] = [210]; h.inventory[2] = [284, 274, 305]
	h.hold_object(305)
	check(h.held_object == 305 and not h.inventory[2].has(305), "string in hand, out of box")
	h.hold_object(-1)
	check(h.held_object == -1 and h.inventory[1].has(305), "release puts the string in the Luggage")
	h.hold_object(-1)
	check(h.held_object == -1, "releasing nothing is harmless")
	TinselFixes.off["release_to_luggage"] = true
	h.inventory[1] = [210]; h.held_object = 305
	h.hold_object(-1)
	check(not h.inventory[1].has(305) and not h.inventory[2].has(305), "fix off: consumed as the data says")
	print("step32: ", "OK" if fails == 0 else "%d FAIL" % fails)
	quit(fails)
