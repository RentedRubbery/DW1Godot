class_name TinselAchievements
extends RefCounted

## Recomp Achievements (RecompLauncher): the game fires named events; the list the launcher hosts maps each name to an achievement.
## Started without the launcher the library does nothing, and without the native library (an old build) this class only keeps a log.
## Event names are listed in achievements/dw1godot-achievements.json (the "event" of each entry); keep the two in step.

const GAME_ID := "dw1godot"

## Event names. One per achievement.
const E_ACT1 := "act1_complete"
const E_ACT2 := "act2_complete"
const E_ACT3 := "act3_complete"
const E_GAME := "game_complete"
const E_TOYS := "toys_collected"
const E_TIME_RIFT := "time_rift"
const E_NO_MIRROR := "tower_without_mirror"
const E_SWEAR := "swear_egg"
const E_ANNOYED := "rincewind_annoyed"
const E_DRAGON := "swamp_dragon_explodes"
const E_WINE := "wine_gulp"
const E_BANANA := "librarian_banana"
const E_HERO := "hero_calculator_best"
const E_SPOONS := "hideout_password"
const E_SCREENSAVER := "rincewind_finds_you"
const E_LUGGAGE := "luggage_wine"
const E_EGG := "donkey_egg"
const E_STRANGE := "strange_man"
const E_TOMATO := "tax_collector_tomato2"
const E_FOOL := "fool_stretched"

## Globals of the game's scripts (checked against the p-code in the disassembly notes).
const G_ACT := 281 ## 0 at the title, 1 from the start (DW.SCN), 2/3/4 at the act cards, 5 at SUNSET
const G_DRAGON := 145 ## 0 -> 1 when the swamp dragon carcass explodes (DINING)
const G_TOMATO := 339 ## 0 -> 120 first tomato at the tax collector (SQUARE); 115 after the worm; 115 -> 120 the second throw
const G_CALC_DONE := 96 ## the hero calculator: 1 while the guard reads the result
const G_CALC_SUM := 94 ## the sum of the picks: 1000 = "a million to one" (only the six story picks make exactly that)
const G_CALC_SIX := [86, 87, 88, 91, 92, 93] ## talisman, moustache, tattoo, spell, camouflage, sword
const G_CALC_OTHERS := [89, 90] ## the mask and the posing pouch (not story picks)

const TEXT_ANNOYED := 3646 ## Rincewind takes the cursor away
const TEXT_SPOONS := 3239 ## On "Simon Says" and Rince is in the altar
const TEXT_STRANGE := 3383 ## the Strange Man (Redmond Herring) line the achievement waits for
const OBJ_WINE := 311
const OBJ_BANANA := 190
const FILM_BARREL_GULP := 553685036 ## CELLAR: tag 13 used with an empty hand
const FILM_EGG_DONKEY := 402969808 ## SQUARE3: egg thrown at the stocks
const FILM_FOOL_RACK := 830707860 ## DUNGEON: the crank used on the left rack (tag 4), where the Fool is

const OBJ_DINOSAUR := 219
const OBJ_DONKEY := 221
const OBJ_MIRROR := 263
const OBJ_DRAGON_BREATH := 224

static var device: Object = null ## the native TinselAchievementsDevice, when the library has it (one per run: the library is process-wide)
var fired: Array = [] ## names sent this run, for the log and the tests
var _sent := {} ## name -> true: each is sent once per run
static var _queue: Array = [] ## events raised from static code (scripts we invented); sent on the next update

var _session_id := 0
var _scene := ""
var _prev_scene := ""
var _credits_seen := false
var _ever_breath := false
var _toys_at_load := false ## a save that already holds both toys does not hand the achievement out
var _g := {} ## global number -> its value at the last look

func start() -> void:
	if device == null and ClassDB.class_exists("TinselAchievementsDevice"):
		device = ClassDB.instantiate("TinselAchievementsDevice")
		device.call("start", GAME_ID, TinselBuild.VERSION)

static func shutdown() -> void:
	if device != null:
		device.call("shutdown")
		device = null

## An achievement was earned just now.
func fire(event_name: String) -> void:
	if _sent.has(event_name):
		return
	_sent[event_name] = true
	fired.append(event_name)
	if device != null:
		device.call("event", event_name)

## A save already has it: kept, but never counts as Ranked.
func fire_earlier(event_name: String) -> void:
	if _sent.has(event_name):
		return
	_sent[event_name] = true
	fired.append(event_name + " (earlier)")
	if device != null:
		device.call("event_earlier", event_name)

## From static code.
static func queue(event_name: String) -> void:
	_queue.append(event_name)

## From the game's library calls (scene_host.call_library): the moments that only a script can tell.
static func on_library(host: TinselSceneHost, lib_name: String, args: PackedInt32Array) -> void:
	if args.is_empty() or host == null or host.info == null:
		return
	var scene := host.info.name.to_upper().trim_suffix(".SCN")
	match lib_name:
		"TALK", "TALKAT", "TALKATS":
			if args.has(TEXT_ANNOYED):
				queue(E_ANNOYED)
			elif args.has(TEXT_SPOONS) and scene == "PASTHIDE":
				queue(E_SPOONS)
			elif args.has(TEXT_STRANGE):
				queue(E_STRANGE)
		"PLAY":
			if args[0] == FILM_BARREL_GULP and scene == "CELLAR":
				queue(E_WINE)
			elif args[0] == FILM_EGG_DONKEY and scene == "SQUARE3":
				queue(E_EGG)
			elif args[0] == FILM_FOOL_RACK and scene == "DUNGEON":
				queue(E_FOOL)
		"DELINV":
			if args[0] == OBJ_WINE and scene == "MINE":
				queue(E_LUGGAGE)
			elif args[0] == OBJ_BANANA and scene == "LIBRARY":
				# The banana is wanted in two places in the story; any other time it is "for no real reason".
				var gl := host.globals
				var wanted := (gl.size() > 265 and gl[126] == 145) or (gl.size() > 265 and gl[127] == 145 and gl[265] == 0)
				if not wanted:
					queue(E_BANANA)

## Call once per game tick, after session.tick().
func update(session: TinselSession) -> void:
	if device != null:
		device.call("frame")
	for q in _queue:
		fire(String(q))
	_queue.clear()
	if session == null or session.runtime == null or session.runtime.info == null:
		return
	var scene := session.runtime.info.name.to_upper().trim_suffix(".SCN")
	var sid := session.get_instance_id()
	var gl := session.runtime.host.globals
	if sid != _session_id:
		# A new run or a loaded game: nothing is handed out for what the save already has (it has to be earned in play); the launcher is told a save was loaded.
		_session_id = sid
		_scene = scene
		_prev_scene = ""
		_credits_seen = session.credits != null
		if device != null:
			device.call("save_loaded")
		_remember(gl)
		_toys_at_load = _has_both_toys(session)
		_check_state(session, true)
		return
	if scene != _scene:
		_prev_scene = _scene
		_scene = scene
		if not session.in_hopper(): # the debug scene hopper must not hand out achievements
			_arrived(session, scene)
	if session.credits != null and not _credits_seen:
		_credits_seen = true
		if not session.in_hopper():
			fire(E_GAME)
	if not session.in_hopper():
		_globals_changed(gl)
	_remember(gl)
	_check_state(session, false)

func _gv(n: int) -> int:
	return int(_g.get(n, 0))

func _remember(gl: PackedInt32Array) -> void:
	for n in [G_ACT, G_DRAGON, G_TOMATO, G_CALC_DONE, G_CALC_SUM] + G_CALC_SIX + G_CALC_OTHERS:
		_g[n] = gl[n] if n < gl.size() else 0

## The act counter went from `from` to `to`: 2 = Act I done, 3 = Act II done, 4 = Act III done, 5 = the end.
func _acts(from: int, to: int, earlier: bool) -> void:
	var names := {2: E_ACT1, 3: E_ACT2, 4: E_ACT3, 5: E_GAME}
	for k in range(from + 1, to + 1):
		if names.has(k):
			if earlier:
				fire_earlier(names[k])
			else:
				fire(names[k])

func _globals_changed(gl: PackedInt32Array) -> void:
	var act := gl[G_ACT] if G_ACT < gl.size() else 0
	if act > _gv(G_ACT):
		_acts(_gv(G_ACT), act, false)
	if G_DRAGON < gl.size() and _gv(G_DRAGON) == 0 and gl[G_DRAGON] == 1:
		fire(E_DRAGON)
	# The second tomato at the tax collector: Act I; the worm resets the global to 115, and the next throw sets 120 again.
	if G_TOMATO < gl.size() and _gv(G_TOMATO) == 115 and gl[G_TOMATO] == 120 and act == 1:
		fire(E_TOMATO)
	# The hero calculator: the result is being read out (96 = 1) and the sum is exactly the six story picks.
	if G_CALC_DONE < gl.size() and _gv(G_CALC_DONE) == 0 and gl[G_CALC_DONE] == 1 and gl[G_CALC_SUM] == 1000:
		var ok := true
		for n in G_CALC_SIX:
			ok = ok and gl[n] == 1
		for n in G_CALC_OTHERS:
			ok = ok and gl[n] == 0
		if ok:
			fire(E_HERO)

func _arrived(session: TinselSession, scene: String) -> void:
	match scene:
		"SPACE":
			if _prev_scene == "LSPACE":
				fire(E_TIME_RIFT)
		"CLOSEUP":
			fire(E_SCREENSAVER) # only the idle screen (DW.SCN) sends the player there; the scene menu that also does is not in the game
		"SPIRE":
			# Act I only, before Dragon Breath, and no mirror on Rincewind.
			var gl := session.runtime.host.globals
			if gl.size() > G_ACT and gl[G_ACT] == 1 and not _ever_breath and not _has(session, OBJ_MIRROR):
				fire(E_NO_MIRROR)

func _has(session: TinselSession, id: int) -> bool:
	var h := session.runtime.host
	return h.held_object == id or h.inventory[1].has(id) or h.inventory[2].has(id) or h.inventory[3].has(id)

func _check_state(session: TinselSession, earlier: bool) -> void:
	if _has(session, OBJ_DRAGON_BREATH):
		_ever_breath = true
	if not earlier and not _toys_at_load and _has_both_toys(session):
		fire(E_TOYS)

func _has_both_toys(session: TinselSession) -> bool:
	return _has(session, OBJ_DINOSAUR) and _has(session, OBJ_DONKEY)
