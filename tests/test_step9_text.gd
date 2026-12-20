extends SceneTree
## Step 9: string table, fonts, tag labels, speech. Needs --data=<folder>.
var fails := 0
var checks := 0
func check(c: bool, msg: String) -> void:
	checks += 1
	if not c:
		fails += 1
		print("FAIL: ", msg)

func _run(rt: TinselSceneRuntime, n: int) -> void:
	for i in n: rt.tick()

func _kinds(rt: TinselSceneRuntime) -> Array:
	var out: Array = []
	for t in rt.host.text_items: out.append(t.kind)
	return out

func _initialize() -> void:
	var data := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--data="): data = a.substr(7)
	var rm := TinselResourceManager.new()
	if not rm.initialize(data):
		print("no data folder"); quit(2); return
	# --- string table
	var st := TinselStringTable.load_language(rm)
	check(st != null and st.chunk_count() == 108, "108 text chunks")
	check(st.get_text(3992) == "Wardrobe", "id 3992 = Wardrobe")
	check(st.get_text(3993) == "This soddin' thing hasn't got a doorknob!", "id 3993")
	check(st.get_text(4001) == "Door" and st.get_text(3974) == "Diploma", "RINCEROO tag labels (4001, 3974)")
	check(st.get_bytes(-1).is_empty() and st.get_bytes(9999999).is_empty(), "out-of-range ids are empty")
	check(st.get_text(1) == "Rincewind! Rincewind, wake up.", "id 1 = first intro line")
	var bad := 0
	for c in st.chunk_count():
		for s in st._chunk_strings(c):
			if s.size() > 255: bad += 1
	check(bad == 0, "all chunks parse")
	# --- fonts
	var tag_font := TinselFont.load_font(rm, 374748)
	var talk_font := TinselFont.load_font(rm, 375816)
	check(tag_font != null and talk_font != null, "both fonts load")
	check(tag_font.x_spacing == -1 and tag_font.y_spacing == 1 and tag_font.space_size == 4, "font header values")
	var ga := tag_font.glyph(65)
	check(ga != null and ga.width == 9 and ga.height == 9, "glyph 'A' is 9x9 (hObjImg is indexed by character code)")
	var lay := TinselTextLayout.layout(talk_font, st.get_bytes(3995), Color.WHITE)
	check(lay.image.get_width() > 60 and lay.image.get_height() >= 2 * talk_font.line_height, "two-line text lays out wider than 60 and 2 lines tall")
	# --- running scene
	var fi := -1
	for i in rm.handles.entries.size():
		if rm.handles.entries[i].name.to_upper() == "RINCEROO.SCN": fi = i
	var rt := TinselSceneRuntime.new()
	rt.start(rm, fi, 2)
	var h := rt.host
	check(h.tag_font_handle == 374748 and h.talk_font_handle == 375816, "game script declared both fonts")
	check(h.actor_colour.get(7) == Color8(125, 210, 250), "Rincewind's speech colour from ACTORATTR")
	_run(rt, 70)
	rt.pointer_move(200, 100)
	_run(rt, 3)
	check(_kinds(rt) == ["tag"], "pointing at a tag puts its label up: %s" % [_kinds(rt)])
	check(h.text_items.size() == 1 and h.text_items[0].top_left.x > 0, "tag label on screen")
	rt.pointer_move(5, 5)
	_run(rt, 2)
	check(h.text_items.is_empty(), "label goes when the cursor leaves")
	# LOOK -> walk over, then speech with control and tags off
	rt.pointer_move(150, 100)
	rt.pointer_click(TinselInteraction.Click.RIGHT)
	_run(rt, 40)
	check(_kinds(rt) == ["talk"], "talking: only the speech is up: %s" % [_kinds(rt)])
	check(not h.control_on and not h.tags_active, "control and tags are off while talking")
	var lead := h.movers.get_mover(-2)
	var talk_film: int = h.movers.talk_reel(lead, TinselMoverSystem.TF_NONE)
	check(lead.spec_reel and lead.last_film == talk_film and talk_film != 0, "Rincewind plays his talk reel")
	var talk_top := h.text_items[0].top_left.y if not h.text_items.is_empty() else 0
	check(talk_top >= 4 and talk_top < 200, "speech is on screen")
	_run(rt, 100)
	check(h.text_items.size() <= 1 and h.control_on and h.tags_active, "speech ends, control and tags return")
	check(lead.last_film != talk_film, "talk reel popped (back on his standing reel)")
	# a left click cuts speech short
	rt.pointer_move(150, 100)
	rt.pointer_click(TinselInteraction.Click.RIGHT)
	_run(rt, 25)
	check("talk" in _kinds(rt), "second LOOK talking")
	rt.pointer_click(TinselInteraction.Click.LEFT)
	_run(rt, 3)
	check(not ("talk" in _kinds(rt)) and h.control_on, "left click ends the speech")
	check(rt.faults().is_empty(), "no VM faults: %s" % [rt.faults()])
	# sweep: every scene runs 150 ticks without faults now that text exists
	var runs := 0
	var faulted: Array[String] = []
	for i in rm.handles.entries.size():
		var n: String = rm.handles.entries[i].name.to_upper()
		if not n.ends_with(".SCN") or n == "DW.SCN": continue
		var r := TinselSceneRuntime.new()
		if not r.start(rm, i, 1): continue
		_run(r, 150)
		runs += 1
		if not r.faults().is_empty(): faulted.append(n)
	check(faulted.is_empty(), "sweep faults: %s" % [faulted])
	print("sweep runs: ", runs)
	print("%d checks, %d failures" % [checks, fails])
	rm.free()
	quit(1 if fails else 0)
