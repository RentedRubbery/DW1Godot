extends SceneTree
## Step 18 tool: in every scene, fires WALKTO / LOOK / ACTION at every scripted TAG and EXIT polygon and
## watches for script faults, engine errors and unimplemented calls.
##   godot --headless -s tests/scene_sweep_events.gd -- --data=<folder> [--part=i/n] [--out=file]
func _initialize() -> void:
	var data := ""; var part := Vector2i(0, 1); var out_path := "sweep_events.txt"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--data="): data = a.substr(7)
		elif a.begins_with("--part="): part = Vector2i(int(a.substr(7).get_slice("/", 0)), int(a.substr(7).get_slice("/", 1)))
		elif a.begins_with("--out="): out_path = a.substr(6)
	var rm := TinselResourceManager.new()
	if not rm.initialize(data):
		print("no data"); quit(2); return
	var out := FileAccess.open(out_path, FileAccess.WRITE)
	var names: Array = []
	for i in rm.handles.entries.size():
		var u: String = rm.handles.entries[i].name.to_upper()
		if u.ends_with(".SCN") and u != "DW.SCN" and u != "SCENEMEN.SCN":
			names.append(i)
	for k in names.size():
		if k % part.y != part.x: continue
		var fi: int = names[k]
		var nm: String = rm.handles.entries[fi].name
		var info := TinselSceneLoader.load_scene_info(rm, fi)
		if info == null: continue
		var en := 1
		if not info.entrances.is_empty(): en = info.entrances[0].number
		print("### ", nm)
		var rt := TinselSceneRuntime.new()
		if not rt.start(rm, fi, en):
			out.store_line("%s: START FAILED" % nm); out.flush(); continue
		for i in 5 * 24: rt.tick()
		var route_total := 0
		var seen_stub := {}
		var seen_fault := {}
		var seen_odd := {}
		for pi in info.polygons.size():
			var p := info.polygons[pi]
			if p.script_handle == 0 or (p.type != TinselSceneTables.TYPE_TAG and p.type != TinselSceneTables.TYPE_EXIT):
				continue
			for ev in [TinselInteraction.EV_WALKTO, TinselInteraction.EV_LOOK, TinselInteraction.EV_ACTION]:
				rt.host.trace.clear()
				rt.host.control_on = true
				rt.host.scene_request = {}
				rt.interaction.run_poly(pi, ev)
				for i in 3 * 24: rt.tick()
				var f := rt.faults()
				route_total += rt.host.world.route_errors
				rt.host.world.route_errors = 0
				if not rt.host.scene_request.is_empty():
					# the scene would have changed: start it afresh so the next test is not stuck at an exit
					rt = TinselSceneRuntime.new()
					rt.start(rm, fi, en)
					for i in 3 * 24: rt.tick()
				for x in f:
					seen_fault["poly %d ev %d: %s" % [pi, ev, String(x).substr(0, 120)]] = true
				for kk in rt.host.stubs_hit:
					if not str(kk).ends_with("(state only)") and not seen_stub.has(kk):
						seen_stub[kk] = "poly %d ev %d" % [pi, ev]
				for t in rt.host.trace:
					var s: String = t
					for pat in ["not a standing mover", "neither end", "which is not a moving actor", "no code for", "UNKNOWN", "not implemented"]:
						if pat in s and not seen_odd.has(pat):
							seen_odd[pat] = "poly %d ev %d: %s" % [pi, ev, s.substr(0, 110)]
		var notes: Array = []
		if not seen_fault.is_empty(): notes.append("FAULTS=" + str(seen_fault.keys()))
		if not seen_stub.is_empty(): notes.append("unimplemented=" + str(seen_stub))
		if not seen_odd.is_empty(): notes.append("trace=" + str(seen_odd))
		if route_total > 0: notes.append("PathOnTheWay failures=%d" % route_total)
		if not rt.errors.is_empty(): notes.append("errors=" + "; ".join(rt.errors).substr(0, 200))
		out.store_line("%s e%d: %s" % [nm, en, " | ".join(notes) if not notes.is_empty() else "ok"])
		out.flush()
	quit()
