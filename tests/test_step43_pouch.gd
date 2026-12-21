extends SceneTree
## S43 (sheet R92): the Whistle clears Rincewind's box (except Handshake 241, Pickpocket 274, Pouch 284/285), once only; SETINVSIZE on box 2 only once.
func _initialize() -> void:
	var rm := TinselResourceManager.new(); rm.initialize("data/DISCWLD")
	var s := TinselSession.new()
	s.start(rm, rm.handles.find_by_name("RINCEROO.SCN"), 1)
	for i in 20: s.tick()
	var h = s.runtime.host
	h.inventory[2] = [284, 274, 247, 241, 264]
	h.inventory[1] = [195]
	h.add_to_inventory(2, 322)
	var box2: Array = h.inventory[2].duplicate(); box2.sort()
	var box1: Array = h.inventory[1].duplicate(); box1.sort()
	var ok1: bool = box2 == [241, 274, 284, 322] and box1 == [195, 247, 264]
	h.add_to_inventory(1, 322)
	h.inventory[2] = [284, 241, 100]
	h.add_to_inventory(2, 322)
	ok1 = ok1 and h.inventory[2].has(100) # the second time (the Whistle put back) moves nothing
	var ctx := TinselVmContext.new(PackedByteArray([0]), "t")
	var idx := -1
	for i in 200:
		if TinselDw1Library.name_of(i) == "SETINVSIZE": idx = i
	h.inv_size[2] = Vector2i(3, 3)
	h.call_library(ctx, idx, PackedInt32Array([2, 2, 2, 2, 2, 2, 2]))
	var first_reset: bool = not h.inv_size.has(2) # first call resizes (takes the start size again)
	h.inv_size[2] = Vector2i(3, 3) # the player drags it bigger
	h.call_library(ctx, idx, PackedInt32Array([2, 2, 2, 2, 2, 2, 2]))
	var kept: bool = h.inv_size.get(2) == Vector2i(3, 3)
	print("whistle ", ok1, " first resize ", first_reset, " second ignored ", kept)
	print("TEST S43 OK" if ok1 and first_reset and kept else "TEST S43 FAIL")
	quit()
