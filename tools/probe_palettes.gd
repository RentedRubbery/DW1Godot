extends SceneTree
## Research probe: for every image reachable from scene FILM operands, compare
## raw pixel index range with its palette size. Usage: -- --data=<folder>
func _initialize() -> void:
	var data := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--data="): data = a.substr(7)
	var rm := TinselResourceManager.new()
	rm.initialize(data)
	var seen_img := {}
	var n := 0; var past := 0; var below_ok := 0; var minhigh := 0
	var worst := []
	for fi in rm.handles.entries.size():
		if not rm.handles.entries[fi].name.to_upper().ends_with(".SCN"): continue
		var cf := rm.get_chunk_file(fi)
		if cf == null: continue
		var pc := cf.find_chunk(0x3334000A)
		if pc == null: continue
		var errs: Array[String] = []
		for ins in TinselPCodeDisassembler.disassemble(cf.payload(pc), 0, false, errs):
			if ins.opcode != 6: continue
			var film := TinselStructs.read_film(rm, ins.operand)
			if film == null: continue
			for reel in film.reels:
				var sc := TinselAnimScript.decode(rm, reel.script_handle)
				for fh in sc.frame_handles():
					for ih in TinselStructs.read_frame(rm, fh):
						if seen_img.has(ih): continue
						seen_img[ih] = true
						var hd := TinselStructs.read_image(rm, ih)
						if hd == null: continue
						var pal := TinselStructs.read_palette(rm, hd.palette_handle)
						if pal == null: continue
						var r := TinselImageDecoder.decode(rm, hd, pal)
						if r == null: continue
						n += 1
						if r.pixels_past_palette > 0:
							past += 1
							if worst.size() < 5: worst.append([rm.handles.entries[fi].name, "0x%08X" % ih, pal.num_colors, r.min_index, r.max_index])
						if r.max_index <= pal.num_colors: below_ok += 1
	print("images=%d  fit-in-palette=%d  exceed-palette=%d" % [n, below_ok, past])
	print("examples exceeding: ", worst)
	rm.free(); quit()
