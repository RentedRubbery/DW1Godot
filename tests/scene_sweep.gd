extends SceneTree
## Step 18 tool: starts every entrance of every scene and runs it for a while, reporting faults,
## engine errors and unimplemented libcalls. Usage:
##   godot --headless -s tests/scene_sweep.gd -- --data=<folder> [--part=i/n] [--seconds=8] [--out=file]
func _initialize() -> void:
	var data := ""; var part := Vector2i(0, 1); var secs := 8; var out_path := "sweep.txt"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--data="): data = a.substr(7)
		elif a.begins_with("--part="): part = Vector2i(int(a.substr(7).get_slice("/", 0)), int(a.substr(7).get_slice("/", 1)))
		elif a.begins_with("--seconds="): secs = int(a.substr(10))
		elif a.begins_with("--out="): out_path = a.substr(6)
	var rm := TinselResourceManager.new()
	if not rm.initialize(data):
		print("no data"); quit(2); return
	var out := FileAccess.open(out_path, FileAccess.WRITE)
	var names: Array = []
	for i in rm.handles.entries.size():
		var n: String = rm.handles.entries[i].name
		var u := n.to_upper()
		if u.ends_with(".SCN") and u != "DW.SCN" and u != "SCENEMEN.SCN":
			names.append(i)
	for k in names.size():
		if k % part.y != part.x: continue
		var fi: int = names[k]
		var info := TinselSceneLoader.load_scene_info(rm, fi)
		if info == null:
			out.store_line("%s: LOAD FAILED %s" % [rm.handles.entries[fi].name, "; ".join(rm.errors)]); out.flush(); continue
		var ents: Array = []
		for e in info.entrances: ents.append(e.number)
		if ents.is_empty(): ents.append(-1)
		for en in ents:
			print("### ", rm.handles.entries[fi].name, " entrance ", en)
			var rt := TinselSceneRuntime.new()
			var ok := rt.start(rm, fi, en)
			var line := "%s e%d" % [rm.handles.entries[fi].name, en]
			if not ok:
				out.store_line(line + ": START FAILED " + "; ".join(rt.errors)); out.flush(); continue
			for i in secs * 24: rt.tick()
			var h := rt.host
			var notes: Array = []
			if not rt.errors.is_empty(): notes.append("errors=" + "; ".join(rt.errors).substr(0, 200))
			var f := rt.faults()
			if not f.is_empty(): notes.append("FAULTS=" + "; ".join(f).substr(0, 300))
			var st := []
			for kk in h.stubs_hit:
				if not str(kk).ends_with("(state only)"): st.append("%s x%d" % [kk, h.stubs_hit[kk]])
			if not st.is_empty(): notes.append("unimplemented=" + ", ".join(st))
			var odd := {}
			for t in h.trace:
				var s: String = t
				for pat in ["not a standing mover", "neither end", "which is not a moving actor", "no code for", "unknown", "UNKNOWN", "not implemented", "no sample", "no object"]:
					if pat in s:
						var key := s.substr(s.find("]") + 2)
						key = key.substr(key.find(" ") + 1) if key.begins_with(rm.handles.entries[fi].name) else key
						odd[pat] = int(odd.get(pat, 0)) + 1
			if not odd.is_empty(): notes.append("trace=" + str(odd))
			if h.scene_request.size() > 0: notes.append("requests scene 0x%X e%d" % [h.scene_request.get("scene", 0), h.scene_request.get("entrance", 0)])
			out.store_line(line + (": " + " | ".join(notes) if not notes.is_empty() else ": ok"))
			out.flush()
	quit()
