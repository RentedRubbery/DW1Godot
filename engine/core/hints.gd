class_name TinselHints
extends RefCounted

## Addition 4: the hint sheet. Which puzzles are open comes from the game's own globals (TinselHintsData); which hints the player has asked
## for is remembered in hints.cfg until the puzzle is solved, and forgotten when a new game starts.
## No cost for asking: every hint is free, and hints already asked for stay on the page until the puzzle is solved.

static func save_path() -> String:
	return TinselPaths.config("hints.cfg")
static var revealed: Dictionary = {} ## puzzle id -> how many hints have been asked for
static var visited: Dictionary = {} ## scene file name (upper case) -> true once the player has been in it ("our own globals")
static var _loaded := false

static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	var c := ConfigFile.new()
	if c.load(save_path()) == OK and c.has_section("revealed"):
		for k in c.get_section_keys("revealed"):
			revealed[k] = int(c.get_value("revealed", k, 0))
	if c.has_section("visited"):
		for k in c.get_section_keys("visited"):
			visited[k] = true

static func _save() -> void:
	var c := ConfigFile.new()
	for k in revealed:
		c.set_value("revealed", k, revealed[k])
	for k in visited:
		c.set_value("visited", k, 1)
	c.save(save_path())

static func level(id: String) -> int:
	_ensure_loaded()
	return int(revealed.get(id, 0))

## Ask for one more hint of puzzle `id` (never more than it has). Returns the new count.
static func reveal_next(id: String, count: int) -> int:
	_ensure_loaded()
	revealed[id] = mini(level(id) + 1, count)
	_save()
	return revealed[id]

## Called every time a scene starts: remember that the player has been in it (our own "global" per scene, for hint conditions).
static func note_scene(scene_name: String) -> void:
	_ensure_loaded()
	var k := scene_name.to_upper()
	if k != "" and not visited.has(k):
		visited[k] = true
		_save()

static func has_visited(scene_name: String) -> bool:
	_ensure_loaded()
	return visited.has(scene_name.to_upper())

## A new game: nothing has been asked for and no room has been visited yet.
static func reset() -> void:
	_loaded = true
	revealed.clear()
	visited.clear()
	_save()

static func _global(h: TinselSceneHost, n: int) -> int:
	return int(h.globals[n]) if n >= 0 and n < h.globals.size() else 0

static func _holds(h: TinselSceneHost, cond: Array) -> bool:
	if cond.is_empty():
		return true
	if typeof(cond[0]) == TYPE_STRING:
		match String(cond[0]):
			"has": ## ["has", item id, item id...]: Rincewind holds or carries any of these (Luggage included)
				for i in range(1, cond.size()):
					if _has_item(h, int(cond[i])):
						return true
				return false
			"visited": ## ["visited", "ALSHOP.SCN", ...]: the player has been in all of these scenes (since the last new game)
				for i in range(1, cond.size()):
					if not has_visited(String(cond[i])):
						return false
				return true
			"not":
				return not _holds(h, cond.slice(1))
			"or":
				for i in range(1, cond.size()):
					if _holds(h, cond[i]):
						return true
				return false
			"and":
				for i in range(1, cond.size()):
					if not _holds(h, cond[i]):
						return false
				return true
		return false
	var g := _global(h, int(cond[0]))
	var v := int(cond[2])
	match String(cond[1]):
		"==": return g == v
		"!=": return g != v
		">=": return g >= v
		"<=": return g <= v
		">": return g > v
		"<": return g < v
	return false

static func _has_item(h: TinselSceneHost, id: int) -> bool:
	if h.held_object == id:
		return true
	for box in h.inventory:
		if (h.inventory[box] as Array).has(id):
			return true
	return false

static func holds_all(h: TinselSceneHost, conds: Array) -> bool:
	for c in conds:
		if not _holds(h, c):
			return false
	return true

## The open puzzles, those of the room the player is in first.
static func active(h: TinselSceneHost) -> Array:
	var here := ""
	if h.info != null:
		here = h.info.name.to_upper()
	var near: Array = []
	var far: Array = []
	for e in TinselHintsData.ENTRIES:
		if not holds_all(h, e.get("when", [])):
			continue
		var done: Array = e.get("done", [])
		if not done.is_empty() and holds_all(h, done):
			continue
		if here != "" and (e.get("scenes", []) as Array).has(here):
			near.append(e)
		else:
			far.append(e)
	near.append_array(far)
	return near

## The stages of a puzzle (an entry with only "hints" is one stage). A stage is
##   {id, when: [...], hints: [text | {text, if: [...]}, ...]}
## A hint with an "if" that is false right now is skipped. Returns the stages to show, in order, each as
##   {key, texts: [the hints that apply now], shown: how many are asked for, current: bool, more: bool}
## "current" = its `when` holds now. "more" = this is the stage whose next hint the "More help" line gives: the first current
## stage that still has hints left, so the stages of a puzzle open one after another. A stage that is no longer current stays
## listed while it has hints asked for, until the puzzle is solved.
static func stages(h: TinselSceneHost, e: Dictionary) -> Array:
	var out: Array = []
	var raw: Array = e.get("stages", [])
	if raw.is_empty():
		raw = [{"id": "", "when": [], "hints": e.get("hints", [])}]
	var offered := false
	for st in raw:
		var sid := String(st.get("id", ""))
		var key := String(e["id"]) if sid == "" else "%s/%s" % [e["id"], sid]
		var texts: Array = []
		for hint in st.get("hints", []):
			if typeof(hint) == TYPE_DICTIONARY:
				if holds_all(h, hint.get("if", [])):
					texts.append(String(hint["text"]))
			else:
				texts.append(String(hint))
		var current := holds_all(h, st.get("when", []))
		var shown := mini(level(key), texts.size())
		if not current and shown == 0:
			continue
		var more := false
		if current and not offered and shown < texts.size():
			more = true
			offered = true
		out.append({"key": key, "texts": texts, "shown": shown, "current": current, "more": more})
	return out
