extends SceneTree
## Starts every entrance of every scene and reports where the lead ends up.
##   godot --headless --path . --script res://tools/audit_entrances.gd -- --data=<folder> [--scene=UNSEEN.SCN]
func _initialize() -> void:
	var data := ""; var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--data="): data = a.substr(7)
		elif a.begins_with("--scene="): only = a.substr(8).to_upper()
	var rm := TinselResourceManager.new()
	rm.initialize(data)
	var total := 0; var problems: Array = []
	for fi in rm.handles.entries.size():
		var nm: String = rm.handles.entries[fi].name
		if not nm.to_upper().ends_with(".SCN") or nm.to_upper() == "DW.SCN": continue
		if only != "" and nm.to_upper() != only: continue
		var info := TinselSceneLoader.load_scene_info(rm, fi)
		if info == null: continue
		for e in info.entrances:
			total += 1
			var s := TinselSession.new()
			if not s.start(rm, fi, e.number):
				problems.append("%s #%d: failed to start %s" % [nm, e.number, s.errors]); continue
			for t in 48: s.tick()
			var h := s.runtime.host
			var lead := h.movers.get_mover(TinselMoverSystem.LEAD_ACTOR)
			var bg := h._bg_size()
			var why := ""
			if lead == null or not lead.active:
				why = "lead not placed"
			elif lead.obj_x < h.scroll.x or lead.obj_x > h.scroll.x + 320 or lead.obj_y < h.scroll.y or lead.obj_y > h.scroll.y + 200:
				why = "lead (%d,%d) is off screen (scroll %s)" % [lead.obj_x, lead.obj_y, h.scroll]
			elif h.world.in_polygon(lead.obj_x, lead.obj_y, 0) == TinselPathWorld.NOPOLY and h.world.polygons.size() > 0:
				why = "lead (%d,%d) not inside any enabled polygon of group 0" % [lead.obj_x, lead.obj_y]
			if not s.runtime.faults().is_empty():
				why += " fault: " + s.runtime.faults()[0]
			if why != "":
				problems.append("%s #%d: %s" % [nm, e.number, why])
	print("AUDIT %d entrances, %d with problems" % [total, problems.size()])
	for p in problems: print("AUDIT ", p)
	quit()
