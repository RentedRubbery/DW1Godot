extends SceneTree
## S41 (sheet R90): SPIRE's SETPALETTE recolours the sprites that took the background palette.
func _run(on: bool) -> int:
	TinselFixes.off.erase("bg_palette_follows")
	if not on: TinselFixes.off["bg_palette_follows"] = true
	var rm := TinselResourceManager.new(); rm.initialize("data/DISCWLD")
	var s := TinselSession.new()
	s.start(rm, rm.handles.find_by_name("SPIRE.SCN"), 1)
	for i in 30: s.tick()
	var h = s.runtime.host
	var idx := -1
	for i in 200:
		if TinselDw1Library.name_of(i) == "SETPALETTE": idx = i
	var target = null
	for o in h.objects:
		if not o.is_background and not o.player.initial_pieces().is_empty(): target = o
	if target == null: return -1
	var before: int = target.player.initial_pieces()[0].image.get_data().hex_encode().hash()
	var ctx := TinselVmContext.new(PackedByteArray([0]), "t")
	h.call_library(ctx, idx, PackedInt32Array([0x46039BC8]))
	var after: int = target.player.initial_pieces()[0].image.get_data().hex_encode().hash()
	return 1 if before != after else 0
func _initialize() -> void:
	var a := _run(true); var b := _run(false)
	print("changed: fix on ", a, " off ", b)
	print("TEST S41 OK" if a == 1 and b == 0 else "TEST S41 FAIL")
	quit()
