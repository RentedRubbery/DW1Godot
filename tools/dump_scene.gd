extends SceneTree

## Prints a scene's decoded tables as text.
##   godot --headless --path . --script res://tools/dump_scene.gd -- --scene=rinceroo.scn [--data=<folder>]

func _init() -> void:
	var data_root := ""
	var scene_name := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--data="): data_root = arg.substr(7)
		elif arg.begins_with("--scene="): scene_name = arg.substr(8)
	var rm := TinselResourceManager.new()
	if scene_name == "" or not rm.initialize(data_root):
		for m in rm.errors: printerr(m)
		printerr("usage: --scene=<name> [--data=<folder>]")
		quit(1)
		return
	var index := rm.handles.find_by_name(scene_name)
	var info := TinselSceneLoader.load_scene_info(rm, index) if index >= 0 else null
	if info == null:
		printerr("could not load '%s': %s" % [scene_name, "; ".join(rm.errors)])
		quit(1)
		return
	var s := info.scene
	print("%s: default refer %d, scene script 0x%08X" % [info.name, s.def_refer, s.script_handle])
	if info.background != null:
		var bg := info.background
		print("background: film 0x%08X, %d fps, %dx%d at (%d,%d), %d colours" % [bg.film_handle, bg.frame_rate, bg.image_header.width, bg.image_header.height, bg.position.x, bg.position.y, bg.palette.num_colors])
	else:
		print("background: none found %s" % str(info.background_errors))
	print("entrances (%d):" % info.entrances.size())
	for e in info.entrances:
		print("  #%d script 0x%08X" % [e.number, e.script_handle])
	print("polygons (%d):" % info.polygons.size())
	for p in info.polygons:
		var cs := []
		for i in 4:
			cs.append("(%d,%d)" % [p.cx[i], p.cy[i]])
		print("  %2d %-6s %s id=%d ref=%d tag=(%d,%d) text=%d node=(%d,%d) film=%d nodes=%d script=0x%08X" % [p.index, p.type_name(), " ".join(cs), p.id, p.ref_type, p.tag_x, p.tag_y, p.tag_text, p.node_x, p.node_y, p.film, p.nodes.size(), p.script_handle])
	print("tagged actors (%d):" % info.tagged_actors.size())
	for a in info.tagged_actors:
		print("  actor %d masking %d code 0x%08X" % [a.actor_id, a.masking, a.code_handle])
	rm.free()
	quit(0)
