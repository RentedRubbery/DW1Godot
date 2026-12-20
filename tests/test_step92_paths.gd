extends SceneTree
## Where settings and saves live (TinselPaths): the data/user and data/save folders, the fallback, and the one-time copy from the old place.
var fails := 0
var checks := 0
func ck(c: bool, m: String) -> void:
	checks += 1
	if not c:
		fails += 1
		print("FAIL ", m)

func _write(p: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(p.get_base_dir())
	var f := FileAccess.open(p, FileAccess.WRITE)
	f.store_string(text)

func _initialize() -> void:
	var base := ProjectSettings.globalize_path("user://t92")
	OS.execute("rm", ["-rf", base])
	# a test run never uses the real folders
	TinselPaths.root_override = ""
	TinselPaths.reset()
	ck(TinselPaths.data_root().ends_with("test_data"), "run with -s: the test folder, not the game's: " + TinselPaths.data_root())
	# the layout
	TinselPaths.root_override = base + "/data"
	TinselPaths.reset()
	ck(TinselPaths.user_dir() == base + "/data/user" and DirAccess.dir_exists_absolute(base + "/data/user"), "data/user is made")
	ck(TinselPaths.save_dir() == base + "/data/save" and DirAccess.dir_exists_absolute(base + "/data/save"), "data/save is made")
	ck(TinselPaths.config("audio.cfg") == base + "/data/user/audio.cfg", "config path")
	ck(TinselQuickSave.dir() == base + "/data/save", "saves go to data/save")
	ck(TinselAudioSystem.cfg_path() == base + "/data/user/audio.cfg" and TinselDisplaySettings.cfg_path().ends_with("data/user/display.cfg"), "settings go to data/user")
	ck(TinselGamepad.cfg_path().ends_with("data/user/controls.cfg") and TinselHints.save_path().ends_with("data/user/hints.cfg"), "controls and hints too")
	ck(not FileAccess.file_exists(base + "/data/user/.write_test"), "the write probe is cleaned up")
	# a setting is written there and read back
	var d := TinselDisplaySettings.new()
	d.filter = "smooth"
	d.save()
	ck(FileAccess.file_exists(base + "/data/user/display.cfg"), "display.cfg written under data/user")
	var d2 := TinselDisplaySettings.new()
	d2.load_saved()
	ck(d2.filter == "smooth", "and read back")
	# migration
	var old := base + "/old_user"
	_write(old + "/display.cfg", "[display]\nfilter=\"whole\"\n")
	_write(old + "/audio.cfg", "[volume]\nmusic=40\n")
	_write(old + "/saves/aaa.json", "{\"version\":1}")
	_write(old + "/saves/bbb.json", "{\"version\":1}")
	_write(old + "/saves/notes.txt", "x")
	var msg := TinselPaths.migrate_old([old])
	ck(msg.begins_with("copied 3 files"), "copied audio.cfg and two saves, not the existing display.cfg: " + msg)
	ck(FileAccess.file_exists(base + "/data/save/aaa.json") and FileAccess.file_exists(base + "/data/save/bbb.json"), "saves copied")
	ck(not FileAccess.file_exists(base + "/data/save/notes.txt"), "only .json saves")
	ck(FileAccess.get_file_as_string(base + "/data/user/display.cfg").find("smooth") >= 0, "an existing file is never overwritten")
	ck(FileAccess.file_exists(old + "/saves/aaa.json"), "the old files are left alone")
	ck(TinselPaths.migrate_old([old]) == "", "second time: nothing (marker)")
	DirAccess.remove_absolute(base + "/data/save/aaa.json")
	TinselPaths.migrate_old([old])
	ck(not FileAccess.file_exists(base + "/data/save/aaa.json"), "a save the player deleted does not come back")
	# the real read-write path for saves still works
	ck(TinselQuickSave.list().size() == 1, "list sees the one save left: %d" % TinselQuickSave.list().size())
	# an unwritable root falls back to the path it was asked for (no crash)
	TinselPaths.root_override = "/proc/nope/data"
	TinselPaths.reset()
	ck(TinselPaths.user_dir() != "", "unwritable root: still returns a path")
	ck(TinselPaths.describe().find("settings:") == 0, "describe()")
	TinselPaths.root_override = ""
	TinselPaths.reset()
	OS.execute("rm", ["-rf", base])
	print("step92: %d checks, %d failed" % [checks, fails])
	quit(1 if fails > 0 else 0)
