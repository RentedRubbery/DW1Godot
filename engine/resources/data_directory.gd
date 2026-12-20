class_name TinselDataDirectory
extends RefCounted

## A folder holding the original game files, with case-insensitive lookup.
##
## INDEX stores lowercase names ("dw.scn") while the files on disk are
## uppercase ("DW.SCN"). The original ran on case-insensitive DOS/Windows
## file systems, so lookups here ignore case on every platform.

var root: String = ""

var _files: Dictionary = {} ## lowercase name -> actual file name

## Opens a folder. Succeeds only if it contains an INDEX file.
func open(path: String) -> bool:
	root = ""
	_files.clear()
	if path == "" or not DirAccess.dir_exists_absolute(path):
		return false
	for file_name in DirAccess.get_files_at(path):
		_files[file_name.to_lower()] = file_name
	if not _files.has("index"):
		_files.clear()
		return false
	root = path
	return true

func has_file(file_name: String) -> bool:
	return _files.has(file_name.to_lower())

## Full path of a file by case-insensitive name, or "" if absent.
func resolve(file_name: String) -> String:
	var actual: String = _files.get(file_name.to_lower(), "")
	if actual == "":
		return ""
	return root.path_join(actual)

## Places to look, in priority order, so that double-clicking the exe works
## when the game folder sits next to it.
static func candidate_paths() -> PackedStringArray:
	var out := PackedStringArray()
	for arg in OS.get_cmdline_user_args() + OS.get_cmdline_args():
		if arg.begins_with("--data="):
			_add_with_disc_folder(out, arg.substr(7))
	var from_env := OS.get_environment("TINSEL_DATA")
	if from_env != "":
		_add_with_disc_folder(out, from_env)
	var exe_dir := OS.get_executable_path().get_base_dir()
	out.append(_ci_join(exe_dir, ["DISCWLD"]))
	out.append(_ci_join(exe_dir, ["data", "DISCWLD"]))
	out.append(_ci_join(exe_dir, ["data"])) ## game files dropped straight into data/
	out.append(exe_dir)
	var res := ProjectSettings.globalize_path("res://")
	out.append(_ci_join(res, ["data", "DISCWLD"])) ## editor/dev convenience
	out.append(_ci_join(res, ["data"]))
	return out

## A folder the player points at, and the DISCWLD folder inside it: a launcher hands over whichever folder the player picked,
## the one holding INDEX or the disc's folder that contains DISCWLD.
static func _add_with_disc_folder(out: PackedStringArray, path: String) -> void:
	out.append(path)
	out.append(_ci_join(path, ["DISCWLD"]))

## `base` + the folders in `parts`, each matched ignoring letter case when the exact name is not there (Linux file systems care about
## case: a copy of the game saved as "discwld" or "Data" must still be found). Names that do not exist are kept as written.
static func _ci_join(base: String, parts: Array) -> String:
	var cur := base
	for part in parts:
		if not DirAccess.dir_exists_absolute(cur): # nothing to look through
			cur = cur.path_join(part)
			continue
		var exact: String = cur.path_join(part)
		if DirAccess.dir_exists_absolute(exact):
			cur = exact
			continue
		var found := ""
		for d in DirAccess.get_directories_at(cur):
			if d.to_lower() == String(part).to_lower():
				found = d
				break
		cur = cur.path_join(found if found != "" else part)
	return cur

## Returns the first candidate folder that contains an INDEX file, or "".
static func locate() -> String:
	for path in candidate_paths():
		var dir := TinselDataDirectory.new()
		if dir.open(path):
			return path
	return ""
