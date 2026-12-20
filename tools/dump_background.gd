extends SceneTree

## Decodes scene backgrounds to PNG files.
##   godot --headless --path . --script res://tools/dump_background.gd -- --data=<folder> --out=<dir> [--scene=rinceroo.scn | --all]

func _init() -> void:
	var data_root := ""
	var out_dir := ""
	var scene_name := ""
	var all := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--data="): data_root = arg.substr(7)
		elif arg.begins_with("--out="): out_dir = arg.substr(6)
		elif arg.begins_with("--scene="): scene_name = arg.substr(8)
		elif arg == "--all": all = true
	if out_dir == "" or (scene_name == "" and not all):
		printerr("usage: --out=<dir> and one of --scene=<name> or --all (optional --data=<folder>)")
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(out_dir)

	var rm := TinselResourceManager.new()
	if not rm.initialize(data_root):
		for m in rm.errors: printerr(m)
		quit(1)
		return

	var indices: Array[int] = []
	if all:
		for e in rm.handles.entries: indices.append(e.index)
	else:
		var i := rm.handles.find_by_name(scene_name)
		if i < 0:
			printerr("'%s' is not in INDEX" % scene_name)
			quit(1)
			return
		indices.append(i)

	var written := 0
	var none := 0
	for i in indices:
		rm.errors.clear()
		var bg := TinselSceneLoader.load_background(rm, i)
		var name := rm.handles.get_entry(i).name
		if bg == null:
			none += 1
			if not scene_name.is_empty():
				printerr("%s: no background (%s)" % [name, "; ".join(rm.errors)])
			continue
		var path := out_dir.path_join(name.get_basename() + ".png")
		bg.decoded.image.save_png(path)
		written += 1
		print("%-14s %dx%d at (%d,%d) %d reels %d images -> %s" % [name, bg.decoded.image.get_width(), bg.decoded.image.get_height(), bg.position.x, bg.position.y, bg.reel_count, bg.image_count, path])
	print("%d written, %d without a static background" % [written, none])
	rm.free()
	quit(0)
