extends SceneTree
## Renders the distinct frames of one film reel into a contact-sheet PNG.
##   godot --headless --path . --script res://tools/render_film.gd -- \
##       --data=<folder> --film=0x09052AB8 [--reel=0] [--out=film.png] [--max=48]
## --find-multi lists up to 10 films whose reel has frames with >1 image piece.
const CELL_PAD := 4

func _initialize() -> void:
	var data := ""; var film_h := -1; var reel_i := 0; var out_path := "film.png"
	var max_frames := 48; var find_multi := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--data="): data = a.substr(7)
		elif a.begins_with("--film="): film_h = a.substr(7).hex_to_int()
		elif a.begins_with("--reel="): reel_i = int(a.substr(7))
		elif a.begins_with("--out="): out_path = a.substr(6)
		elif a.begins_with("--max="): max_frames = int(a.substr(6))
		elif a == "--find-multi": find_multi = true
	var rm := TinselResourceManager.new()
	if not rm.initialize(data):
		print(rm.errors); quit(2); return
	if find_multi:
		_find_multi(rm); quit(); return
	var film := TinselStructs.read_film(rm, film_h)
	if film == null:
		print("not a film"); quit(1); return
	var player := TinselReelPlayer.for_film_reel(rm, film, reel_i)
	if player == null:
		print("no such reel"); quit(1); return
	var frames: Array = [] # each: Array of Piece
	var seen := {}
	for t in 2000:
		if player.tick():
			var key := player.stepper.frame_handle if player.is_visible() else -1
			if not seen.has(key):
				seen[key] = true
				frames.append(player.pieces())
				if frames.size() >= max_frames: break
		if player.stepper.finished: break
	print("film 0x%08X reel %d: %d distinct frames" % [film_h, reel_i, frames.size()])
	if frames.is_empty():
		quit(); return
	# common bounding box
	var box := Rect2i()
	var first := true
	for pcs in frames:
		for p in pcs:
			var r := Rect2i(p.top_left, p.image.get_size())
			box = r if first else box.merge(r)
			first = false
	var cols := mini(frames.size(), 8)
	var rows := (frames.size() + cols - 1) / cols
	var sheet := Image.create(cols * (box.size.x + CELL_PAD), rows * (box.size.y + CELL_PAD), false, Image.FORMAT_RGBA8)
	sheet.fill(Color(0.2, 0.2, 0.25))
	for i in frames.size():
		var cx := (i % cols) * (box.size.x + CELL_PAD)
		var cy := (i / cols) * (box.size.y + CELL_PAD)
		for p in frames[i]:
			var src: Image = p.image
			sheet.blend_rect(src, Rect2i(Vector2i.ZERO, src.get_size()), Vector2i(cx, cy) + p.top_left - box.position)
	sheet.save_png(out_path)
	print("wrote ", out_path, " ", sheet.get_size())
	rm.free(); quit()

func _find_multi(rm: TinselResourceManager) -> void:
	var found := 0
	var seen := {}
	for fi in rm.handles.entries.size():
		if not rm.handles.entries[fi].name.to_upper().ends_with(".SCN"): continue
		var cf := rm.get_chunk_file(fi)
		if cf == null: continue
		var pc := cf.find_chunk(0x3334000A)
		if pc == null: continue
		var errs: Array[String] = []
		for ins in TinselPCodeDisassembler.disassemble(cf.payload(pc), 0, false, errs):
			if ins.opcode != 6 or seen.has(ins.operand): continue
			seen[ins.operand] = true
			var film := TinselStructs.read_film(rm, ins.operand)
			if film == null: continue
			for ri in film.reels.size():
				var sc := TinselAnimScript.decode(rm, film.reels[ri].script_handle)
				var fr := sc.frame_handles()
				if fr.size() < 6: continue
				var n := TinselStructs.read_frame(rm, fr[0]).size()
				if n > 1:
					print("%s film 0x%08X reel %d: %d frames, %d pieces in frame 0" % [rm.handles.entries[fi].name, ins.operand, ri, fr.size(), n])
					found += 1
					break
			if found >= 10: return
