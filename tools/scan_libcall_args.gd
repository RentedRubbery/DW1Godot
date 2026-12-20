extends SceneTree
## Histogram of the value pushed immediately before a library call (its last/only argument, when it is a literal).
##   godot --headless --path . --script res://tools/scan_libcall_args.gd -- --data=<folder> --call=CONVERSATION
func _initialize() -> void:
	var data := ""; var call := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--data="): data = a.substr(7)
		elif a.begins_with("--call="): call = a.substr(7)
	var rm := TinselResourceManager.new()
	if not rm.initialize(data): print("open failed"); quit(1); return
	var hist := {}
	for fi in rm.handles.entries.size():
		var name: String = rm.handles.entries[fi].name
		if not name.to_upper().ends_with(".SCN"): continue
		var cf := rm.get_chunk_file(fi)
		if cf == null: continue
		for chunk in cf.chunks:
			if chunk.name != "PCODE": continue
			var errs: Array[String] = []
			var prev = null
			for ins in TinselPCodeDisassembler.disassemble(cf.payload(chunk), 0, false, errs):
				if ins.opcode == TinselPCodeDisassembler.OP_LIBCALL and TinselDw1Library.name_of(ins.operand) == call:
					var key: String = prev.text().strip_edges() if prev != null else "?"
					hist[key] = int(hist.get(key, 0)) + 1
				prev = ins
	for k in hist: print("ARGS ", k, " x", hist[k])
	rm.free(); quit()
