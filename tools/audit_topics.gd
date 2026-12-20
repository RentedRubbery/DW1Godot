extends SceneTree
## Lists the topic icons each conversation shows when it opens (default globals), in every scene that has one.
##   godot --headless --path . --script res://tools/audit_topics.gd -- --data=<folder> [--scene=DINING.SCN]
func _initialize() -> void:
	TinselFixes.off["click_delay"] = true
	var data := ""; var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--data="): data = a.substr(7)
		elif a.begins_with("--scene="): only = a.substr(8).to_upper()
	var rm := TinselResourceManager.new()
	if not rm.initialize(data): print("open failed"); quit(1); return
	var names: Array[String] = []
	for e in rm.handles.entries:
		var n: String = e.name
		if n.to_upper().ends_with(".SCN") and (only == "" or n.to_upper() == only): names.append(n)
	for n in names:
		var s := TinselSession.new()
		if not s.start(rm, rm.handles.find_by_name(n), 1): continue
		var rt := s.runtime
		var h := rt.host
		for i in 120: s.tick()
		var polys: Array = []
		for p in rt.info.polygons:
			if p.type == TinselSceneTables.TYPE_TAG: polys.append(p)
		for p in polys:
			for round in 2:
				h.conv_active = false; h.inventory_open = 0
				var ctx := rt.interaction.run_poly(p.index, TinselInteraction.EV_ACTION)
				var k := 0
				while k < 3000 and not (h.inventory_open == 3 or (ctx.is_finished() and not h.conv_active)):
					s.tick(); k += 1
				if h.inventory_open == 3:
					print("TOPICS %s poly %d id %d round %d: %s" % [n, p.index, p.id, round, h.inventory[3]])
					h.conv_active = false; h.inventory_open = 0
					# let the script run out so state is clean
					for i in 30: s.tick()
				else:
					break
	rm.free(); quit()
