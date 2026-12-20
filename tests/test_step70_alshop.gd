extends SceneTree
## Additions 15 (smoke half see-through) and 16 (the alchemist's run starts at frame 10).
var fails := 0
func ck(c: bool, m: String) -> void:
	if not c:
		fails += 1
		print("FAIL ", m)
func _alpha_max(o: TinselFilmObject) -> float:
	var m := 0.0
	for p in o.player.pieces():
		for y in p.image.get_height():
			for x in p.image.get_width():
				m = maxf(m, p.image.get_pixel(x, y).a)
	return m
func _fresh() -> TinselSceneRuntime:
	var rm := TinselResourceManager.new(); rm.initialize("data/DISCWLD")
	var rt := TinselSceneRuntime.new()
	rt.start(rm, rm.handles.find_by_name("ALSHOP.SCN"), -1, PackedInt32Array(), true, null)
	return rt
func _initialize() -> void:
	var idx := {}
	for on in [true, false]:
		TinselAdditions.off.erase(TinselAdditions.ALSHOP_SMOKE); TinselAdditions.off.erase(TinselAdditions.ALCHEMIST_RUN)
		if not on:
			TinselAdditions.off[TinselAdditions.ALSHOP_SMOKE] = true; TinselAdditions.off[TinselAdditions.ALCHEMIST_RUN] = true
		var rt := _fresh()
		var h := rt.host
		for film in [0x0D047C64, 0x0E0312D8, 0x0E031138]:
			h.play_film(film, -1, -1)
			for i in 40: rt.tick()
			for o in h.objects:
				print("  obj %X col %d visible %s" % [o.film_handle, o.column, o.player.is_visible()])
				if o.film_handle == film and o.player.is_visible():
					var a := _alpha_max(o)
					var want := 0.5 if on and (film != 0x0E031138 or o.column == 1) else 1.0
					print("film %X col %d alpha %.2f on=%s" % [film, o.column, a, on])
					ck(absf(a - want) < 0.02, "alpha film %X col %d on=%s got %.2f" % [film, o.column, on, a])
		var o2 := h.play_film(0x0D04761C, -1, -1)
		var f0 := TinselAnimScript.decode(rt.rm, TinselStructs.read_film(rt.rm, 0x0D04761C).reels[0].script_handle).frame_handles()
		rt.tick(); rt.tick()
		idx[on] = f0.find(o2.player.stepper.frame_handle)
	ck(idx[true] - idx[false] == 10, "alchemist starts 10 frames in: on %d off %d" % [idx[true], idx[false]])
	print("TEST S70 ", "OK" if fails == 0 else "FAILED %d" % fails)
	quit()
