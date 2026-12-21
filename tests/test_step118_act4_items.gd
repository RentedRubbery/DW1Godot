extends SceneTree
## The Act IV card takes the earlier acts' story items out of every inventory (and the hand); other items stay.
var fails := 0
func ck(c: bool, m: String) -> void:
	if not c:
		fails += 1
		print("FAIL: ", m)
func _initialize() -> void:
	var rm := TinselResourceManager.new(); rm.initialize("data/DISCWLD")
	var s := TinselSession.new()
	s.start(rm, rm.handles.find_by_name("STREET.SCN"), 1)
	for i in 20: s.tick()
	var h = s.runtime.host
	h.inventory[1] = [302, 264, 100]
	h.inventory[2] = [306, 299, 192, 284]
	h.held_object = 228
	h.scene_request = {"scene": TinselHandleTable.make_handle(rm.handles.find_by_name("ACT4.SCN"), 0), "entrance": 1, "transition": 0}
	for t in 900:
		s.tick()
		if s.runtime.info.name.to_upper() == "ACT4.SCN": break
	var n = s.runtime.host
	ck(s.runtime.info.name.to_upper() == "ACT4.SCN", "reached ACT4")
	ck(n.inventory[1] == [100] or n.inventory[1].has(100), "other Luggage items stay: %s" % [n.inventory[1]])
	ck(not n.inventory[1].has(302) and not n.inventory[1].has(264), "spell and moustache gone")
	ck(n.inventory[2].has(284) and not n.inventory[2].has(306) and not n.inventory[2].has(299) and not n.inventory[2].has(192), "sword, soot, birthmark gone; pouch stays: %s" % [n.inventory[2]])
	ck(n.held_object != 228, "the Eye of Offler in the hand is gone")
	print("TEST S118 ", "OK" if fails == 0 else "FAIL")
	quit()
