extends SceneTree
## DUNGEON: the Fool's stretch film (31839894) keeps its last frame up after it ends.
func _initialize() -> void:
	var rm := TinselResourceManager.new(); rm.initialize("data/DISCWLD")
	var s := TinselSession.new()
	s.start(rm, rm.handles.find_by_name("DUNGEON.SCN"), 1)
	for i in 30: s.tick()
	var h = s.runtime.host
	h.play_film(0x31839894, -1, -1)
	for i in 600: s.tick()
	var alive := false
	for o in h.objects:
		if o.film_handle == 0x31839894 and not o.finished:
			alive = true
	print("TEST S122 ", "OK" if alive else "FAIL")
	TinselFixes.off[TinselFixes.FOOL_HOLDS_AFTER_STRETCH] = true
	var s2 := TinselSession.new()
	s2.start(rm, rm.handles.find_by_name("DUNGEON.SCN"), 1)
	for i in 30: s2.tick()
	s2.runtime.host.play_film(0x31839894, -1, -1)
	for i in 600: s2.tick()
	var gone := true
	for o in s2.runtime.host.objects:
		if o.film_handle == 0x31839894: gone = false
	print("TEST S122b ", "OK" if gone else "FAIL(off)")
	quit()
