extends SceneTree
## Step 16b: the scene hopper (SCENEMEN.GRA relocated into the retail INDEX). Needs --data=<folder holding
## SCENEMEN.GRA and INDEX_GRA next to the game data>; skips when they are absent.
var fails := 0
var checks := 0
func check(c: bool, msg: String) -> void:
	checks += 1
	if not c:
		fails += 1
		print("FAIL: ", msg)

func _initialize() -> void:
	var data := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--data="): data = a.substr(7)
	var rm := TinselResourceManager.new()
	check(rm.initialize(data), "data folder")
	var files := TinselSceneHopper.find_files(rm.data_dir)
	if files.is_empty():
		print("test_step16b_hopper: no SCENEMEN.GRA / INDEX_GRA, skipping")
		quit()
		return
	var n_before := rm.handles.entries.size()
	var h := TinselSceneHopper.new().install(rm, FileAccess.get_file_as_bytes(files["gra"]), FileAccess.get_file_as_bytes(files["index"]), _extras(files))
	var with_extras: bool = files["extras"].size() == 2
	check(h.ok, "install: %s" % [h.errors])
	check(h.file_index == n_before, "appended at the end of the INDEX")
	check(rm.handles.find_by_name("SCENEMEN.SCN") == h.file_index, "found by name")
	check(h.old_self == 147, "old index of scenemen.gra is 147, got %d" % h.old_self)
	print("relocated words ", h.relocated_words, " scene args ", h.relocated_scene_args, " missing ", h.missing)
	if with_extras:
		check(h.missing.is_empty(), "nothing missing with XSPOT and TRAILERS installed: %s" % [h.missing])
		for nm in ["XSPOT.SCN", "TRAILERS.SCN"]:
			var inf := TinselSceneLoader.load_scene_info(rm, rm.handles.find_by_name(nm))
			check(inf != null and inf.background != null and inf.background.decoded != null, nm + " loads with its background")
	else:
		check(h.missing.size() == 2 and "trailers.gra" in h.missing and "xspot.gra" in h.missing, "only TRAILERS and XSPOT are absent from retail")
	var info := TinselSceneLoader.load_scene_info(rm, h.file_index)
	check(info != null, "scene info loads")
	if info == null:
		quit()
		return
	check(info.polygons.size() == 138, "138 polygons, got %d" % info.polygons.size())
	check(info.entrances.size() == 1, "one entrance")
	check(info.background != null and info.background.image_header.width == 320 and info.background.image_header.height == 400, "320x400 map background")
	check(rm.errors.is_empty(), "no resource errors: %s" % [rm.errors])
	# every scene handle the scripts use must now name a retail .SCN (or the deliberate NO_SCENE)
	var bad := 0
	var targets := {}
	var bytes := rm.get_file_bytes(h.file_index)
	var chunks := TinselChunkFile.new()
	chunks.parse(bytes, "x")
	for c in chunks.chunks:
		if c.id != TinselSceneHopper.CHUNK_PCODE:
			continue
		var code := bytes.slice(c.payload_offset, c.payload_offset + c.payload_size)
		var prev := []
		for ins in TinselPCodeDisassembler.disassemble(code):
			if ins.opcode == 14 and ins.operand == TinselDw1Library.index_of("NEWSCENE") and prev.size() >= 3:
				var hd: int = prev[prev.size() - 3] & 0xFFFFFFFF
				var fi := hd >> 23
				if fi >= rm.handles.entries.size():
					targets["<none>"] = targets.get("<none>", 0) + 1
				elif not rm.handles.entries[fi].name.to_upper().ends_with(".SCN"):
					bad += 1
				else:
					targets[rm.handles.entries[fi].name] = targets.get(rm.handles.entries[fi].name, 0) + 1
			prev.append(ins.operand if ins.has_operand or ins.opcode == 2 or ins.opcode == 3 else 0)
			if ins.opcode == 2: prev[prev.size() - 1] = 0
			if ins.opcode == 3: prev[prev.size() - 1] = 1
	check(bad == 0, "no NEWSCENE aims at a non-scene file (%d)" % bad)
	print("NEWSCENE targets: ", targets.size(), " distinct; unmapped: ", targets.get("<none>", 0))
	check(targets.size() > 100, "more than 100 distinct scenes reachable, got %d" % targets.size())

	# ---- run it: from RINCEROO, F10 and back
	var s := TinselSession.new()
	check(s.start(rm, rm.handles.find_by_name("RINCEROO.SCN"), 2), "start RINCEROO")
	s.hopper_index = h.file_index
	for i in 5: s.tick()
	s.runtime.host.globals[100] = 77
	var origin := s.runtime
	check(s.toggle_hopper(), "F10 opens the hopper")
	check(s.in_hopper(), "in hopper")
	check(s.runtime.host.globals[100] == 77, "globals carry into the hopper")
	for i in 10: s.tick()
	check(s.runtime.faults().is_empty(), "no script faults in the hopper: %s" % [s.runtime.faults()])
	check(s.runtime.host.actor_tags.is_empty() or not s.runtime.host.actor_tags.has(8) or origin.host.actor_tags.has(8), "hopper's TAGACTOR is suppressed")
	check(s.toggle_hopper(), "F10 returns")
	check(s.runtime == origin and not s.in_hopper(), "back in the scene we left")

	# ---- click every box: each must request a scene that exists (or be one of the two missing)
	var reached := 0
	var fixed_total := 0
	var fixed_wrong := 0
	var failed := 0
	var names := {}
	for pi in info.polygons.size():
		var poly := info.polygons[pi]
		if poly.script_handle == 0 or poly.type == TinselSceneTables.TYPE_PATH:
			continue
		var sess := TinselSession.new()
		sess.start(rm, rm.handles.find_by_name("RINCEROO.SCN"), 2)
		sess.hopper_index = h.file_index
		sess.toggle_hopper()
		for i in 3: sess.tick()
		var c := Vector2i((poly.cx[0] + poly.cx[2]) / 2, (poly.cy[0] + poly.cy[2]) / 2)
		var host := sess.runtime.host
		host.scroll = Vector2i(0, clampi(c.y - 100, 0, 200))
		sess.runtime.pointer_move(c.x - host.scroll.x, c.y - host.scroll.y)
		sess.runtime.pointer_click(TinselInteraction.Click.DOUBLE)
		var before := sess.changes.size()
		for i in 8: sess.tick()
		if sess.changes.size() > before or not sess.errors.is_empty():
			if sess.errors.is_empty():
				reached += 1
				names[sess.runtime.info.name] = true
				var fx := TinselSceneHopper.fix_for(pi)
				if not fx.is_empty():
					fixed_total += 1
					var seen := false # some targets play and move on (death scenes return to the map, TITLE runs on)
					for ch in sess.changes:
						seen = seen or String(ch[1]).to_upper() == String(fx[0]).to_upper() + ".SCN"
					if not seen:
						fixed_wrong += 1
						print("  poly ", pi, " went to ", sess.runtime.info.name, " not ", fx[0])
			else:
				failed += 1
				print("  poly ", pi, ": ", sess.errors[0].substr(0, 90))
	check(fixed_total > 100 and fixed_wrong == 0, "corrected targets: %d boxes, %d went elsewhere" % [fixed_total, fixed_wrong])
	print("boxes that went somewhere: ", reached, ", refused: ", failed, ", distinct scenes: ", names.size())
	check(reached >= 120, "at least 120 boxes lead to a scene, got %d" % reached)
	check(failed <= (0 if with_extras else 2), "only the two scenes retail lacks refuse, got %d" % failed)
	print("test_step16b_hopper: checks ", checks, ", failures ", fails)
	quit()

func _extras(files: Dictionary) -> Dictionary:
	var out := {}
	for nm in files["extras"]:
		out[nm] = FileAccess.get_file_as_bytes(files["extras"][nm])
	return out
