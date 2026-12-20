extends SceneTree
## Plays every topic of every conversation (default globals, fresh scene each time) and reports how it ends:
## window back (OK), conversation ended (OK, e.g. goodbye), or stuck; plus faults and the topic list afterwards.
##   godot --headless --path . --script res://tools/audit_conversations.gd -- --data=<folder> [--scene=DINING.SCN] [--id=7]
var _quick := false ## --quick: give each topic only 500 ticks and say how many lines it spoke
var _act := 0 ## --act=N sets global 281 (the act: 1-4) before the scene starts

func _initialize() -> void:
	TinselFixes.off["click_delay"] = true
	var data := ""; var only := ""; var only_id := -1
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--act="): _act = int(a.substr(6))
		if a == "--quick": _quick = true
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--data="): data = a.substr(7)
		elif a.begins_with("--scene="): only = a.substr(8).to_upper()
		elif a.begins_with("--id="): only_id = int(a.substr(5))
	var rm := TinselResourceManager.new()
	if not rm.initialize(data): print("open failed"); quit(1); return
	var names: Array[String] = []
	for e in rm.handles.entries:
		var n: String = e.name
		if n.to_upper().ends_with(".SCN") and (only == "" or n.to_upper() == only): names.append(n)
	for n in names:
		var probe := TinselSession.new()
		if not probe.start(rm, rm.handles.find_by_name(n), _entrance(rm, n)): continue
		var ids: Array = []
		for p in probe.runtime.info.polygons:
			if p.type == TinselSceneTables.TYPE_TAG and (only_id < 0 or p.id == only_id): ids.append(p.id)
		for id in ids:
			var topics: Array = _open(rm, n, id, 0)
			if topics.is_empty(): continue
			print("CONV %s id %d opens with %s" % [n, id, topics])
			for icon in topics:
				print("   ", _play(rm, n, id, icon))
	rm.free(); quit()

func _open(rm: TinselResourceManager, scn: String, id: int, icon: int) -> Array:
	var r := _run(rm, scn, id, icon)
	return r.get("topics", [])

func _play(rm: TinselResourceManager, scn: String, id: int, icon: int) -> String:
	var r := _run(rm, scn, id, icon)
	return "topic %d: %s after %d ticks (%d lines), topics now %s%s" % [icon, r.get("end", "?"), r.get("ticks", 0), r.get("talks", 0), r.get("after", []), r.get("extra", "")]

func _run(rm: TinselResourceManager, scn: String, id: int, icon: int) -> Dictionary:
	var out := {}
	var s := TinselSession.new()
	if not s.start(rm, rm.handles.find_by_name(scn), _entrance(rm, scn)): return out
	var rt := s.runtime; var h := rt.host
	if _act > 0: h.globals[281] = _act
	for i in 120: s.tick()
	var poly := -1
	for p in rt.info.polygons:
		if p.type == TinselSceneTables.TYPE_TAG and p.id == id: poly = p.index
	if poly < 0: return out
	var ctx := rt.interaction.run_poly(poly, TinselInteraction.EV_ACTION)
	var k := 0
	while k < 30000 and h.inventory_open != 3 and not (ctx != null and ctx.is_finished() and not h.conv_active and h.conv_request.is_empty()): s.tick(); k += 1
	if h.inventory_open != 3:
		if icon == 0: print("NOOPEN %s id %d after %d ticks: conv_active=%s control=%s talk_depth=%d ctx_done=%s" % [scn, id, k, h.conv_active, h.control_on, h.talk_depth, ctx.is_finished() if ctx != null else "-"])
		return out
	out["topics"] = h.inventory[3].duplicate()
	if icon == 0: return out
	var f0: int = rt.faults().size() if rt.faults() != null else 0
	h.conv_select(icon); h.inventory_open = 0
	var t := 0
	var tr0: int = h.trace.size()
	while t < (500 if _quick else 8000):
		s.tick(); t += 1
		if h.inventory_open == 3: break
		if t > 5 and not h.conv_active and h.control_on and h.scene_request.is_empty(): break
		if not h.scene_request.is_empty(): break
	out["ticks"] = t
	var talks := 0
	for i in range(tr0, h.trace.size()):
		if "TALK(" in h.trace[i]: talks += 1
	out["talks"] = talks
	if not h.scene_request.is_empty(): out["end"] = "scene change"
	elif h.inventory_open == 3: out["end"] = "window back"
	elif not h.conv_active: out["end"] = "conversation ended"
	elif _quick: out["end"] = "running"
	else: out["end"] = "STUCK"
	out["after"] = h.inventory[3].duplicate()
	var f1: int = rt.faults().size() if rt.faults() != null else 0
	if f1 > f0: out["extra"] = " FAULTS %s" % [rt.faults()]
	return out

## the first entrance the scene has (THRONE has 160-162, no 1)
func _entrance(rm: TinselResourceManager, scn: String) -> int:
	var info := TinselSceneLoader.load_scene_info(rm, rm.handles.find_by_name(scn))
	if info != null and not info.entrances.is_empty():
		for e in info.entrances:
			if e.number == 1: return 1
		return info.entrances[0].number
	return 1
