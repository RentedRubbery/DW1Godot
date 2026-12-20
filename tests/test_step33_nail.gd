extends SceneTree
## Step 33: ININVENTORY counts the held item (BAR beam: hold the nail, mallet in the Luggage).
var fails := 0
func check(c: bool, m: String) -> void:
	if not c:
		fails += 1; print("FAIL: ", m)
func _initialize() -> void:
	TinselFixes.off["click_delay"] = true
	var rm := TinselResourceManager.new(); rm.initialize("data/DISCWLD")
	for first in [266, 261]:
		var s := TinselSession.new()
		s.start(rm, rm.handles.find_by_name("BAR.SCN"), 1)
		for i in 400: s.tick()
		var h := s.runtime.host
		h.globals[142] = 0
		h.inventory[1] = [210, 261, 266, 305]
		h.hold_object(first)
		var poly := -1
		for p in s.runtime.info.polygons:
			if p.type == TinselSceneTables.TYPE_TAG and p.id == 8: poly = p.index
		check(poly >= 0, "beam polygon found")
		s.runtime.interaction.run_poly(poly, TinselInteraction.EV_ACTION)
		for i in 1500: s.tick()
		check(h.globals[142] == 1, "first=%d: beam done (g142)" % first)
		check(not h.inventory[1].has(266) and h.held_object != 266, "first=%d: nail used up" % first)
		check(h.held_object == 261 or h.inventory[1].has(261), "first=%d: mallet kept" % first)
	print("step33: ", "OK" if fails == 0 else "%d FAIL" % fails)
	quit(fails)
