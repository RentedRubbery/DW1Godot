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
var _act := 0 ## 1-4 once an act card has been seen this run; 0 = unknown (a loaded game)
var _credits_seen := false
var _ever_breath := false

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
	if sid != _session_id:
		# A new run or a loaded game: what is already true is reported as "earlier", and the launcher is told a save was loaded.
		_session_id = sid
		_scene = scene
		_prev_scene = ""
		_act = 0
		_credits_seen = session.credits != null
		if device != null:
			device.call("save_loaded")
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
	_check_state(session, false)

func _arrived(session: TinselSession, scene: String) -> void:
	match scene:
		"ACT2":
			_act = 2
			fire(E_ACT1)
		"ACT3":
			_act = 3
			fire(E_ACT2)
		"ACT4":
			_act = 4
			fire(E_ACT3)
		"ACT1":
			_act = 1
		"SPACE":
			if _prev_scene == "LSPACE":
				fire(E_TIME_RIFT)
		"SPIRE":
			# Act I only, before Dragon Breath, and no mirror on Rincewind. An unknown act (a loaded game) counts as Act I.
			if (_act == 0 or _act == 1) and not _ever_breath and not _has(session, OBJ_MIRROR):
				fire(E_NO_MIRROR)

func _has(session: TinselSession, id: int) -> bool:
	var h := session.runtime.host
	return h.held_object == id or h.inventory[1].has(id) or h.inventory[2].has(id) or h.inventory[3].has(id)

func _check_state(session: TinselSession, earlier: bool) -> void:
	if _has(session, OBJ_DRAGON_BREATH):
		_ever_breath = true
	if _has(session, OBJ_DINOSAUR) and _has(session, OBJ_DONKEY):
		if earlier:
			fire_earlier(E_TOYS)
		else:
			fire(E_TOYS)
