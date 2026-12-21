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
const E_COOK := "cook_tomato"
const E_BASKET := "egg_tomato_banana"
const E_MATCH_OLD := "old_timer_matched"
const E_AMAZON := "amazon_custard"
const E_WELL := "pouch_well"
const E_FOOL := "fool_stretched"

## Globals of the game's scripts (checked against the p-code in the disassembly notes).
const G_ACT := 281 ## 0 at the title, 1 from the start (DW.SCN), 2/3/4 at the act cards, 5 at SUNSET
const G_DRAGON := 145 ## 0 -> 1 when the swamp dragon carcass explodes (DINING)
const G_MATCH_OLD := 137 ## the old timers' state: SQUARE/SQUARE2/SQUARE3 set 140 the moment the Matches are used on them (121 or 425 before, 425 after)
const G_TOMATO := 339 ## 0 -> 120 first tomato at the tax collector (SQUARE); 115 after the worm; 115 -> 120 the second throw
const G_CALC_DONE := 96 ## the hero calculator: 1 while the guard reads the result
const G_CALC_SUM := 94 ## the sum of the picks: 1000 = "a million to one" (only the six story picks make exactly that)
const G_CALC_SIX := [86, 87, 88, 91, 92, 93] ## talisman, moustache, tattoo, spell, camouflage, sword
const G_CALC_OTHERS := [89, 90] ## the mask and the posing pouch (not story picks)

const TEXT_AMAZON := 5457 ## SQUARE: the Amazon Warrior's line after the custard tart ("He may beat me in combat anytime."): the achievement follows its end
const FILM_WELL := 0x2D01CA18 ## LWOOD: the wish at the wishing well starts
const TEXT_HERO_END := 5721 ## CITYGATE: the guard's "But then again it may just work!"
const TEXT_DEATH_BUGGER := 3471 ## ENDGAME: Death's "oh, bugger" - the dragon is done for, the win
const TEXT_ANNOYED := 3646 ## Rincewind takes the cursor away
const TEXT_SPOONS := 3239 ## "It's blah blah blah spoons blah blah blah swordfish..."
const TEXT_STRANGE := 3383 ## the Strange Man (Redmond Herring) line the achievement waits for
const OBJ_TOMATO := 314
const OBJ_EGG := 226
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
static var hero_line_called := false
static var amazon_line_called := false
static var _queue: Array = [] ## events raised from static code (scripts we invented); sent on the next update

var _session_id := 0
var _scene := ""
var _prev_scene := ""
var _credits_seen := false
var _ever_breath := false
var _amz_state := 0 ## 0 = none, 1 = the Amazon's line has been called, 2 = it is on screen
var _amz_wait := 0
var _hero_armed := false ## the calculator has read out exactly the six story picks
var _hero_state := 0 ## 0 = none, 1 = the guard's last line has been called, 2 = it is on screen
var _hero_wait := 0
var _toys_at_load := false
var _basket_at_load := false ## a save that already holds both toys does not hand the achievement out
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
			if args.has(TEXT_HERO_END) and scene == "CITYGATE":
				hero_line_called = true
			if args.has(TEXT_DEATH_BUGGER) and scene == "ENDGAME":
				queue(E_GAME)
			if args.has(TEXT_AMAZON) and scene.begins_with("SQUARE"):
				amazon_line_called = true
			if args.has(TEXT_ANNOYED):
				queue(E_ANNOYED)
			elif args.has(TEXT_SPOONS) and scene == "PASTHIDE":
				queue(E_SPOONS)
			elif args.has(TEXT_STRANGE):
				queue(E_STRANGE)
		"PLAY":
			if args[0] == FILM_WELL:
				queue(E_WELL)
			elif args[0] == FILM_BARREL_GULP and scene == "CELLAR":
				queue(E_WINE)
			elif args[0] == FILM_EGG_DONKEY and scene == "SQUARE3":
				queue(E_EGG)
			elif args[0] == FILM_FOOL_RACK and scene == "DUNGEON":
				queue(E_FOOL)
		"DELINV":
			if args[0] == OBJ_WINE and scene == "MINE":
				queue(E_LUGGAGE)
			elif args[0] == OBJ_TOMATO and scene == "SQUARE2":
				queue(E_COOK) # the throw at the man in the stocks has finished (SQUARE2's only DELINV of the tomato)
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
		_amz_state = 0
		amazon_line_called = false
		_scene = scene
		_prev_scene = ""
		_credits_seen = session.credits != null
		if device != null:
			device.call("save_loaded")
		_remember(gl)
		_toys_at_load = _has_both_toys(session)
		_basket_at_load = _has(session, OBJ_EGG) and _has(session, OBJ_TOMATO) and _has(session, OBJ_BANANA)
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
		_hero_line(session)
		_amazon_line(session)
	_remember(gl)
	_check_state(session, false)

## "But then again it may just work!" is the guard's last line: the achievement comes once he has finished saying it.
func _hero_line(session: TinselSession) -> void:
	if hero_line_called:
		hero_line_called = false
		if _hero_armed:
			_hero_state = 1
			_hero_wait = 0
	if _hero_state == 0:
		return
	_hero_wait += 1
	var speaking := false
	for t in session.runtime.host.text_items:
		if t.kind == "talk":
			speaking = true
	if _hero_state == 1 and speaking:
		_hero_state = 2
	elif (_hero_state == 2 and not speaking) or _hero_wait > 900:
		_hero_state = 0
		_hero_armed = false
		fire(E_HERO)

## The Amazon Warrior's line is the end of the custard tart scene: the achievement comes once she has finished saying it.
func _amazon_line(session: TinselSession) -> void:
	if amazon_line_called:
		amazon_line_called = false
		_amz_state = 1
		_amz_wait = 0
	if _amz_state == 0:
		return
	_amz_wait += 1
	var speaking := false
	for t in session.runtime.host.text_items:
		if t.kind == "talk":
			speaking = true
	if _amz_state == 1 and speaking:
		_amz_state = 2
	elif (_amz_state == 2 and not speaking) or _amz_wait > 900:
		_amz_state = 0
		fire(E_AMAZON)

func _gv(n: int) -> int:
	return int(_g.get(n, 0))

func _remember(gl: PackedInt32Array) -> void:
	for n in [G_ACT, G_DRAGON, G_MATCH_OLD, G_TOMATO, G_CALC_DONE, G_CALC_SUM] + G_CALC_SIX + G_CALC_OTHERS:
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
	# The Matches on the old timers: 140 is only ever stored by that handler (121 -> 140 the first time, 425 -> 140 after that).
	if G_MATCH_OLD < gl.size() and _gv(G_MATCH_OLD) != 140 and gl[G_MATCH_OLD] == 140:
		fire(E_MATCH_OLD)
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
		_hero_armed = ok # fired once the guard has finished his last line (see update)

func _arrived(session: TinselSession, scene: String) -> void:
	match scene:
		"SPACE":
			if _prev_scene == "LSPACE":
				fire(E_TIME_RIFT)
		"CLOSEUP":
			fire(E_SCREENSAVER) # only the idle screen (DW.SCN) sends the player there; the scene menu that also does is not in the game
		"SPIRE":
			# Act I only: the mirror is in the Luggage (so Rincewind goes up without it), and neither Rincewind nor the Luggage
			# has Dragon Breath. A mirror that no longer exists (used up) or one that Rincewind carries is not it.
			var gl := session.runtime.host.globals
			var h := session.runtime.host
			var rincewind_has: bool = h.held_object == OBJ_MIRROR or h.inventory[2].has(OBJ_MIRROR)
			if gl.size() > G_ACT and gl[G_ACT] == 1 and not _ever_breath and not _has(session, OBJ_DRAGON_BREATH) and h.inventory[1].has(OBJ_MIRROR) and not rincewind_has:
				fire(E_NO_MIRROR)

func _has(session: TinselSession, id: int) -> bool:
	var h := session.runtime.host
	return h.held_object == id or h.inventory[1].has(id) or h.inventory[2].has(id) or h.inventory[3].has(id)

func _check_state(session: TinselSession, earlier: bool) -> void:
	if _has(session, OBJ_DRAGON_BREATH):
		_ever_breath = true
	if not earlier and not _toys_at_load and _has_both_toys(session):
		fire(E_TOYS)
	if not earlier and _has(session, OBJ_EGG) and _has(session, OBJ_TOMATO) and _has(session, OBJ_BANANA) and not _basket_at_load:
		fire(E_BASKET)

func _has_both_toys(session: TinselSession) -> bool:
	return _has(session, OBJ_DINOSAUR) and _has(session, OBJ_DONKEY)
