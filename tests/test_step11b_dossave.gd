extends SceneTree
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
	if not rm.initialize(data): print("no data"); quit(2); return
	var path := data.get_base_dir().path_join("DISCWLD.CD/SAVE/SG.1")
	if not FileAccess.file_exists(path):
		print("no SG.1 at ", path, " - skipping"); quit(0); return
	var sv := TinselDosSave.load_file(path)
	check(sv.ok, "parses: %s" % sv.error)
	check(sv.description == "bar", "description '%s'" % sv.description)
	var fi := TinselHandleTable.handle_index(sv.scene_handle)
	check(rm.handles.entries[fi].name.to_lower() == "bar.scn", "scene is bar.scn")
	check(sv.movers[0]["active"] and sv.movers[0]["x"] == 408 and sv.movers[0]["y"] == 157, "lead mover at 408,157: %s" % [sv.movers[0]])
	check(sv.actors.size() == 23, "23 saved actors")
	check(sv.scroll_left == 320 and sv.scroll_top == 0, "scroll offset")
	check(sv.midi_handle == 0x1d9b0 and sv.midi_loop, "tune")
	check(sv.globals.size() == 388 and sv.globals[7] == 456 and sv.globals[8] == 456, "globals")
	var s := TinselSession.new()
	check(s.load_dos_save(rm, sv), "loads: %s" % [s.errors])
	check(s.runtime.info.name.to_lower() == "bar.scn", "running BAR")
	var m = s.runtime.host.movers.get_mover(TinselMoverSystem.LEAD_ACTOR)
	check(m.active and m.obj_x == 408 and m.obj_y == 157, "Rincewind placed at 408,157 (%d,%d)" % [m.obj_x, m.obj_y])
	check(s.runtime.host.globals[0] == 172 and s.runtime.host.globals[10] == 183, "globals applied")
	check(s.runtime.host.music.is_playing(), "tune playing")
	for t in 48: s.tick()
	check(s.runtime.faults().is_empty(), "runs 2 s without faults: %s" % [s.runtime.faults().slice(0, 2)])
	check(sv.format == "dos", "format dos")
	check(sv.inventories[2] == [284] and sv.inventories[1] == [200, 198] and sv.inventories[3] == [327, 330, 329, 331], "DOS inventory %s" % [sv.inventories])
	var bi := TinselSceneLoader.load_scene_info(rm, fi)
	check(bi.background.film_handle == sv.background_handle, "DOS background handle matches this data set (0x%X)" % bi.background.film_handle)
	# optional ScummVM save: --scummvm=<file>
	var sp := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--scummvm="): sp = a.substr(10)
	if sp != "":
		var sm := TinselDosSave.load_file(sp)
		check(sm.ok and sm.format == "scummvm", "scummvm save parses: %s" % sm.error)
		check(sm.description == "BUTTS" and sm.play_time_ms == 2824888, "header: %s %d" % [sm.description, sm.play_time_ms])
		check(sm.inventories[1] == [195, 305, 254, 293] and sm.inventories[2] == [284, 274, 208] and sm.inventories[3].is_empty(), "ScummVM inventory %s" % [sm.inventories])
		check(sm.movers[0]["x"] == 136 and sm.movers[0]["y"] == 178 and sm.movers[1]["actor"] == 8, "movers")
		check(sm.actors.size() == 9 and sm.globals[0] == 172 and sm.globals[2] == 168 and sm.globals[7] == 171, "actors/globals")
		check(sm.midi_loop, "tune loop flag")
		var s2 := TinselSession.new()
		check(s2.load_dos_save(rm, sm), "ScummVM save loads into a session: %s" % [s2.errors])
		check(s2.runtime.info.name.to_lower() == "citygate.scn", "remapped to CITYGATE (%s) notes %s" % [s2.runtime.info.name, s2.notes])
		check(s2.runtime.host.inventory[2] == [284, 274, 208] and s2.runtime.host.inventory[1] == [195, 305, 254, 293], "inventory applied")
		for t in 48: s2.tick()
		check(s2.runtime.faults().is_empty(), "citygate runs 2 s cleanly: %s" % [s2.runtime.faults().slice(0, 2)])
	var bad := TinselDosSave.new()
	check(not bad.parse(PackedByteArray([1, 2, 3])), "short file rejected")
	print("step11b: %d checks, %d failed" % [checks, fails])
	quit(0 if fails == 0 else 1)
