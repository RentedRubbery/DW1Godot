extends SceneTree
## ALSHOP: while Death's head films talk, his body stays (a copy of film 0D047FF8 under another actor) until a body film takes over.
func _has(h, film: int) -> bool:
	for o in h.objects:
		if o.film_handle == film and not o.finished: return true
	return false
func _initialize() -> void:
	var rm := TinselResourceManager.new(); rm.initialize("data/DISCWLD")
	var s := TinselSession.new()
	s.start(rm, rm.handles.find_by_name("ALSHOP.SCN"), 1)
	for i in 80: s.tick()
	var rt = s.runtime
	var h = rt.host
	for p in rt.info.polygons:
		if p.script_handle == 0: continue
		var ctx = rt.spawn_context(p.script_handle, "poly%d" % p.index, 0)
		if ctx == null: continue
		ctx.event = 2
		h.held_object = 251
		h.globals[317] = 0
		for t in 12: s.tick()
		if _has(h, 0x0D047E5C): break
	var head_with_body := 0
	var head_only := 0
	var late_body := false
	for t in 700:
		s.tick()
		if _has(h, 0x0D048068) or _has(h, 0x0D047FC4):
			if _has(h, 0x0D047FF8): head_with_body += 1
			else: head_only += 1
		if _has(h, 0x0D047F54) and h._death_body != null: late_body = true
	var ok: bool = head_with_body > 60 and head_only == 0 and not late_body
	print("TEST S124 ", "OK" if ok else "FAIL", " with=", head_with_body, " only=", head_only, " late=", late_body)
	quit()
