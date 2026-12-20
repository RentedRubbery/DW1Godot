extends SceneTree
## S83: the game-folder check (complete? which release?) and the normal start at PSYGNOSI.
var fails := 0
var checks := 0
func check(c: bool, msg: String) -> void:
	checks += 1
	if not c:
		fails += 1
		print("FAIL: ", msg)

func _initialize() -> void:
	var rm := TinselResourceManager.new()
	var data := "data/DISCWLD"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--data="): data = a.substr(7)
	if not rm.initialize(data):
		print("no data folder"); quit(2); return
	var r := TinselGameCheck.inspect(rm)
	check(r.ok(), "the real folder is complete: " + "; ".join(r.fatal))
	check(r.verified() and r.version_id == "dw1_pc_english_may1995", "and it is the known release (%s)" % r.version_id)
	check(r.language == "English", "language English: " + r.language)
	check(r.text().begins_with("Game files OK"), "the summary says so: " + r.text())

	# the scene hopper adds SCENEMEN.SCN to the handle table in memory (it is not a file in the folder): not a missing file
	rm.add_virtual_file("SCENEMEN.SCN", PackedByteArray([1, 2, 3]))
	var rh := TinselGameCheck.inspect(rm)
	check(rh.ok() and rh.verified(), "the hopper's in-memory SCENEMEN.SCN is not reported missing: " + "; ".join(rh.fatal))
	# a folder that is all there except for MIDI.DAT, which is different: complete, but not the known release
	var tmp := ProjectSettings.globalize_path("user://s83_unknown")
	DirAccess.make_dir_recursive_absolute(tmp)
	var src := data if data.is_absolute_path() else ProjectSettings.globalize_path("res://").path_join(data)
	for f in DirAccess.get_files_at(src):
		if f == "MIDI.DAT":
			var fa := FileAccess.open(tmp.path_join(f), FileAccess.WRITE)
			fa.store_string("not the real music file")
			fa.close()
		elif not FileAccess.file_exists(tmp.path_join(f)):
			OS.execute("ln", ["-s", src.path_join(f), tmp.path_join(f)])
	var rm2 := TinselResourceManager.new()
	check(rm2.initialize(tmp), "the altered folder opens")
	var r2 := TinselGameCheck.inspect(rm2)
	check(r2.ok() and not r2.verified(), "complete but not a known release: fatal=%s id=%s" % [r2.fatal, r2.version_id])
	check(r2.text().contains("Unrecognised"), "and says so")

	# a folder with the INDEX only: every file missing
	var tmp2 := ProjectSettings.globalize_path("user://s83_empty")
	DirAccess.make_dir_recursive_absolute(tmp2)
	DirAccess.copy_absolute(src.path_join("INDEX"), tmp2.path_join("INDEX"))
	var rm3 := TinselResourceManager.new()
	check(rm3.initialize(tmp2), "an INDEX alone opens")
	var r3 := TinselGameCheck.inspect(rm3)
	check(not r3.ok() and not r3.verified(), "missing files stop the game")
	check(r3.text().begins_with("The Discworld game files are not complete") or r3.text().contains("does not look like"), "with a message: " + r3.text().left(120))

	# one file the wrong size
	var tmp3 := ProjectSettings.globalize_path("user://s83_short")
	DirAccess.make_dir_recursive_absolute(tmp3)
	var victim := ""
	for f in DirAccess.get_files_at(src):
		if f.ends_with(".SCN") and victim == "":
			victim = f
			var fa := FileAccess.open(tmp3.path_join(f), FileAccess.WRITE)
			fa.store_string("short")
			fa.close()
		elif not FileAccess.file_exists(tmp3.path_join(f)):
			OS.execute("ln", ["-s", src.path_join(f), tmp3.path_join(f)])
	var rm4 := TinselResourceManager.new()
	check(rm4.initialize(tmp3), "folder with a damaged scene opens")
	var r4 := TinselGameCheck.inspect(rm4)
	check(not r4.ok() and r4.text().to_lower().contains(victim.to_lower()), "a wrong-sized file is named (%s): %s" % [victim, r4.text().replace("\n", " / ")])

	# the normal start
	var req := TinselSession.find_start_request(rm)
	check(not req.is_empty() and rm.handles.get_entry(TinselHandleTable.handle_index(req["scene"])).name.to_upper() == "PSYGNOSI.SCN", "DW.SCN's first NEWSCENE is PSYGNOSI.SCN")
	var s := TinselSession.new()
	s.start_game(rm)
	check(s.runtime.host.scene_label.to_upper() == "PSYGNOSI.SCN", "start_game begins in PSYGNOSI: " + s.runtime.host.scene_label)
	for d in [tmp, tmp2, tmp3]:
		OS.execute("rm", ["-rf", d])
	print("step83: %d checks, %d failed" % [checks, fails])
	quit(1 if fails > 0 else 0)
