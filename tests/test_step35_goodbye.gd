extends SceneTree
## S35 (sheet R74): the goodbye hand stays the last conversation icon.
func _initialize() -> void:
	var rm := TinselResourceManager.new(); rm.initialize("data/DISCWLD")
	var s := TinselSession.new()
	s.start(rm, rm.handles.find_by_name("DINING.SCN"), 1)
	for i in 3: s.tick()
	var h = s.runtime.host
	h.inventory[3] = [327, 330, 328, 329, 331]
	h.add_to_inventory(3, 342); h.add_to_inventory(3, 343)
	var a: Array = h.inventory[3].duplicate()
	TinselFixes.off["goodbye_last"] = true
	h.inventory[3] = [327, 330, 328, 329, 331]
	h.add_to_inventory(3, 342)
	var b: Array = h.inventory[3].duplicate()
	print(a, b)
	print("TEST S35 OK" if a == [327,330,328,329,342,343,331] and b[-1] == 342 else "TEST S35 FAIL")
	quit()
