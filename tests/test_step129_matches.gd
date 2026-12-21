extends SceneTree
## Matches on the Old Timers: Act I as before; from Act II on Rincewind says 3656 and nothing changes.
func _run(rm, scene: String, act: int, g137: int, use := true) -> Dictionary:
	var s := TinselSession.new()
	s.start(rm, rm.handles.find_by_name(scene), 1)
	var h = s.runtime.host
	h.globals[281] = act
	h.globals[363] = 1
	for i in 40: s.tick()
	h.globals[137] = g137
	var poly = null
	if not use:
		for i in 600: s.tick()
		return {"g137": int(h.globals[137])}
	for p in s.runtime.info.polygons:
		if p.index == 18: poly = p
	var ctx = s.runtime.spawn_context(poly.script_handle, "poly18", 0)
	ctx.poly = 18
	ctx.event = 2
	h.held_object = 262
	h.inventory[2] = [262]
	var said := false
	var ach := TinselAchievements.new()
	ach.update(s)
	h.trace_limit = 100000
	h.trace.clear()
	var jumped := false
	for t in 600:
		s.tick()
		ach.update(s)
		for o in h.objects:
			if o.film_handle in [0x17855178, 0x1704F4D0, 0x1804EAE0] and not o.finished: jumped = true
	for l in h.trace:
		if str(l).contains("text 3656"): said = true
	return {"said": said, "jumped": jumped, "g137": int(h.globals[137]), "control": h.control_on, "ach": ach.fired.has("old_timer_matched")}
func _initialize() -> void:
	var rm := TinselResourceManager.new(); rm.initialize("data/DISCWLD")
	var fails := 0
	for sc in ["SQUARE.SCN", "SQUARE2.SCN", "SQUARE3.SCN"]:
		var a := _run(rm, sc, 2, 132)
		print(sc, " act2 ", a)
		var base := _run(rm, sc, 2, 132, false)
		if not (a["said"] and not a["jumped"] and a["g137"] == base["g137"] and a["control"] and not a["ach"]): fails += 1
		print("   baseline g137 ", base)
		var b := _run(rm, sc, 1, 121)
		print(sc, " act1 ", b)
		if not (not b["said"] and b["jumped"] and b["g137"] == 425 and b["ach"]): fails += 1
	print("TEST S129 ", "OK" if fails == 0 else "FAIL %d" % fails)
	quit()
