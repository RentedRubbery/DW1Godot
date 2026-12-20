class_name TinselGameSettings
extends RefCounted

## Choices that are about playing, not about sound or picture. Kept in game.cfg [game] (in data/user).

var autosave := true ## save automatically when the player arrives somewhere new (the Subtitles page has the switch)

static func cfg_path() -> String:
	return TinselPaths.config("game.cfg")

func load_saved(path: String = "") -> void:
	if path == "":
		path = cfg_path()
	var c := ConfigFile.new()
	if c.load(path) != OK:
		return
	autosave = bool(c.get_value("game", "autosave", true))

func save(path: String = "") -> void:
	if path == "":
		path = cfg_path()
	var c := ConfigFile.new()
	c.load(path)
	c.set_value("game", "autosave", autosave)
	c.save(path)

func toggle_autosave() -> void:
	autosave = not autosave
	save()
