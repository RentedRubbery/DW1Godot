extends SceneTree
## S34 (sheet R45): after Windle waves the staff in DINING the staff film comes back (SETACTOR 162).
func _run(fix_on: bool) -> String:
	TinselFixes.off.erase("setactor_restores")
	if not fix_on: TinselFixes.off["setactor_restores"] = true
	var rm := TinselResourceManager.new(); rm.initialize("data/DISCWLD")
	var s := TinselSession.new()
	s.start(rm, rm.handles.find_by_name("DINING.SCN"), 1)
	for i in 5: s.tick()
	var h = s.runtime.host
	h.globals[166] = 0; h.globals[369] = 546
	h.pending_actor_starts.append(162)
	var waved := false
	for i in 6000:
		s.tick()
		var staff := false
		var wave := false
		for o in h.objects:
			if o.actor_id == 162 and not o.finished:
				if o.film_handle == 0x2C870760: wave = true
				if o.film_handle == 0x2C87156C: staff = true
		if wave: waved = true
		elif waved:
			for k in 12:
				s.tick()
				for o in h.objects:
					if o.actor_id == 162 and not o.finished and o.film_handle == 0x2C87156C: staff = true
			return "staff back" if staff else "staff MISSING"
	return "no wave"
func _initialize() -> void:
	var a := _run(true)
	var b := _run(false)
	print("fix on: ", a, " | fix off: ", b)
	if a == "staff back" and b != "staff back" or a == "staff back" and b == "no wave":
		print("TEST S34 OK")
	else:
		print("TEST S34 FAIL")
	quit()
