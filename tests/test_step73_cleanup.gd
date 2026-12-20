extends SceneTree
## Third cell off in Act 4; PASTHIDE's hideout film no longer jumps off screen for a frame.
var fails := 0
func ck(c: bool, m: String) -> void:
	if not c:
		fails += 1
		print("FAIL ", m)
func _initialize() -> void:
	var rm := TinselResourceManager.new(); rm.initialize("data/DISCWLD")
	# the Act 4 scene really sets global 70 to the value the cell checks
	var a4 := TinselSceneRuntime.new()
	a4.start(rm, rm.handles.find_by_name("ACT4.SCN"), 1)
	for i in 400: a4.tick()
	print("g70 after ACT4: ", a4.host.globals[70])
	ck(int(a4.host.globals[70]) == TinselAdditions.CELL_ACT4_VALUE, "ACT4 sets g70 to 154, got %d" % a4.host.globals[70])
	for act4 in [false, true]:
		var rt := TinselSceneRuntime.new()
		rt.start(rm, rm.handles.find_by_name("DUNGEON.SCN"), -1, PackedInt32Array(), true, null)
		rt.host.globals[70] = 154 if act4 else 162
		rt.tick(); rt.tick()
		var poly = null
		for p in rt.info.polygons:
			if p.id == 600: poly = p
		ck(poly != null, "cell polygon exists")
		ck(rt.host.is_tag_enabled(poly) == (not act4), "cell tag enabled=%s in act4=%s" % [rt.host.is_tag_enabled(poly), act4])
	# the flicker frame
	var film := TinselStructs.read_film(rm, 0x1D010590)
	var fr := TinselAnimScript.decode(rm, film.reels[1].script_handle).frame_handles()
	for fixed in [true, false]:
		TinselFixes.off.erase(TinselFixes.PASTHIDE_JUMP_FRAME)
		if not fixed: TinselFixes.off[TinselFixes.PASTHIDE_JUMP_FRAME] = true
		var pl := TinselReelPlayer.for_film_reel(rm, film, 1, {})
		var y: int = pl._pieces_for(fr[9])[0].top_left.y
		ck(y == (-76 if fixed else -764), "frame 9 y=%d fixed=%s" % [y, fixed])
	print("TEST S73 ", "OK" if fails == 0 else "FAILED %d" % fails)
	quit()
