extends SceneTree

## Prints the INDEX handle table and scene chunk chains.
##
## Usage (from the project folder):
##   godot --headless --path . --script res://tools/inspect_resources.gd -- [options]
## Options:
##   --data=<folder>   game data folder (otherwise searched, see TinselDataDirectory)
##   --index           list every INDEX record
##   --scene=<name>    list the chunk chain of one file, e.g. --scene=rinceroo.scn

func _init() -> void:
	var data_root := ""
	var scene_name := ""
	var show_index := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--data="):
			data_root = arg.substr(7)
		elif arg.begins_with("--scene="):
			scene_name = arg.substr(8)
		elif arg == "--index":
			show_index = true

	var rm := TinselResourceManager.new()
	if not rm.initialize(data_root):
		for message in rm.errors:
			printerr(message)
		rm.free()
		quit(1)
		return

	print("Data folder: ", rm.data_dir.root)
	print("INDEX: %d records" % rm.handles.entries.size())
	for warning in rm.handles.warnings:
		print("  warning: ", warning)

	if show_index:
		print("idx  %-12s %9s  flags" % ["name", "size"])
		for entry in rm.handles.entries:
			print("%3d  %-12s %9d  %s" % [entry.index, entry.name, entry.size, ",".join(entry.flag_names())])

	if scene_name != "":
		var index := rm.handles.find_by_name(scene_name)
		if index < 0:
			printerr("'%s' is not in INDEX" % scene_name)
		else:
			var chunk_file := rm.get_chunk_file(index)
			if chunk_file == null:
				for message in rm.errors:
					printerr(message)
			else:
				print("%s (handle index %d): %d chunks" % [scene_name, index, chunk_file.chunks.size()])
				print("  %-8s %-10s %-14s %s" % ["offset", "id", "name", "payload bytes"])
				for chunk in chunk_file.chunks:
					var size_text := "%d" % chunk.payload_size if chunk.payload_size >= 0 else "unknown (last chunk, <= %d)" % chunk.max_payload_size
					print("  %-8d 0x%08X %-14s %s" % [chunk.header_offset, chunk.id, chunk.name, size_text])

	rm.free()
	quit(0)
