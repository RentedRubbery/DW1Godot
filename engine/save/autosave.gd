class_name TinselAutosave
extends RefCounted

## Addition 23: the game saves itself when the player arrives somewhere new, into one slot ("autosave") that is written again each time.
## Manual saves are never touched. The Load list shows the autosave; the Save list does not (it cannot be saved over by hand).
##
## When (see EVERY): on ARRIVING in a scene (never on leaving it): a short while after it starts (SETTLE_TICKS, so the picture has settled) and as soon as saving is possible there
## (TinselQuickSave.refusal is "": not in a cutscene, not talking, not fading). A scene that never allows it is skipped after
## GIVE_UP_TICKS. Never in the title, the opening sequence or the credits, and not while the debug scene hopper is in use.

## It does not save at every arrival: at every EVERY-th arrival in a scene that can be saved in (so a quick walk through the doorway scenes does
## not count), and always at the first such arrival after an act's title card (ACT1..ACT4), which is the start of that act.
const EVERY := 3
const ACT_SCENES := ["ACT1", "ACT2", "ACT3", "ACT4"]
const SETTLE_TICKS := 36 ## 1.5 s at 24 ticks a second
const GIVE_UP_TICKS := 2400
## Scenes that are never autosaved: the front end and credits, short in-between scenes (PUB is only a doorway to BAR and the map), and the
## cutscenes. Coming BACK from a cutscene into a gameplay scene is an arrival like any other and is saved.
const SKIP_SCENES := ["TITLE", "DW", "PSYGNOSI", "TWG", "PERFECT1", "CREDITS", "ENDGAME", "SCENEMEN", "PUB", "LIGHTNIN", "CLEAVAGE", "GODS"]
## Scenes entered without a save, from the list of place names (marked XXX): act title screens, map and book close-ups, the monks' scenes,
## the space and turtle scenes and other short or special scenes.
const SKIP_MORE := ["ACT1", "ACT2", "ACT3", "ACT4", "ALTAR", "BOOK", "BRETHREN", "CAMERA", "CLAWS1", "CLAWS2", "CLIMAX", "CLOSEUP", "CUSTARD", "DETECTOR", "DONKCART", "DRAGON", "HAT", "ISLAND", "LSPACE", "MAGBOOK", "MAMBO", "MINEENT", "MIRROR", "MISSILE", "MONK1", "MONK2", "MONK2B", "MONK3", "MONK4", "MONK5", "OBJECTS", "OVEREDGE", "PASTPUB", "PAVEMENT", "RETRO", "ROCKROLL", "SPACE", "SUNSET", "TURTLE", "TURTLE2"]
const SKIP_PREFIXES := ["INTRO", "CUT", "DEATH"] ## INTROARC.., CUTALLEY.., DEATHDUN..

## True for a scene that is never autosaved (`name` with or without ".SCN").
static func skips(name: String) -> bool:
	var n := name.to_upper().trim_suffix(".SCN")
	if SKIP_SCENES.has(n) or SKIP_MORE.has(n):
		return true
	for p in SKIP_PREFIXES:
		if n.begins_with(p):
			return true
	return false

var settings: TinselGameSettings
var last_note := ""
var saved_count := 0
var _session_id := 0
var _scene := ""
var _since := 0
var _due := false
var _arrivals := 0 ## saveable arrivals since the last autosave
var _act_start := false ## an act's title card has been seen and its first scene has not been saved yet

## Call once per game tick. True on the tick the save was written (the caller then shows the icon).
func update(session: TinselSession) -> bool:
	if session == null or session.runtime == null or session.runtime.info == null:
		return false
	var name := session.runtime.info.name.to_upper()
	var sid := session.get_instance_id()
	if sid != _session_id or name != _scene:
		# A game that has just been loaded (a new session) does not save over itself: only the scenes after it count.
		var loaded := sid != _session_id
		_session_id = sid
		_scene = name
		_since = 0
		_due = false
		if loaded: # a loaded game starts counting afresh
			_arrivals = 0
			_act_start = false
		elif ACT_SCENES.has(name.trim_suffix(".SCN")):
			_act_start = true
		elif not skips(name) and not session.in_hopper():
			_arrivals += 1
			_due = settings != null and settings.autosave and (_act_start or _arrivals >= EVERY)
		return false
	if not _due:
		return false
	_since += 1
	if _since > GIVE_UP_TICKS:
		_due = false
		return false
	if _since < SETTLE_TICKS or TinselQuickSave.refusal(session) != "":
		return false
	_due = false
	last_note = TinselQuickSave.save_auto(session)
	if last_note.begins_with("saved"):
		saved_count += 1
		_arrivals = 0
		_act_start = false
		return true
	return false
