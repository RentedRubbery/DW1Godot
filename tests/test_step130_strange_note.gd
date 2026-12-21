extends SceneTree
## SQUARE, SQUARE2, SQUARE3: after line 3382 the Strange Man keeps the note until the librarian film starts.
var fails := 0
func check(c: bool, w: String) -> void:
	if not c:
		fails += 1
		print("FAIL: ", w)
func _run(rm, scene: String, talk: int, hit: int, idle_film: int, on: bool) -> void:
	TinselFixes.off.erase(TinselFixes.STRANGE_MAN_NOTE)
	if not on:
		TinselFixes.off[TinselFixes.STRANGE_MAN_NOTE] = true
	var s := TinselSession.new()
	s.start(rm, rm.handles.find_by_name(scene), 1)
	var h = s.runtime.host
	h.globals[281] = 1
	h.globals[363] = 1
	for i in 30: s.tick()
	var poly = null
	for p in s.runtime.info.polygons:
		if poly == null and p.script_handle != 0: poly = p
	var ctx = s.runtime.spawn_context(poly.script_handle, "x", 0)
	ctx.state = TinselVmContext.State.HALTED
	h.play_film(idle_film, -1, -1)
	s.tick()
	var res = h._talk(ctx, talk, 3382)
	var n := 0
	while not res.wait.call() and n < 600:
		s.tick()
		n += 1
	for i in 3: s.tick()
	var lingering = null
	var idle := 0
	for o in h.objects:
		if o.linger: lingering = o
		if o.film_handle in [idle_film]: idle += 1
	if on:
		check(lingering != null and lingering.film_handle == talk, "%s: talk film lingers" % scene)
		check(idle == 0, "%s: no note-less idle in between" % scene)
		h.play_film(hit, -1, -1)
		s.tick()
		var still := false
		for o in h.objects:
			if o.linger: still = true
		check(not still, "%s: the hit film takes over" % scene)
	else:
		check(lingering == null and idle > 0, "%s: off = original (idle returns)" % scene)
func _initialize() -> void:
	var rm := TinselResourceManager.new(); rm.initialize("data/DISCWLD")
	for c in [["SQUARE.SCN", 0x17052550, 0x170501D8, 0x17052480], ["FINALE.SCN", 0x01855534, 0x018553F4, 0x01855464], ["SQUARE2.SCN", 0x178583B4, 0x17856200, 0x178582E4], ["SQUARE3.SCN", 0x180516B0, 0x1804F4FC, 0x180515E0]]:
		_run(rm, c[0], c[1], c[2], c[3], true)
		_run(rm, c[0], c[1], c[2], c[3], false)
	TinselFixes.off.erase(TinselFixes.STRANGE_MAN_NOTE)
	print("TEST 130 ", "OK" if fails == 0 else "FAILED %d" % fails)
	quit()
