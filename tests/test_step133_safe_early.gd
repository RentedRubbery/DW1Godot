extends SceneTree
## PASTINNR: during line 4910 the safe (3582B4D4) and box (3582B46C) come back 12 ticks before the line ends.
var fails := 0
func check(c: bool, w: String) -> void:
	if not c:
		fails += 1
		print("FAIL: ", w)
func _has(h, film: int) -> bool:
	for o in h.objects:
		if o.film_handle == film and not o.finished:
			return true
	return false
func _run(rm, on: bool) -> Dictionary:
	TinselFixes.off.erase(TinselFixes.SAFE_BOX_EARLY)
	if not on:
		TinselFixes.off[TinselFixes.SAFE_BOX_EARLY] = true
	var s := TinselSession.new()
	s.start(rm, rm.handles.find_by_name("PASTINNR.SCN"), 2)
	var h = s.runtime.host
	h.globals[363] = 1
	for i in 30: s.tick()
	var ctx = s.runtime.spawn_context(s.runtime.info.polygons[10].script_handle, "x", 0)
	ctx.state = TinselVmContext.State.HALTED
	h.play_film(0x3582C08C, -1, -1)
	h.killactor_for_test(82) if h.has_method("killactor_for_test") else null
	for o in h.objects.duplicate():
		if o.film_handle in [0x3582B4D4, 0x3582B46C]:
			h.objects.erase(o)
	var res = h.call_library(ctx, 98, PackedInt32Array([7, 137, 81, 4910]))
	var t_back := -1
	var t_end := -1
	for t in 800:
		s.tick()
		if t_back < 0 and _has(h, 0x3582B4D4) and _has(h, 0x3582B46C):
			t_back = t
		if res.wait == null or res.wait.call():
			t_end = t
			break
	return {"back": t_back, "end": t_end}
func _initialize() -> void:
	var rm := TinselResourceManager.new(); rm.initialize("data/DISCWLD")
	var a := _run(rm, true)
	var b := _run(rm, false)
	print("ON ", a, " OFF ", b)
	check(a["end"] > 24 and a["back"] >= 0 and a["end"] - a["back"] >= 10 and a["end"] - a["back"] <= 14, "back about 12 ticks before the line ends: %s" % a)
	check(b["back"] < 0, "off: nothing comes back during the line: %s" % b)
	TinselFixes.off.erase(TinselFixes.SAFE_BOX_EARLY)
	print("TEST 133 ", "OK" if fails == 0 else "FAILED %d" % fails)
	quit()
