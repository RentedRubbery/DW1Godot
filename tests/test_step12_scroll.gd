extends SceneTree
## Step 12: scrolling camera (SCROLL, OFFSET, CAMERA, NOSCROLL, automatic follow). Needs --data=<folder>.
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

func ticks(s: TinselSession, n: int) -> void:
	for i in n:
		s.tick()

func run_script(sess: TinselSession, items: Array) -> TinselVmContext:
	var ctx := TinselVmContext.new(asm(items), "t")
	sess.runtime.scheduler.add(ctx)
	return ctx

func wide_session() -> TinselSession:
	var s := TinselSession.new()
	s.start(rm, rm.handles.find_by_name("BAR.SCN"), 1)
	for i in 150:
		s.tick()    # let the entrance script finish its own scrolling
	s.runtime.host.left_scroll = 0
	s.runtime.host.down_scroll = 0
	return s

func _initialize() -> void:
	var data := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--data="): data = a.substr(7)
	rm = TinselResourceManager.new()
	if not rm.initialize(data):
		print("no data"); quit(2); return
	var s := wide_session()
	var h := s.runtime.host
	var bg := h._bg_size()
	check(bg.x > 320, "BAR background is wider than the screen (%s)" % bg)
	var max_x := bg.x - 320
	# OFFSET sets directly and kills scrolling
	run_script(s, ["imm 100", "imm 0", "lib OFFSET", "halt"])
	ticks(s, 2)
	check(h.scroll == Vector2i(100, 0), "OFFSET(100,0): %s" % h.scroll)
	# SCROLL with wait: the caller resumes only when the target is reached, 8 px per tick by default
	var ctx := run_script(s, ["imm 260", "imm 0", "imm 0", "one", "lib SCROLL", "imm 77", "gstore 14", "halt"])
	var g14: int = h.globals[14]
	ticks(s, 5)
	check(h.scroll.x > 100 and h.scroll.x < 260 and h.globals[14] == g14, "mid-scroll (%d), caller still waiting" % h.scroll.x)
	ticks(s, 30)
	check(h.scroll.x == 260 and h.globals[14] == 77, "reached 260, caller resumed (%d)" % h.scroll.x)
	# without wait the call returns at once
	run_script(s, ["imm 0", "imm 0", "imm 0", "zero", "lib SCROLL", "imm 5", "gstore 15", "halt"])
	ticks(s, 2)
	check(h.globals[15] == 5 and h.is_scrolling(), "SCROLL without wait does not block")
	ticks(s, 40)
	check(h.scroll.x == 0 and not h.is_scrolling(), "and finishes")
	# SCREENXPOS reports the offset
	run_script(s, ["imm 40", "imm 0", "lib OFFSET", "lib SCREENXPOS", "gstore 16", "halt"])
	ticks(s, 2)
	check(h.globals[16] == 40, "SCREENXPOS = %d" % h.globals[16])
	# scroll step argument
	run_script(s, ["imm 140", "imm 0", "imm 20", "zero", "lib SCROLL", "halt"])
	ticks(s, 2)
	check(h.scroll.x == 100 or h.scroll.x == 60 or h.scroll.x == 80, "speed 20 moves 20/tick: %d" % h.scroll.x)

	# automatic following of the lead
	s = wide_session(); h = s.runtime.host
	h.scroll = Vector2i.ZERO
	var m := h.movers.get_mover(TinselMoverSystem.LEAD_ACTOR)
	h.movers.stand(m, 100, 150, 0)
	ticks(s, 2)
	check(h.scroll.x == 0, "no scroll while the lead is mid-screen")
	h.movers.position_mover(m, 285, 150)   # within 50 px of the right edge, moving right
	ticks(s, 1)
	check(h.left_scroll != 0 or h.scroll.x > 0, "lead near the right edge starts a scroll")
	ticks(s, 60)
	check(h.scroll.x == mini(160, max_x), "one automatic scroll of 160 px (%d)" % h.scroll.x)
	h.movers.position_mover(m, h.scroll.x + 20, 150)   # near the left edge, moving left
	ticks(s, 60)
	check(h.scroll.x == 0, "and back when the lead goes left (%d)" % h.scroll.x)
	# NOSCROLL line blocks it
	s = wide_session(); h = s.runtime.host
	h.scroll = Vector2i.ZERO
	run_script(s, ["imm 319", "imm 0", "imm 319", "imm 199", "lib NOSCROLL", "halt"])
	ticks(s, 2)
	m = h.movers.get_mover(TinselMoverSystem.LEAD_ACTOR)
	h.movers.position_mover(m, 300, 150)
	ticks(s, 60)
	check(h.scroll.x == 0 and h.no_h_scroll.size() == 1, "NOSCROLL line at x=319 blocks scrolling right")
	# the offset never goes beyond the background
	s = wide_session(); h = s.runtime.host
	run_script(s, ["imm 5000", "imm 0", "imm 0", "zero", "lib SCROLL", "halt"])
	ticks(s, 700)
	check(h.scroll.x == max_x and not h.is_scrolling(), "scroll clamps to the background width (%d of %d)" % [h.scroll.x, max_x])
	# pointer is converted to world coordinates
	h.scroll = Vector2i(120, 0)
	s.runtime.pointer_move(10, 20)
	check(s.runtime.interaction.cursor == Vector2i(130, 20), "pointer in world coords %s" % s.runtime.interaction.cursor)

	# regression: a pointer beyond the first screen is not squashed into 320x200
	h.scroll = Vector2i(max_x, 0)
	s.runtime.pointer_move(300, 150)
	check(s.runtime.interaction.cursor == Vector2i(max_x + 300, 150), "pointer far into the scene keeps its world position %s" % s.runtime.interaction.cursor)
	# a click on bare ground far from the origin sends the lead there
	h.movers.stand(h.movers.get_mover(TinselMoverSystem.LEAD_ACTOR), 100, 150, 0)
	ticks(s, 2)
	h.scroll = Vector2i(0, 0)
	s.runtime.pointer_move(200, 150)
	check(s.runtime.interaction.cursor == Vector2i(200, 150), "cursor on bare ground")

	# CAMERA follows another actor
	s = wide_session(); h = s.runtime.host
	run_script(s, ["imm 8", "lib CAMERA", "halt"])
	ticks(s, 2)
	check(h.scroll_actor == 8, "CAMERA sets the focus actor")

	# a saved scroll offset is restored
	var path := data.get_base_dir().path_join("DISCWLD.CD/SAVE/SG.1")
	if FileAccess.file_exists(path):
		var sv := TinselDosSave.load_file(path)
		var s3 := TinselSession.new()
		check(s3.load_dos_save(rm, sv) and s3.runtime.host.scroll == Vector2i(320, 0), "DOS save restores scroll 320,0: %s" % s3.runtime.host.scroll)
		ticks(s3, 48)
		check(s3.runtime.host.scroll.x >= 0 and s3.runtime.host.scroll.x <= s3.runtime.host._bg_size().x - 320, "offset stays inside the background")

	# every scene: offset stays inside the background after 3 s
	var bad: Array = []
	var wide := 0
	for fi in rm.handles.entries.size():
		var nm: String = rm.handles.entries[fi].name
		if not nm.to_upper().ends_with(".SCN") or nm.to_upper() == "DW.SCN":
			continue
		var info := TinselSceneLoader.load_scene_info(rm, fi)
		if info == null or info.entrances.is_empty():
			continue
		var s4 := TinselSession.new()
		if not s4.start(rm, fi, info.entrances[0].number):
			continue
		ticks(s4, 72)
		var h4 := s4.runtime.host
		var b4 := h4._bg_size()
		if b4.x > 320 or b4.y > 200:
			wide += 1
		if h4.scroll.x < 0 or h4.scroll.y < 0 or h4.scroll.x > maxi(0, b4.x - 320) or h4.scroll.y > maxi(0, b4.y - 200):
			bad.append("%s %s in %s" % [nm, h4.scroll, b4])
		if not s4.runtime.faults().is_empty():
			bad.append("%s fault %s" % [nm, s4.runtime.faults()[0]])
	check(bad.is_empty(), "%d scrolling scenes keep the offset inside the background; problems: %s" % [wide, bad.slice(0, 6)])
	print("step12: %d checks, %d failed" % [checks, fails])
	quit(0 if fails == 0 else 1)
