extends SceneTree
## Step 11: scene changes (NEWSCENE, hooks, SAVESCENE/RESTORESCENE). Needs --data=<folder>.
var fails := 0
var checks := 0
func check(c: bool, msg: String) -> void:
	checks += 1
	if not c:
		fails += 1
		print("FAIL: ", msg)

var rm: TinselResourceManager

## Tiny p-code assembler: items are strings like "imm 123", "one", "zero", "lib NEWSCENE", "gstore 7", "gload 7", "halt".
func asm(items: Array) -> PackedByteArray:
	var b := PackedByteArray()
	for it in items:
		var p: PackedStringArray = str(it).split(" ")
		match p[0]:
			"halt": b.append(0)
			"zero": b.append(2)
			"one": b.append(3)
			"imm":
				b.append(1)
				var o := PackedByteArray([0, 0, 0, 0])
				o.encode_s32(0, int(p[1]))
				b.append_array(o)
			"lib":
				b.append(0x40 | 14)
				b.append(TinselDw1Library.index_of(p[1]))
			"gstore":
				b.append(0x40 | 12)
				b.append(int(p[1]))
	return b

func handle_of(scene: String) -> int:
	return rm.handles.find_by_name(scene) << 23

func first_entrance(scene: String) -> int:
	var info := TinselSceneLoader.load_scene_info(rm, rm.handles.find_by_name(scene))
	return info.entrances[0].number

func run_script(sess: TinselSession, items: Array, label := "test") -> TinselVmContext:
	var ctx := TinselVmContext.new(asm(items), label)
	sess.runtime.scheduler.add(ctx)
	return ctx

func ticks(sess: TinselSession, n: int) -> void:
	for i in n:
		sess.tick()

func _initialize() -> void:
	var data := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--data="): data = a.substr(7)
	rm = TinselResourceManager.new()
	if not rm.initialize(data):
		print("no data folder"); quit(2); return

	# ---- the new game starts where DW.SCN's master script says
	var req := TinselSession.find_start_request(rm)
	check(not req.is_empty() and TinselHandleTable.handle_index(req["scene"]) > 0, "start request found in DW.SCN: %s" % [req])
	var sess := TinselSession.new()
	check(sess.start_game(rm), "new game starts: %s" % [sess.errors])
	var first_name := sess.runtime.info.name
	check(first_name != "", "first scene is %s" % first_name)
	ticks(sess, 48)
	check(sess.runtime.faults().is_empty(), "no script faults in the first 2 seconds")
	check(sess.runtime.host.scene_request.is_empty(), "the master script's own NEWSCENE is not left as a pending request")

	# ---- NEWSCENE carries persistent state, replaces the scene
	var src := "RINCEROO.SCN"
	var dst := "ALSHOP.SCN"
	sess = TinselSession.new()
	check(sess.start(rm, rm.handles.find_by_name(src), 2), "start RINCEROO")
	var old_host := sess.runtime.host
	old_host.globals[5] = 77
	var base8: int = old_host.globals[8]
	old_host.held_object = 123
	old_host.inventory[1] = [11, 12]
	old_host.music.play(635944, true)
	var ctx := run_script(sess, ["imm %d" % handle_of(dst), "imm %d" % first_entrance(dst), "zero", "lib NEWSCENE", "imm 9", "gstore 8", "halt"])
	var seen_changes := []
	sess.scene_changed.connect(func(r): seen_changes.append(r.info.name))
	ticks(sess, 3)
	check(sess.runtime.info.name.to_upper().begins_with("ALSHOP"), "NEWSCENE switched to ALSHOP (now %s, errors %s)" % [sess.runtime.info.name, sess.errors])
	check(seen_changes == [sess.runtime.info.name], "scene_changed fired once")
	var nh := sess.runtime.host
	check(nh != old_host, "a new host")
	check(nh.globals[5] == 77, "globals carried")
	check(nh.held_object == 123 and nh.inventory[1] == [11, 12], "held object and inventory carried")
	check(nh.music == old_host.music and nh.music.is_playing(), "music player carried and still playing")
	check(old_host.globals[8] == base8, "the caller never ran past NEWSCENE in the discarded scene (g8=%s)" % old_host.globals[8])
	check(sess.saved == null, "nothing saved by a plain NEWSCENE")
	# the master script's declarations are in place in the new scene (lead actor exists)
	check(nh.movers.get_mover(TinselMoverSystem.LEAD_ACTOR) != null, "lead actor declared in the new scene")
	ticks(sess, 24)
	check(sess.runtime.faults().is_empty(), "new scene runs without faults")

	# ---- bad scene handle: stay put, script carries on
	sess = TinselSession.new()
	sess.start(rm, rm.handles.find_by_name(src), 2)
	run_script(sess, ["imm 0x7FFFFF00", "one", "zero", "lib NEWSCENE", "imm 5", "gstore 9", "halt"])
	ticks(sess, 4)
	check(sess.runtime.info.name.to_upper().begins_with("RINCEROO"), "invalid NEWSCENE leaves the scene alone")
	check(sess.runtime.host.globals[9] == 5, "and the calling script continues")
	check(not sess.errors.is_empty(), "error recorded: %s" % [sess.errors])

	# ---- SAVESCENE / RESTORESCENE
	var cut := "CUTALSHO.SCN"
	sess = TinselSession.new()
	sess.start(rm, rm.handles.find_by_name(src), 2)
	var orig := sess.runtime
	orig.host.globals[20] = 1
	var base7: int = orig.host.globals[7]
	run_script(sess, ["lib SAVESCENE", "imm %d" % handle_of(cut), "imm %d" % first_entrance(cut), "zero", "lib NEWSCENE", "imm 99", "gstore 7", "halt"], "caller")
	ticks(sess, 3)
	check(sess.runtime.info.name.to_upper().begins_with("CUTALSHO"), "cutscene started (%s)" % sess.runtime.info.name)
	check(sess.saved == orig, "original scene kept frozen")
	check(orig.host.globals[7] == base7, "caller is waiting inside NEWSCENE (g7=%s)" % orig.host.globals[7])
	var frozen_tick := orig.scheduler.tick_count
	ticks(sess, 10)
	check(orig.scheduler.tick_count == frozen_tick, "frozen scene does not run")
	sess.runtime.host.globals[30] = 5 # something the cutscene changes
	run_script(sess, ["lib RESTORESCENE", "halt"], "cut")
	ticks(sess, 2)
	check(sess.runtime == orig, "RESTORESCENE brings the original scene back")
	check(sess.saved == null, "saved slot emptied")
	ticks(sess, 3)
	check(orig.host.globals[7] == 99, "the caller continued after its NEWSCENE")
	check(orig.host.globals[30] == 5 and orig.host.globals[20] == 1, "globals from the cutscene kept, earlier ones intact")
	check(orig.faults().is_empty(), "no faults after restoring")
	# RESTORESCENE with nothing saved
	var nerr := sess.errors.size()
	run_script(sess, ["lib RESTORESCENE", "imm 3", "gstore 10", "halt"])
	ticks(sess, 3)
	check(sess.errors.size() == nerr + 1 and sess.runtime.host.globals[10] == 3, "RESTORESCENE with nothing saved is reported and does not hang")

	# ---- HOOKSCENE / UNHOOKSCENE / CLEARHOOKSCENE (tinsel.cpp: NEWSCENE goes to the HOOKED scene, the requested one waits for UNHOOKSCENE)
	sess = TinselSession.new()
	sess.start(rm, rm.handles.find_by_name(src), 2)
	run_script(sess, ["imm %d" % handle_of(dst), "imm %d" % first_entrance(dst), "zero", "lib HOOKSCENE", "halt"])
	ticks(sess, 2)
	check(sess.runtime.info.name.to_upper().begins_with("RINCEROO") and not sess.runtime.host.hook.is_empty(), "HOOKSCENE only records the destination")
	var third := "CAMERA.SCN"
	run_script(sess, ["imm %d" % handle_of(third), "imm %d" % first_entrance(third), "zero", "lib NEWSCENE", "halt"])
	ticks(sess, 3)
	check(sess.runtime.info.name.to_upper().begins_with("ALSHOP"), "NEWSCENE with a hook set goes to the hooked scene first")
	check(sess.runtime.host.hook.is_empty() and not sess.runtime.host.delayed_scene.is_empty(), "hook consumed, requested scene delayed")
	run_script(sess, ["lib UNHOOKSCENE", "halt"])
	ticks(sess, 3)
	check(sess.runtime.info.name.to_upper().begins_with("CAMERA"), "UNHOOKSCENE then goes to the delayed scene")
	run_script(sess, ["lib UNHOOKSCENE", "imm 4", "gstore 11", "halt"])
	ticks(sess, 3)
	check(sess.runtime.info.name.to_upper().begins_with("CAMERA") and sess.runtime.host.globals[11] == 4, "UNHOOKSCENE with nothing delayed does nothing")
	run_script(sess, ["imm %d" % handle_of(src), "imm 2", "zero", "lib HOOKSCENE", "lib CLEARHOOKSCENE", "halt"])
	ticks(sess, 2)
	check(sess.runtime.host.hook.is_empty(), "CLEARHOOKSCENE clears it")

	# ---- every scene file starts and runs a second without faults (entrance = its first)
	var names: Array = []
	for i in rm.handles.entries.size():
		var n: String = rm.handles.entries[i].name
		if n.to_upper().ends_with(".SCN") and n.to_upper() != "DW.SCN":
			names.append(i)
	var bad: Array = []
	var started := 0
	for fi in names:
		var info := TinselSceneLoader.load_scene_info(rm, fi)
		if info == null or info.entrances.is_empty():
			continue # not a playable scene (e.g. OBJECTS.SCN, data files)
		var s2 := TinselSession.new()
		if not s2.start(rm, fi, info.entrances[0].number):
			bad.append("%s: %s" % [rm.handles.entries[fi].name, s2.errors])
			continue
		started += 1
		for t in 24:
			s2.tick()
			if s2.runtime != null and not s2.runtime.faults().is_empty():
				break
		var f := s2.runtime.faults()
		if not f.is_empty():
			bad.append("%s: %s" % [rm.handles.entries[fi].name, f[0]])
	check(bad.is_empty(), "%d of %d scene files start and run 1 s cleanly; problems: %s" % [started, names.size(), bad.slice(0, 6)])
	print("step11: %d checks, %d failed" % [checks, fails])
	quit(0 if fails == 0 else 1)
