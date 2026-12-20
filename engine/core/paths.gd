class_name TinselPaths
extends RefCounted

## Where the game keeps what the player makes: settings and saves.
##
##   <game folder>/data/user   settings (display.cfg, controls.cfg, audio.cfg, hints.cfg)
##   <game folder>/data/save   saved games (one .json file each)
##
## "Game folder" is the folder holding the exe (or the project folder when run from the editor), so the whole game, its settings and its
## saves live in one folder, and deleting that folder removes everything. If that folder cannot be written to (for example the game was
## unzipped under Program Files) the same two folders are made under Documents/DW1Godot instead, and as a last resort in Godot's own
## user data folder. The choice is made once per run and is shown by describe().

const FOLDER := "DW1Godot"
const OLD_PROJECT_NAME := "Tinsel Godot" ## what Godot's user:// folder was called before the game was named
const CONFIG_FILES := ["display.cfg", "controls.cfg", "audio.cfg", "hints.cfg"]
const MARKER := ".migrated"

static var root_override := "" ## tests: use this folder in place of <game folder>/data
static var fallback_note := ""
static var _user := ""
static var _save := ""

static func app_dir() -> String:
	if OS.has_feature("editor"):
		return ProjectSettings.globalize_path("res://").trim_suffix("/")
	return OS.get_executable_path().get_base_dir()

## RecompLauncher starts the game with this set to the game's own data folder. Everything the game writes goes under it then.
const LAUNCHER_ENV := "RECOMPLAUNCHER_DATA"

static func launcher_data() -> String:
	return OS.get_environment(LAUNCHER_ENV).strip_edges()

static func data_root() -> String:
	if root_override != "":
		return root_override
	if launcher_data() != "":
		return launcher_data()
	if _running_a_script():
		return OS.get_user_data_dir().path_join("test_data") # a test run (godot -s) must never touch the real settings and saves
	return app_dir().path_join("data")

static func _running_a_script() -> bool:
	var a := OS.get_cmdline_args()
	return a.has("-s") or a.has("--script")

static func user_dir() -> String:
	if _user == "":
		_user = _pick("user")
	return _user

static func save_dir() -> String:
	if _save == "":
		_save = _pick("save")
	return _save

## Full path of a settings file.
static func config(file_name: String) -> String:
	return user_dir().path_join(file_name)

## Forget the choice (tests change root_override, then call this).
static func reset() -> void:
	_user = ""
	_save = ""
	fallback_note = ""

static func describe() -> String:
	return "settings: %s   saves: %s%s" % [user_dir(), save_dir(), ("   (" + fallback_note + ")") if fallback_note != "" else ""]

static func _pick(kind: String) -> String:
	var tries: Array = [data_root().path_join(kind)]
	if root_override == "" and launcher_data() == "": # under the launcher nothing is written outside its data folder
		var docs := OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)
		if docs != "":
			tries.append(docs.path_join(FOLDER).path_join(kind))
		tries.append(OS.get_user_data_dir().path_join(kind))
	for i in tries.size():
		if _writable(tries[i]):
			if i > 0:
				fallback_note = "the game folder is read-only, so %s go to %s" % [kind, tries[i]]
			return tries[i]
	return tries[0]

static func _writable(dir: String) -> bool:
	DirAccess.make_dir_recursive_absolute(dir)
	if not DirAccess.dir_exists_absolute(dir):
		return false
	var probe := dir.path_join(".write_test")
	var f := FileAccess.open(probe, FileAccess.WRITE)
	if f == null:
		return false
	f.close()
	DirAccess.remove_absolute(probe)
	return true

## Once: bring settings and saves from the earlier place (Godot's user:// folder, under either project name) into the new folders.
## Copies only; nothing is moved or deleted, and a file that already exists is never overwritten. Returns a line for the log ("" = nothing).
static func migrate_old(old_roots: Array = []) -> String:
	if launcher_data() != "":
		return "" # a launcher install starts fresh: there is no earlier place to bring files from
	var marker := user_dir().path_join(MARKER)
	if FileAccess.file_exists(marker):
		return ""
	if old_roots.is_empty():
		var cur := OS.get_user_data_dir()
		old_roots = [cur, cur.get_base_dir().path_join(OLD_PROJECT_NAME)]
	var copied := 0
	for o in old_roots:
		var root := String(o)
		if root == user_dir() or root == save_dir():
			continue
		for fn in CONFIG_FILES:
			copied += _copy_new(root.path_join(fn), user_dir().path_join(fn))
		var sd := DirAccess.open(root.path_join("saves"))
		if sd != null:
			for fn in sd.get_files():
				if fn.ends_with(".json"):
					copied += _copy_new(root.path_join("saves").path_join(fn), save_dir().path_join(fn))
	var m := FileAccess.open(marker, FileAccess.WRITE)
	if m != null:
		m.store_string("earlier settings and saves were copied here once; delete this file to allow it again")
	return "copied %d files from the earlier settings and saves" % copied if copied > 0 else ""

static func _copy_new(from: String, to: String) -> int:
	if not FileAccess.file_exists(from) or FileAccess.file_exists(to):
		return 0
	return 1 if DirAccess.copy_absolute(from, to) == OK else 0
