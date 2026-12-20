class_name TinselGlobalNotes
extends RefCounted

## Optional user-supplied notes about each global ("globals_notes.csv": columns global, description[, notes]),
## looked up next to the game data. They are the user's own research and are never shipped with the project.

var description: Dictionary = {} ## int -> String
var source_path: String = ""

static func load_csv(path: String) -> TinselGlobalNotes:
	var n := TinselGlobalNotes.new()
	if not FileAccess.file_exists(path):
		return n
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return n
	n.source_path = path
	f.get_csv_line() # header
	while not f.eof_reached():
		var row := f.get_csv_line()
		if row.size() >= 2 and row[0].strip_edges().is_valid_int():
			var text := row[1].strip_edges()
			if text != "":
				n.description[int(row[0].strip_edges())] = text
	return n

## Looks in each folder for globals_notes.csv; returns the first that exists (or an empty set of notes).
static func find(folders: Array) -> TinselGlobalNotes:
	for d in folders:
		var p: String = str(d).path_join("globals_notes.csv")
		if FileAccess.file_exists(p):
			return load_csv(p)
	return TinselGlobalNotes.new()

func text_of(n: int) -> String:
	return description.get(n, "")
