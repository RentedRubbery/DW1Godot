extends SceneTree
## S36 (sheet R83): the sheet costume (PASTINNR's AUXSCALE reels at scale 6) is still Rincewind's in PASTENSU.
func _scale6_stand(on: bool) -> int:
	TinselFixes.off.erase("lead_aux_carries")
	if not on: TinselFixes.off["lead_aux_carries"] = true
	var rm := TinselResourceManager.new(); rm.initialize("data/DISCWLD")
	var a := TinselSceneRuntime.new()
	a.start(rm, rm.handles.find_by_name("PASTINNR.SCN"), 2)
	for i in 5: a.tick()
	var b := TinselSceneRuntime.new()
	b.start(rm, rm.handles.find_by_name("PASTENSU.SCN"), 1, PackedInt32Array(), true, a.host)
	for i in 5: b.tick()
	var m = b.host.movers.get_mover(-2)
	return int(m.stand_reels[5][0])
func _initialize() -> void:
	var on := _scale6_stand(true)
	var off := _scale6_stand(false)
	print("scale-6 stand reel: fix on %X, off %X" % [on, off])
	print("TEST S36 OK" if on != off and on != 0 else "TEST S36 FAIL")
	quit()
