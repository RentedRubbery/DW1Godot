class_name TinselQuickSave
extends RefCounted

## Our own saves (step 30). A save is the state the game itself carries from scene to scene (TinselSceneHost.carry_from:
## globals, inventories, held item, TAGACTOR'd actors, DEC* declarations) plus what the original's SAVED_DATA keeps for the
## scene in hand: movers (position, facing), scroll, music, which tags/exits/actors are switched off.
## Loading starts the scene with no entrance script (like loading an original save) and puts that state back.
##
## NOT saved (as in the original, which only saved when the player had control): running scripts, a conversation in
## progress, film/animation phases of scenery. Actor scripts run again from the start, which for nearly everything
## rebuilds the picture from the globals. Timers and a frozen (SAVESCENE) scene are not saved either; a save is refused
## while one is in use. Unverified: how far scenery that a script changed but no global records (a door left open
## by a one-off film) comes back; tell me if you find a scene where it does not.

const VERSION := 1
static func dir() -> String:
	return TinselPaths.save_dir()

const QUICK := "quick"
const AUTOSAVE := "autosave" ## written by TinselAutosave; listed for Load, not for Save
const MAX_SAVES := 100 ## the original's MAX_SAVED_FILES
const DESC_MAX := 38 ## the original's SG_DESC_LEN is 40 including the end mark

## A save is known by an id: "quick" (Ctrl+S), "slotN" (older numbered saves) or "save_NNN" (made from the menu).
## An int stands for the older numbering (<= 0 = quick).
static func _id(slot: Variant) -> String:
	if slot is String:
		return slot
	return QUICK if int(slot) <= 0 else "slot%d" % int(slot)

static func slot_path(slot: Variant) -> String:
	return "%s/%s.json" % [dir(), _id(slot)]

## Saves on disk, newest first: [{id, desc, saved_unix, saved_at, scene}]. Only the header is kept, not the state.
static func list(include_autosave: bool = true) -> Array:
	var out: Array = []
	var d := DirAccess.open(dir())
	if d == null:
		return out
	for fn in d.get_files():
		if not fn.ends_with(".json"):
			continue
		var id := fn.trim_suffix(".json")
		if id == AUTOSAVE and not include_autosave:
			continue
		var v: Variant = JSON.parse_string(FileAccess.get_file_as_string("%s/%s" % [dir(), fn]))
		if not (v is Dictionary) or int(v.get("version", 0)) != VERSION:
			continue
		var desc := String(v.get("desc", ""))
		if desc == "":
			desc = "Quick save" if id == QUICK else ("Autosave" if id == AUTOSAVE else id)
		out.append({"id": id, "desc": desc, "saved_unix": float(v.get("saved_unix", 0.0)),
			"saved_at": String(v.get("saved_at", "")), "scene": String(v.get("scene", ""))})
	out.sort_custom(func(a, b): return a["saved_unix"] > b["saved_unix"])
	return out

## Lowest unused "save_NNN" id, or "" when all MAX_SAVES are taken.
static func new_id() -> String:
	for i in range(1, MAX_SAVES + 1):
		var id := "save_%03d" % i
		if not FileAccess.file_exists(slot_path(id)):
			return id
	return ""

## Why a save is not possible right now, or "" if it is.
static func refusal(session: TinselSession) -> String:
	if session == null or session.runtime == null:
		return "no game running"
	var h := session.runtime.host
	if TinselAdditions.title_menu_active(h.scene_label):
		return "there is no game yet (the title screen)"
	if session.is_fading() or not h.scene_request.is_empty():
		return "a scene change is under way"
	if not h.control_on:
		return "no control (a cutscene is running)"
	if h.conv_active or h.talk_depth > 0:
		return "someone is talking"
	# A standing HOOKSCENE (the death scene an act sets up) and script timers (an expired one stays in the table) are ordinary
	# game state and are saved. Only being INSIDE a hooked scene (its target waits in delayed_scene) or a frozen
	# SAVESCENE scene is refused.
	if not h.delayed_scene.is_empty():
		return "a hooked scene is running"
	if session.saved != null:
		return "the scene is frozen behind another one (SAVESCENE)"
	return ""

static func capture(session: TinselSession, desc: String = "") -> Dictionary:
	var h := session.runtime.host
	var movers: Array = []
	for m in h.movers.movers:
		if m.active:
			movers.append({"actor": m.actor_id, "x": m.anim_x, "y": m.anim_y, "dir": m.direction, "hidden": m.hidden})
	var tags := {}
	for k in h.tag_enabled: tags[str(k)] = h.tag_enabled[k]
	var exits := {}
	for k in h.exit_enabled: exits[str(k)] = h.exit_enabled[k]
	var alive := {}
	for k in h.actor_alive: alive[str(k)] = h.actor_alive[k]
	var timers := {}
	for k in h.timers:
		timers[str(k)] = (h.timers[k] as Dictionary).duplicate()
	var atags := {}
	for k in h.actor_tags: atags[str(k)] = h.actor_tags[k]
	var inv := {}
	for k in h.inventory: inv[str(k)] = h.inventory[k].duplicate()
	# S42 (sheet R91, R92): the size/position/scroll the player gave the inventory windows, and the sizes the scripts gave them with
	# SETINVSIZE/SETINVLIMIT (those run once, e.g. when item 322 arrives, and are not run again on a load)
	var isz := {}
	for k in h.inv_size: isz[str(k)] = [h.inv_size[k].x, h.inv_size[k].y]
	var ipos := {}
	for k in h.inv_window_pos: ipos[str(k)] = [h.inv_window_pos[k].x, h.inv_window_pos[k].y]
	var iscroll := {}
	for k in h.inv_scroll: iscroll[str(k)] = int(h.inv_scroll[k])
	var cfg := {}
	for k in h.inv_config:
		var c: Dictionary = h.inv_config[k]
		if c.has("min") and c.has("start") and c.has("max"):
			cfg[str(k)] = {"min": [c["min"].x, c["min"].y], "start": [c["start"].x, c["start"].y], "max": [c["max"].x, c["max"].y],
				"cols": int(c["cols"]), "rows": int(c["rows"]), "limit": int(c["args"][1]) if c.has("args") and c["args"].size() > 1 else 100}
	return {
		"version": VERSION,
		"scene": session.runtime.info.name,
		"saved_at": Time.get_datetime_string_from_system(),
		"saved_unix": Time.get_unix_time_from_system(),
		"desc": desc,
		"tick": session.runtime.scheduler.tick_count,
		"globals": Array(h.globals),
		"inventory": inv,
		"conv_perm": h.conv_perm.duplicate(),
		"inv_size": isz,
		"inv_pos": ipos,
		"inv_scroll": iscroll,
		"inv_cfg": cfg,
		"inv_resized": h.inv_resized.keys(),
		"held": h.held_object,
		"held_origin": h.held_origin,
		"ever_held": h.ever_held.keys(),
		"actor_tags": atags,
		"lead_tag_text": h.lead_tag_text,
		"timers": timers,
		"hook": h.hook.duplicate(),
		"movers": movers,
		"tag_enabled": tags,
		"exit_enabled": exits,
		"actor_alive": alive,
		"scroll": [h.scroll.x, h.scroll.y],
		"music": [h.music.handle, h.music.loop] if h.music != null and h.music.is_playing() else [0, false],
	}

static func save(session: TinselSession, slot: Variant, desc: String = "") -> String:
	var why := refusal(session)
	if why != "":
		return "not saved: " + why
	DirAccess.make_dir_recursive_absolute(dir())
	var path := slot_path(slot)
	var tmp := path + ".tmp" # written whole first, so a crash half way never leaves a broken save
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return "not saved: cannot write " + path
	if desc == "" and _id(slot) == QUICK:
		desc = "Quick save"
	f.store_string(JSON.stringify(capture(session, desc), "\t"))
	f.close()
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	if DirAccess.rename_absolute(tmp, path) != OK:
		return "not saved: cannot write " + path
	return "saved \"%s\" (%s)" % [desc if desc != "" else _id(slot), session.runtime.info.name]

## The automatic save: its own slot, named after the place.
static func save_auto(session: TinselSession) -> String:
	if session == null or session.runtime == null:
		return "not saved: no game running"
	return save(session, AUTOSAVE, "Autosave: %s" % TinselSceneNames.display(session.runtime.info.name))

static func read(slot: Variant) -> Dictionary:
	var p := slot_path(slot)
	if not FileAccess.file_exists(p):
		return {}
	var v = JSON.parse_string(FileAccess.get_file_as_string(p))
	return v if v is Dictionary and int(v.get("version", 0)) == VERSION else {}

## Start `fresh` from a save. Returns "" on success, else the reason.
static func restore(fresh: TinselSession, rm: TinselResourceManager, d: Dictionary) -> String:
	var fi := rm.handles.find_by_name(String(d.get("scene", "")).to_upper())
	if fi < 0:
		return "scene %s not found in this data" % d.get("scene", "?")
	if not fresh.start(rm, fi, -1):
		return "scene would not start: %s" % [fresh.errors]
	var h := fresh.runtime.host
	var g: Array = d.get("globals", [])
	for i in mini(g.size(), h.globals.size()):
		h.globals[i] = int(g[i])
	h.inventory = {}
	for k in d.get("inventory", {}):
		h.inventory[int(k)] = _ints(d["inventory"][k])
	for b in [1, 2, 3]:
		if not h.inventory.has(b):
			h.inventory[b] = []
	h.conv_perm = _ints(d.get("conv_perm", []))
	for k in d.get("inv_cfg", {}):
		var box := int(k)
		if h.inv_config.has(box):
			var c: Dictionary = d["inv_cfg"][k]
			var cf: Dictionary = h.inv_config[box]
			cf["min"] = Vector2i(int(c["min"][0]), int(c["min"][1]))
			cf["start"] = Vector2i(int(c["start"][0]), int(c["start"][1]))
			cf["max"] = Vector2i(int(c["max"][0]), int(c["max"][1]))
			cf["cols"] = int(c["cols"])
			cf["rows"] = int(c["rows"])
			if cf.has("args") and cf["args"].size() > 1:
				cf["args"][1] = int(c.get("limit", cf["args"][1]))
	h.inv_resized = {}
	for b in d.get("inv_resized", []):
		h.inv_resized[int(b)] = true
	h.inv_size = {}
	for k in d.get("inv_size", {}):
		h.inv_size[int(k)] = Vector2i(int(d["inv_size"][k][0]), int(d["inv_size"][k][1]))
	h.inv_window_pos = {}
	for k in d.get("inv_pos", {}):
		h.inv_window_pos[int(k)] = Vector2i(int(d["inv_pos"][k][0]), int(d["inv_pos"][k][1]))
	h.inv_scroll = {}
	for k in d.get("inv_scroll", {}):
		h.inv_scroll[int(k)] = int(d["inv_scroll"][k])
	h.held_object = int(d.get("held", -1))
	h.held_origin = int(d.get("held_origin", 0))
	h.ever_held = {}
	for o in d.get("ever_held", []):
		h.ever_held[int(o)] = true
	h.actor_tags = {}
	for k in d.get("actor_tags", {}):
		var t: Dictionary = d["actor_tags"][k]
		h.actor_tags[int(k)] = {"text": int(t.get("text", 0)), "where": int(t.get("where", 0))}
	h.lead_tag_text = int(d.get("lead_tag_text", 0))
	h.timers = {}
	for k in d.get("timers", {}):
		var t: Dictionary = d["timers"][k]
		h.timers[int(k)] = {"value": int(t.get("value", 0)), "up": bool(t.get("up", false)), "frame": bool(t.get("frame", false)), "acc": int(t.get("acc", 0))}
	h.hook = {}
	var hk: Dictionary = d.get("hook", {})
	if not hk.is_empty():
		h.hook = {"scene": int(hk.get("scene", 0)), "entrance": int(hk.get("entrance", 0)), "transition": int(hk.get("transition", 0))}
	for k in d.get("tag_enabled", {}):
		h.tag_enabled[int(k)] = bool(d["tag_enabled"][k])
	for k in d.get("exit_enabled", {}):
		h.exit_enabled[int(k)] = bool(d["exit_enabled"][k])
	for k in d.get("actor_alive", {}):
		h.actor_alive[int(k)] = bool(d["actor_alive"][k])
	for md in d.get("movers", []):
		var mv := h.movers.get_mover(int(md["actor"]))
		if mv == null:
			continue
		var tf: int = [TinselMoverSystem.TF_LEFT, TinselMoverSystem.TF_RIGHT, TinselMoverSystem.TF_DOWN, TinselMoverSystem.TF_UP][clampi(int(md["dir"]), 0, 3)]
		h.movers.stand(mv, int(md["x"]), int(md["y"]), tf)
		if bool(md.get("hidden", false)):
			h.movers.hide_mover(mv, 0)
	var sc: Array = d.get("scroll", [0, 0])
	h.save_scroll = Vector2i(int(sc[0]), int(sc[1]))
	h.scroll = h.save_scroll
	var mu: Array = d.get("music", [0, false])
	if int(mu[0]) != 0:
		h.music.play(int(mu[0]), bool(mu[1]))
	return ""

static func _ints(a: Array) -> Array:
	var out := []
	for v in a:
		out.append(int(v))
	return out
