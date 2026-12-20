extends SceneTree
## Clicks every EXIT polygon of a scene and reports where the game goes.
##   godot --headless --path . --script res://tools/audit_exits.gd -- --data=<folder> --scene=UNSEEN.SCN [--entrance=1]
func _initialize() -> void:
	var data := ""; var scn := "UNSEEN.SCN"; var ent := 1
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--data="): data = a.substr(7)
		elif a.begins_with("--scene="): scn = a.substr(8).to_upper()
		elif a.begins_with("--entrance="): ent = int(a.substr(11))
	var rm := TinselResourceManager.new()
	rm.initialize(data)
	var names: Array = []
	if scn == "ALL":
		for i in rm.handles.entries.size():
			var n: String = rm.handles.entries[i].name
			if n.to_upper().ends_with(".SCN") and n.to_upper() != "DW.SCN": names.append(n)
	else:
		names.append(scn)
	var failures := 0; var exits := 0
	for nm in names:
		var r := _audit_scene(rm, nm, ent, scn == "ALL")
		exits += r[0]; failures += r[1]
	print("EXIT summary: %d exits, %d without a scene change" % [exits, failures])
	quit()

func _audit_scene(rm: TinselResourceManager, scn: String, ent: int, quiet: bool) -> Array:
	var fi := rm.handles.find_by_name(scn)
	var info := TinselSceneLoader.load_scene_info(rm, fi)
	if info == null or info.entrances.is_empty():
		return [0, 0]
	ent = info.entrances[0].number if quiet else ent
	var exits := 0; var failures := 0
	for p in info.polygons:
		if p.type != TinselSceneTables.TYPE_EXIT: continue
		exits += 1
		var s := TinselSession.new()
		if not s.start(rm, fi, ent): continue
		for t in 100: s.tick()
		var h := s.runtime.host
		var c := Vector2i((p.cx[0] + p.cx[1] + p.cx[2] + p.cx[3]) / 4, (p.cy[0] + p.cy[1] + p.cy[2] + p.cy[3]) / 4)
		# aim the pointer at the centre in screen coordinates (bring it on screen first)
		h.scroll = Vector2i(clampi(c.x - 160, 0, maxi(0, h._bg_size().x - 320)), clampi(c.y - 100, 0, maxi(0, h._bg_size().y - 200)))
		s.runtime.pointer_move(c.x - h.scroll.x, c.y - h.scroll.y)
		s.runtime.pointer_click(TinselInteraction.Click.LEFT)
		var start := Vector2i(h.movers.get_mover(TinselMoverSystem.LEAD_ACTOR).obj_x, h.movers.get_mover(TinselMoverSystem.LEAD_ACTOR).obj_y)
		var dest := ""
		for t in 600:
			s.tick()
			if s.runtime.info.name != info.name:
				dest = "-> %s after %d ticks" % [s.runtime.info.name, t]; break
		var l := s.runtime.host.movers.get_mover(TinselMoverSystem.LEAD_ACTOR)
		if dest == "": failures += 1
		if not quiet or dest == "":
			print("EXIT %s poly %d id %d centre %s: %s lead %s->%s errors %s" % [scn, p.index, p.id, c, dest if dest != "" else "NO SCENE CHANGE", start, Vector2i(l.obj_x, l.obj_y) if l != null else "?", s.errors])
	return [exits, failures]
