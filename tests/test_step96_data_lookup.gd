extends SceneTree
# Game files are found in <exe>/data/DISCWLD, straight in <exe>/data, and <exe>/DISCWLD.
func _init() -> void:
	var fails := 0
	for c in [["/tmp/lay/a/data/DISCWLD"], ["/tmp/lay/b/data"], ["/tmp/lay/c/DISCWLD"]]:
		var d := TinselDataDirectory.new()
		var ok := d.open(c[0])
		print("%s -> %s" % [c[0], ok])
		if not ok: fails += 1
	# Linux: folder names are matched ignoring letter case ("Data/discwld")
	var base := ProjectSettings.globalize_path("user://t96")
	OS.execute("rm", ["-rf", base])
	DirAccess.make_dir_recursive_absolute(base + "/Data/discwld")
	DirAccess.copy_absolute("res://data/DISCWLD/INDEX", base + "/Data/discwld/index")
	var ci := TinselDataDirectory._ci_join(base, ["data", "DISCWLD"])
	var dci := TinselDataDirectory.new()
	print("case-insensitive -> ", ci)
	if not (ci == base + "/Data/discwld" and dci.open(ci)): fails += 1; print("case-insensitive folder lookup failed")
	if TinselDataDirectory._ci_join(base, ["nothere"]) != base + "/nothere": fails += 1; print("missing name must be kept")
	OS.execute("rm", ["-rf", base])
	# the Windows MIDI probe compiles with or without the native library: without it "no_extension"; with it on Linux there are simply no devices
	var st: String = TinselWindowsMidiSynth.create()["state"]
	var has_lib := ClassDB.class_exists("TinselWindowsMidiDevice")
	if (not has_lib and (st != "no_extension" or TinselWindowsMidiSynth.output_devices() != [])) or (has_lib and OS.get_name() == "Linux" and (st != "no_device" or TinselWindowsMidiSynth.output_devices() != [])):
		fails += 1; print("windows midi probe: lib=%s state=%s" % [has_lib, st])
	var order := TinselDataDirectory.candidate_paths()
	var i_dd := -1; var i_d := -1; var i_exe := -1
	var ed := OS.get_executable_path().get_base_dir()
	for i in order.size():
		if order[i] == ed.path_join("data").path_join("DISCWLD"): i_dd = i
		if order[i] == ed.path_join("data"): i_d = i
		if order[i] == ed: i_exe = i
	if not (i_dd >= 0 and i_dd < i_d and i_d < i_exe): fails += 1; print("order wrong")
	print("TEST S96 ", "OK" if fails == 0 else "FAILED")
	quit(fails)
