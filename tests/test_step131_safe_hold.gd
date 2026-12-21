extends SceneTree
## PASTINNR film 3582BC98: the reading picture (frame 75) is held until line 4908 starts; the last picture is held until
## the hammer film (3582C08C / 3582BEEC) replaces it.
var fails := 0
func check(c: bool, w: String) -> void:
	if not c:
		fails += 1
		print("FAIL: ", w)
func _bc(h):
	for o in h.objects:
		if o.film_handle == 0x3582BC98 and o.column == 0 and not o.finished:
			return o
	return null
func _initialize() -> void:
	var rm := TinselResourceManager.new(); rm.initialize("data/DISCWLD")
	var film := TinselStructs.read_film(rm, 0x3582BC98)
	var sc := TinselAnimScript.decode(rm, film.reels[0].script_handle)
	var keys := sc.instrs.keys(); keys.sort()
	var fr := []
	for k in keys:
		if sc.instrs[k].op == 100: fr.append(sc.instrs[k].frame_handle)
	for on in [true, false]:
		TinselFixes.off.erase(TinselFixes.SAFE_PAPER_HOLD)
		if not on:
			TinselFixes.off[TinselFixes.SAFE_PAPER_HOLD] = true
		var s := TinselSession.new()
		s.start(rm, rm.handles.find_by_name("PASTINNR.SCN"), 2)
		var h = s.runtime.host
		h.globals[363] = 1
		for i in 30: s.tick()
		var ctx = s.runtime.spawn_context(s.runtime.info.polygons[10].script_handle, "x", 0)
		ctx.state = TinselVmContext.State.HALTED
		h.play_film(0x3582BC98, -1, -1)
		var idx_at := {}
		for t in 400:
			s.tick()
			var o = _bc(h)
			if o == null:
				break
			idx_at[o.steps] = fr.find(o.player.stepper.frame_handle)
			if on and t == 250:
				break
		var o = _bc(h)
		if on:
			check(o != null and o.paper_held, "held at the reading picture")
			check(idx_at.get(80) == 75 and idx_at.get(100) == 75, "picture stays on frame 75 while the steps run on (%s / %s)" % [idx_at.get(80), idx_at.get(100)])
			check(o.steps > 100, "the step count keeps running (%d)" % o.steps)
			h.call_library(ctx, 98, PackedInt32Array([7, 137, 81, 4904]))
			check(_bc(h).paper_held, "another line does not let go")
			h.call_library(ctx, 98, PackedInt32Array([7, 137, 81, 4908]))
			check(not _bc(h).paper_held and _bc(h).steps == 76, "line 4908 lets go; steps back in line with the picture")
			var seen := false
			for t in 600:
				s.tick()
				if _bc(h) == null: break
			var o2 = _bc(h)
			check(o2 != null, "last picture still up after the film's end (not finished)")
			h.play_film(0x3582C08C, -1, -1)
			s.tick()
			check(_bc(h) == null, "the hammer film takes it over")
		else:
			check(o == null or not o.paper_held, "off: no hold")
			check(idx_at.get(100, -1) > 75, "off: the film goes on past frame 75")
	TinselFixes.off.erase(TinselFixes.SAFE_PAPER_HOLD)
	print("TEST 131 ", "OK" if fails == 0 else "FAILED %d" % fails)
	quit()
