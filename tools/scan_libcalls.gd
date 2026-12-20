extends SceneTree
## Counts library calls in every scene file's PCODE chunk(s) (linear decode).
##   godot --headless --path . --script res://tools/scan_libcalls.gd -- --data=<folder> [--calls=NEWSCENE,SAVESCENE]
func _initialize() -> void:
	var data := ""; var want := PackedStringArray(["NEWSCENE", "SAVESCENE", "RESTORESCENE", "PREPARESCENE", "HOOKSCENE", "UNHOOKSCENE", "CLEARHOOKSCENE", "CUTSCENE", "RESTORE_CUT", "RESTARTGAME", "QUITGAME", "CAMERA", "SCROLL", "NOSCROLL", "OFFSET", "ESCAPE", "ENABLEMENU", "RUNMODE", "HASRESTARTED"])
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--data="): data = a.substr(7)
		elif a.begins_with("--calls="): want = a.substr(8).split(",")
	var rm := TinselResourceManager.new()
	if not rm.initialize(data): print("open failed"); quit(1); return
	var totals := {}
	var per_scene := {}
	for fi in rm.handles.entries.size():
		var name: String = rm.handles.entries[fi].name
		if not name.to_upper().ends_with(".SCN"): continue
		var cf := rm.get_chunk_file(fi)
		if cf == null: continue
		for chunk in cf.chunks:
			if chunk.name != "PCODE": continue
			var code := cf.payload(chunk)
			var errs: Array[String] = []
			for ins in TinselPCodeDisassembler.disassemble(code, 0, false, errs):
				if ins.opcode == TinselPCodeDisassembler.OP_LIBCALL:
					var n := TinselDw1Library.name_of(ins.operand)
					if n in want:
						totals[n] = int(totals.get(n, 0)) + 1
						if not per_scene.has(n): per_scene[n] = {}
						per_scene[n][name] = int(per_scene[n].get(name, 0)) + 1
	for n in want:
		var scenes: Dictionary = per_scene.get(n, {})
		print("%-14s total %-4d scenes %d  %s" % [n, totals.get(n, 0), scenes.size(), (str(scenes.keys().slice(0, 14)) if scenes.size() <= 40 else "(many)")])
	rm.free(); quit()
