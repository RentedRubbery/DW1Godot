extends SceneTree
## The shipped hint entries: parse, every condition is well formed, and each puzzle shows up (and goes away) in its situation.
var fails := 0
func ck(c: bool, m: String) -> void:
	if not c:
		fails += 1
		print("FAIL ", m)
func _cond_ok(c) -> bool:
	if typeof(c) != TYPE_ARRAY or c.is_empty(): return false
	if typeof(c[0]) == TYPE_STRING:
		match String(c[0]):
			"has", "visited": return c.size() >= 2
			"not": return c.size() >= 2 and _cond_ok(c.slice(1))
			"or", "and":
				for i in range(1, c.size()):
					if not _cond_ok(c[i]): return false
				return true
		return false
	return c.size() == 3 and c[1] in ["==", "!=", ">=", "<=", ">", "<"] and int(c[0]) >= 0 and int(c[0]) < 388
func _conds_ok(a: Array) -> bool:
	for c in a:
		if not _cond_ok(c): return false
	return true
func _initialize() -> void:
	DirAccess.remove_absolute(TinselHints.save_path())
	TinselHints.revealed.clear(); TinselHints.visited.clear(); TinselHints._loaded = false
	var rm := TinselResourceManager.new(); rm.initialize("data/DISCWLD")
	var rt := TinselSceneRuntime.new()
	rt.start(rm, rm.handles.find_by_name("LIBRARY.SCN"), -1, PackedInt32Array(), true, null)
	var h := rt.host
	var ids := {}
	for e in TinselHintsData.ENTRIES:
		var id: String = e["id"]
		ck(not ids.has(id), "duplicate id " + id); ids[id] = true
		ck(_conds_ok(e["when"]) and _conds_ok(e.get("done", [])), "bad when/done in " + id)
		var keys := {}
		for st in e.get("stages", [{"id": "", "when": [], "hints": e.get("hints", [])}]):
			ck(_conds_ok(st.get("when", [])), "bad stage when in %s/%s" % [id, st.get("id", "")])
			ck(not keys.has(st.get("id", "")), "duplicate stage id in " + id); keys[st.get("id", "")] = true
			ck(not (st.get("hints", []) as Array).is_empty(), "stage without hints in " + id)
			for hint in st.get("hints", []):
				var t: String = hint["text"] if typeof(hint) == TYPE_DICTIONARY else hint
				ck(t.length() > 3 and t.length() < 400, "hint length in %s: %s" % [id, t.left(30)])
	# Act 1, just told to get the parts: every part is listed; each leaves when its flag says so
	for g in 388: h.globals[g] = 0
	h.globals[281] = 1; h.globals[348] = 1; h.globals[3] = 447; h.globals[369] = 546; h.globals[159] = 133
	h.globals[319] = 347; h.globals[359] = 161; h.globals[50] = 456
	var open: Array = TinselHints.active(h).map(func(e): return e["id"])
	for want in ["imp", "staff", "pan", "roller", "breath", "detector_parts"]:
		ck(open.has(want), "act 1 lists " + want)
	h.globals[369] = 547; h.globals[159] = 106; h.globals[319] = 108; h.globals[3] = 106
	open = TinselHints.active(h).map(func(e): return e["id"])
	for gone in ["imp", "staff", "pan", "roller"]:
		ck(not open.has(gone), "act 1 drops " + gone)
	ck(open.has("breath"), "breath still listed")
	h.inventory[2].append(224)
	ck(not TinselHints.active(h).any(func(e): return e["id"] == "breath"), "breath goes once it is held")
	# Act 2
	h.globals[281] = 2; h.globals[132] = 0; h.globals[151] = 0
	open = TinselHints.active(h).map(func(e): return e["id"])
	for want in ["lspace", "tooth", "hat", "brush", "trowel", "skeleton_key", "buckle"]:
		ck(open.has(want), "act 2 lists " + want)
	ck(not open.has("summoning"), "summoning waits for the six golden items")
	h.globals[65] = 106; h.globals[358] = 106; h.globals[54] = 104; h.globals[188] = 106; h.globals[312] = 106; h.globals[326] = 106
	open = TinselHints.active(h).map(func(e): return e["id"])
	ck(open == ["lspace", "summoning"] or open.has("summoning") and not open.has("tooth"), "after the six items only the summoning is left: %s" % [open])
	h.globals[281] = 3
	ck(not TinselHints.active(h).any(func(e): return e["id"] == "summoning"), "summoning ends with the act")
	TinselHints.reset()
	print("TEST S75 ", "OK" if fails == 0 else "FAILED %d" % fails)
	quit()
