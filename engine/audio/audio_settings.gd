class_name TinselAudioSettings
extends RefCounted

## The player's volume choices: music, sound effects, speech (the three the original
## game's options screen had; unverified against the DOS menu itself). Whole percents
## 0..100, kept in audio.cfg (in the game's data/user folder) [volume]. The audio node listens to `changed`.
## 100 % is the level the engine always used, so a fresh install sounds as before.

signal changed

static func cfg_path() -> String:
	return TinselPaths.config("audio.cfg")
const KEYS := ["music", "sfx", "speech"]

var music := 100
var sfx := 100
var speech := 100

func get_percent(key: String) -> int:
	match key:
		"music": return music
		"sfx": return sfx
		"speech": return speech
	return 100

func set_percent(key: String, value: int, remember: bool = true) -> void:
	value = clampi(value, 0, 100)
	if get_percent(key) == value:
		return
	match key:
		"music": music = value
		"sfx": sfx = value
		"speech": speech = value
		_: return
	changed.emit()
	if remember:
		save()

## 0.0 .. 1.0 amplitude for a key (linear).
func gain(key: String) -> float:
	return get_percent(key) / 100.0

func load_saved(path: String = "") -> void:
	if path == "":
		path = cfg_path()
	var c := ConfigFile.new()
	if c.load(path) != OK:
		return
	for k in KEYS:
		var v: Variant = c.get_value("volume", k, 100)
		if v is int or v is float:
			set_percent(k, int(v), false)

## Re-reads the file first so the driver choice stored beside it is never lost.
func save(path: String = "") -> void:
	if path == "":
		path = cfg_path()
	var c := ConfigFile.new()
	c.load(path)
	for k in KEYS:
		c.set_value("volume", k, get_percent(k))
	c.save(path)
