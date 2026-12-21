extends SceneTree
## LIVERY: the scrubbing film swaps the soapy brush (205) for the plain brush (204).
func _initialize() -> void:
	var rm := TinselResourceManager.new(); rm.initialize("data/DISCWLD")
	var s := TinselSession.new()
	s.start(rm, rm.handles.find_by_name("LIVERY.SCN"), 1)
	for i in 30: s.tick()
	var h = s.runtime.host
	h.inventory[2] = [205, 100]
	h.held_object = 205
	var ctx := TinselVmContext.new(PackedByteArray([0]), "t")
	var idx := -1
	for i in 200:
		if TinselDw1Library.name_of(i) == "PLAY": idx = i
	h.call_library(ctx, idx, PackedInt32Array([0x1400C6A4, -1, -1, -1, 0, 0]))
	var ok: bool = not h.inventory[2].has(205) and h.inventory[2].has(204) and h.inventory[2].has(100) and h.held_object != 205
	print("TEST S121 ", "OK" if ok else "FAIL ", h.inventory[2], h.held_object)
	quit()
