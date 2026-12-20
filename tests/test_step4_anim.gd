extends SceneTree

var fails := 0
var checks := 0

func check(c: bool, msg: String) -> void:
	checks += 1
	if not c:
		fails += 1
		print("FAIL: ", msg)

func _initialize() -> void:
	var data := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--data="):
			data = a.substr(7)
	var rm := TinselResourceManager.new()
	if not rm.initialize(data):
		print("cannot open data: ", rm.errors)
		quit(2); return
	_synthetic()
	_real_data(rm)
	_backgrounds(rm)
	print("%d checks, %d failures" % [checks, fails])
	rm.free()
	quit(1 if fails else 0)

func _synthetic() -> void:
	# build a script by hand through the stepper's input type
	var s := TinselAnimScript.new()
	var words := [[TinselAnimScript.Op.FRAME, 0x100, 0], [TinselAnimScript.Op.HFLIP, 0, 0],
		[TinselAnimScript.Op.ADJUSTXY, 3, -2], [TinselAnimScript.Op.FRAME, 0x200, 0],
		[TinselAnimScript.Op.HIDE, 0, 0], [TinselAnimScript.Op.JUMP, -8, 0]]
	var idx := 0
	for w in words:
		var ins := TinselAnimScript.Instr.new()
		ins.index = idx; ins.op = w[0]
		ins.arg_x = w[1]; ins.arg_y = w[2]
		if ins.op == TinselAnimScript.Op.FRAME:
			ins.frame_handle = w[1]; ins.arg_x = 0
		ins.next = idx + ins.words()
		if ins.op == TinselAnimScript.Op.JUMP:
			ins.next = idx + 1 + ins.arg_x
		s.instrs[idx] = ins
		idx += ins.words()
	check(idx == 9 - 0 or idx == 9, "synthetic script word count %d" % idx)
	var st := TinselAnimStepper.new(s, 2)
	check(st.advance_tick() and st.frame_handle == 0x100, "first tick shows frame 1")
	check(not st.advance_tick(), "rate 2: next tick does nothing")
	check(st.advance_tick() and st.frame_handle == 0x200 and st.flip_h and st.adjust_x == 3 and st.adjust_y == -2, "flip+adjust applied before frame 2")
	st.advance_tick()
	check(st.advance_tick() and st.hidden, "HIDE hides")
	st.advance_tick()
	check(st.advance_tick() and st.frame_handle == 0x100 and not st.hidden, "JUMP loops back to frame 1")
	check(TinselAnimStepper.rate_for_film(12) == 2 and TinselAnimStepper.rate_for_film(24) == 1, "rate_for_film")

func _film_handles(rm: TinselResourceManager) -> Array:
	var out: Array = []
	var seen := {}
	for fi in rm.handles.entries.size():
		var name: String = rm.handles.entries[fi].name
		if not name.to_upper().ends_with(".SCN"):
			continue
		var cf := rm.get_chunk_file(fi)
		if cf == null:
			continue
		var pc := cf.find_chunk(0x3334000A)
		if pc == null:
			continue
		var code := cf.payload(pc)
		var derrs: Array[String] = []
		var d := TinselPCodeDisassembler.disassemble(code, 0, false, derrs)
		for ins in d:
			if ins.opcode == 6 and not seen.has(ins.operand):
				seen[ins.operand] = true
				out.append(ins.operand)
	return out

func _real_data(rm: TinselResourceManager) -> void:
	var films := _film_handles(rm)
	check(films.size() > 2000, "found %d FILM operands" % films.size())
	var ok_films := 0
	var scripts := 0
	var frames := 0
	var bad := 0
	var op_counts := {}
	for h in films:
		var before := rm.errors.size()
		var film := TinselStructs.read_film(rm, h)
		if film == null or film.reels.is_empty():
			while rm.errors.size() > before:
				rm.errors.pop_back()
			bad += 1
			continue
		var plausible := true
		for reel in film.reels:
			if TinselHandleTable.handle_index(reel.script_handle) >= rm.handles.entries.size() or TinselHandleTable.handle_index(reel.mobj_handle) >= rm.handles.entries.size():
				plausible = false
		if not plausible:
			bad += 1
			continue
		ok_films += 1
		for reel in film.reels:
			var sc := TinselAnimScript.decode(rm, reel.script_handle)
			scripts += 1
			if not sc.errors.is_empty():
				check(false, "script 0x%08X: %s" % [reel.script_handle, sc.errors[0]])
			for k in sc.instrs:
				var o: int = sc.instrs[k].op
				op_counts[o] = op_counts.get(o, 0) + 1
				if o == TinselAnimScript.Op.FRAME:
					frames += 1
	print("films ok=%d unreadable-operands=%d scripts=%d frame-instrs=%d" % [ok_films, bad, scripts, frames])
	print("op counts: ", op_counts)
	check(ok_films > 2690, "most FILM operands are real films")
	check(bad <= 8, "few non-film operands (%d)" % bad)
	check(frames > 90000, "frame instruction count")
	check(not op_counts.has(TinselAnimScript.Op.CALL), "no CALL ops in real data")
	check(not op_counts.has(TinselAnimScript.Op.STOP), "no STOP ops in real data")

func _backgrounds(rm: TinselResourceManager) -> void:
	var scenes := 0
	var animated := 0
	var multi_piece := 0
	var hide_bgs := 0
	var shared := {}
	for fi in rm.handles.entries.size():
		var bg := TinselSceneLoader.load_background(rm, fi)
		if bg == null:
			continue
		scenes += 1
		var film := TinselStructs.read_film(rm, bg.film_handle)
		var player := TinselReelPlayer.for_film_reel(rm, film, 0)
		check(player != null, "%s: reel player" % bg.scene_name)
		if player == null:
			continue
		player.tick()
		var pieces := player.pieces()
		check(pieces.size() == bg.image_count, "%s: %d pieces vs %d images" % [bg.scene_name, pieces.size(), bg.image_count])
		if pieces.size() >= 1:
			check(pieces[0].top_left == bg.position, "%s: first piece position %s vs %s" % [bg.scene_name, pieces[0].top_left, bg.position])
			check(pieces[0].image.get_data() == bg.decoded.image.get_data(), "%s: first piece pixels equal static decode" % bg.scene_name)
		if pieces.size() > 1:
			multi_piece += 1
		var frames := TinselAnimScript.decode(rm, film.reels[0].script_handle).frame_handles()
		var uniq := {}
		for f in frames:
			uniq[f] = true
		if uniq.size() > 1:
			animated += 1
		if TinselAnimScript.decode(rm, film.reels[0].script_handle).count_op(TinselAnimScript.Op.HIDE) > 0:
			hide_bgs += 1
	print("backgrounds=%d animated(>1 distinct frame)=%d multi-piece=%d with HIDE=%d" % [scenes, animated, multi_piece, hide_bgs])
	check(scenes == 147, "147 backgrounds")
	check(animated == 0 and multi_piece == 0 and hide_bgs == 0, "all backgrounds are one static piece")
	# RINCEROO film 0x09052288: Rincewind + Luggage drawn as one wide image, 20 distinct frames
	var film := TinselStructs.read_film(rm, 0x09052288)
	var pl := TinselReelPlayer.for_film_reel(rm, film, 0)
	var distinct := {}
	var max_pieces := 0
	for t in 400:
		if pl.tick() and pl.is_visible():
			distinct[pl.stepper.frame_handle] = true
			max_pieces = maxi(max_pieces, pl.pieces().size())
		if pl.stepper.finished:
			break
	check(distinct.size() == 20, "RINCEROO film 0x09052288 has 20 distinct frames (%d)" % distinct.size())
	check(max_pieces == 1, "that film's frames are single-image (%d)" % max_pieces)
