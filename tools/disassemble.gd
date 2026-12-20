extends SceneTree

## Disassembles a scene's scene script.
##   godot --headless --path . --script res://tools/disassemble.gd -- --scene=rinceroo.scn [--max=60] [--data=<folder>]

func _init() -> void:
	var data_root := ""
	var scene_name := ""
	var max_lines := 60
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--data="): data_root = arg.substr(7)
		elif arg.begins_with("--scene="): scene_name = arg.substr(8)
		elif arg.begins_with("--max="): max_lines = int(arg.substr(6))
	var rm := TinselResourceManager.new()
	if scene_name == "" or not rm.initialize(data_root):
		for m in rm.errors: printerr(m)
		printerr("usage: --scene=<name> [--max=N] [--data=<folder>]")
		quit(1)
		return
	var index := rm.handles.find_by_name(scene_name)
	var scene := TinselSceneLoader.load_scene_struc(rm, index) if index >= 0 else null
	if scene == null:
		printerr("no SCENE chunk for '%s'" % scene_name)
		quit(1)
		return
	var code := TinselSceneLoader.scene_script_bytes(rm, index, scene)
	var errors: Array[String] = []
	var instructions := TinselPCodeDisassembler.disassemble(code, 0, false, errors)
	print("%s scene script at 0x%08X, %d instructions decoded (%d bytes to end of chunk)" % [scene_name, scene.script_handle, instructions.size(), code.size()])
	for i in mini(max_lines, instructions.size()):
		print(instructions[i].text())
	for e in errors: print("  note: ", e)
	rm.free()
	quit(0)
