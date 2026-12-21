extends SceneTree
func _initialize() -> void:
	var rm := TinselResourceManager.new(); rm.initialize("data/DISCWLD")
	var s := TinselSession.new()
	s.start(rm, rm.handles.find_by_name("TOILET.SCN"), 1)
	for i in 30: s.tick()
	var h = s.runtime.host
	var ctx := TinselVmContext.new(PackedByteArray([0]), "t")
	var ps := -1
	for i in 200:
		if TinselDw1Library.name_of(i) == "PLAYSAMPLE": ps = i
	h.call_library(ctx, ps, PackedInt32Array([6514, 0]))
	var door: bool = h.samples_played.back() == 6514
	h.play_film(0x3680B608, -1, -1)
	h.call_library(ctx, ps, PackedInt32Array([6514, 0]))
	var slop: bool = h.samples_played.back() == 6160
	var running: bool = h.sound.any_active()
	for i in 400: s.tick()
	print("TEST S123 ", "OK" if door and slop and running and not h.sound.any_active() else "FAIL", door, slop, running, h.sound.any_active())
	quit()
