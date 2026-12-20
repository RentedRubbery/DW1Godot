extends SceneTree
## Disassembles the p-code at a handle.
##   godot --headless --path . --script res://tools/disassemble_handle.gd -- --data=<folder> --handle=0x0905334C [--max=60]
func _initialize() -> void:
	var data := ""; var handle := 0; var max_lines := 60
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--data="): data = a.substr(7)
		elif a.begins_with("--handle="): handle = a.substr(9).hex_to_int()
		elif a.begins_with("--max="): max_lines = int(a.substr(6))
	var rm := TinselResourceManager.new()
	if not rm.initialize(data):
		print("need --data"); quit(2); return
	var code := TinselVmCode.at_handle(rm, handle)
	var errors: Array[String] = []
	var ins := TinselPCodeDisassembler.disassemble(code, 0, false, errors)
	for i in mini(max_lines, ins.size()):
		print(ins[i].text())
	rm.free(); quit()
