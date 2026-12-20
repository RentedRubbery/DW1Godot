extends SceneTree
## Prints the instructions around each use of one library call in one scene file.
##   godot --headless --path . --script res://tools/show_libcall_context.gd -- --data=<folder> --scene=ALSHOP.SCN --call=SAVESCENE [--before=14] [--after=8]
func _initialize() -> void:
	var data := ""; var scn := ""; var call := ""; var before := 14; var after := 8
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--data="): data = a.substr(7)
		elif a.begins_with("--scene="): scn = a.substr(8).to_upper()
		elif a.begins_with("--call="): call = a.substr(7)
		elif a.begins_with("--before="): before = int(a.substr(9))
		elif a.begins_with("--after="): after = int(a.substr(8))
	var rm := TinselResourceManager.new()
	if not rm.initialize(data): print("open failed"); quit(1); return
	var fi := rm.handles.find_by_name(scn)
	var cf := rm.get_chunk_file(fi)
	for chunk in cf.chunks:
		if chunk.name != "PCODE": continue
		var ins := TinselPCodeDisassembler.disassemble(cf.payload(chunk), 0, false, [])
		for i in ins.size():
			if ins[i].opcode == TinselPCodeDisassembler.OP_LIBCALL and TinselDw1Library.name_of(ins[i].operand) == call:
				print("---- at ip %d" % ins[i].ip)
				for k in range(maxi(0, i - before), mini(ins.size(), i + after)):
					print(("=> " if k == i else "   ") + ins[k].text())
	rm.free(); quit()
