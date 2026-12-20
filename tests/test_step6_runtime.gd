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
		print("no data folder"); quit(2); return
	_rinceroo(rm)
	_sweep(rm)
	print("%d checks, %d failures" % [checks, fails])
	rm.free()
	quit(1 if fails else 0)

func _file(rm: TinselResourceManager, scene_name: String) -> int:
	for i in rm.handles.entries.size():
		if rm.handles.entries[i].name.to_upper() == scene_name + ".SCN":
			return i
	return -1

func _compose(rt: TinselSceneRuntime) -> Image:
	var img := Image.create(320, 200, false, Image.FORMAT_RGBA8)
	img.fill(Color.BLACK)
	for o in rt.host.draw_list():
		for p in o.player.pieces():
			img.blend_rect(p.image, Rect2i(Vector2i.ZERO, p.image.get_size()), p.top_left)
	return img

func _rinceroo(rm: TinselResourceManager) -> void:
	var fi := _file(rm, "RINCEROO")
	var rt := TinselSceneRuntime.new()
	check(rt.start(rm, fi, 1), "RINCEROO entrance 1 starts: %s" % rt.errors)
	rt.tick()
	var h := rt.host
	check(h.background != null and h.background.film_handle == 0x09052AB8, "BACKGROUND film from the scene script")
	# the background object composes exactly like the static background decode
	var bg := TinselSceneLoader.load_background(rm, fi)
	var bp := h.background.player.pieces()
	check(bp.size() == 1 and bp[0].top_left == bg.position and bp[0].image.get_data() == bg.decoded.image.get_data(), "runtime background == static decode")
	check(h.actor_alive.get(345, true) == false, "KILLACTOR(345) from the entrance script")
	check(h.tag_enabled.get(551, true) == false, "KILLTAG(551) from the entrance script")
	check(h.objects.size() == 9, "9 film objects after tick 1: 5 scene + 4 for the lead/walking-actor movers (%d)" % h.objects.size())
	check(h.midi_handle == 635944, "PLAYMIDI recorded")
	# Z/draw order is stable: background first
	var first_visible: TinselFilmObject = null
	for o in h.draw_list():
		if not o.is_mover:
			first_visible = o; break
	check(first_visible == h.background, "background draws first (hidden movers sit at z=-1)")
	# the intro runs WAITFRAME(7, n) gates: they must open as the film advances
	for t in 300:
		rt.tick()
	check(rt.faults().is_empty(), "no VM faults in 300 ticks: %s" % [rt.faults()])
	check(h.samples_played.count(6002) >= 4, "entrance script reached its PLAYSAMPLE(6002) calls (%d)" % h.samples_played.count(6002))
	# deterministic render of tick 1 for regression
	var rt2 := TinselSceneRuntime.new()
	rt2.start(rm, fi, 1)
	rt2.tick()
	var img := _compose(rt2)
	var md5 := img.get_data().hex_encode().md5_text()
	print("RINCEROO entrance 1 tick 1 render md5: ", md5)
	check(not img.get_data().is_empty(), "render produced an image")
	rt2 = null

func _sweep(rm: TinselResourceManager) -> void:
	var scenes := 0
	var runs := 0
	var faulted: Array[String] = []
	var load_errors: Array[String] = []
	var no_bg := 0
	for fi in rm.handles.entries.size():
		if not rm.handles.entries[fi].name.to_upper().ends_with(".SCN"):
			continue
		var info := TinselSceneLoader.load_scene_info(rm, fi)
		if info == null:
			continue
		scenes += 1
		for e in info.entrances:
			var rt := TinselSceneRuntime.new()
			if not rt.start(rm, fi, e.number):
				load_errors.append("%s/%d: %s" % [info.name, e.number, rt.errors])
				continue
			runs += 1
			for t in 40:
				rt.tick()
			for f in rt.faults():
				faulted.append(f)
			if rt.host.background == null:
				no_bg += 1
	print("scene runs: %d entrances in %d scenes; %d faults; %d load errors; %d without a background" % [runs, scenes, faulted.size(), load_errors.size(), no_bg])
	for f in faulted.slice(0, 10):
		print("  fault: ", f)
	for f in load_errors.slice(0, 10):
		print("  load: ", f)
	check(runs > 150, "ran %d entrances" % runs)
	check(faulted.is_empty(), "no VM faults across all scene entrances")
	check(load_errors.is_empty(), "every entrance loads")
