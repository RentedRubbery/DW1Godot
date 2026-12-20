extends SceneTree
## RecompLauncher support: the data folder it passes, the --data= folder it hands over, and recomplauncher.json itself.
var ok := 0
var bad := 0
func check(c: bool, m: String) -> void:
	if c: ok += 1
	else:
		bad += 1
		print("FAIL: ", m)
func _init() -> void:
	# Without the launcher nothing changes.
	check(TinselPaths.launcher_data() == "" or OS.get_environment("RECOMPLAUNCHER_DATA") != "", "no launcher data without the env")
	if OS.get_environment("RECOMPLAUNCHER_DATA") == "":
		TinselPaths.reset()
		check(TinselPaths.data_root().ends_with("test_data"), "a test run keeps to its own folder: " + TinselPaths.data_root())
	else:
		var d := OS.get_environment("RECOMPLAUNCHER_DATA")
		TinselPaths.reset()
		check(TinselPaths.data_root() == d, "data root is the launcher's folder")
		check(TinselPaths.save_dir() == d.path_join("save"), "saves under it: " + TinselPaths.save_dir())
		check(TinselPaths.user_dir() == d.path_join("user"), "settings under it: " + TinselPaths.user_dir())
		check(TinselPaths.migrate_old() == "", "no migration under the launcher")
	# The json.
	var f := FileAccess.open("res://recomplauncher.json", FileAccess.READ)
	check(f != null, "recomplauncher.json exists")
	if f:
		var j: Variant = JSON.parse_string(f.get_as_text())
		check(j is Dictionary, "json parses")
		if j is Dictionary:
			check(j.get("format") == 1, "format 1")
			check(j.get("repo") == "RentedRubbery/DW1Godot", "repo")
			check(j["start"]["program"].has("DW1Godot.exe") and j["start"]["program"].has("DW1Godot.x86_64"), "both programs")
			check(str(j["start"]["args"]).contains("--data={input:game}"), "game folder passed")
			check(j["saves"] == ["{data}/save"], "saves")
	check(TinselAdditions.extra_text(5971) == "Press Any Key for Menu.", "title text says any key")
	print("launcher test: ", ok, " ok, ", bad, " failed")
	quit(1 if bad > 0 else 0)
