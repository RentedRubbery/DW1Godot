extends SceneTree
## S63 (sheet addition 1): the third dungeon cell.
var failures := 0
func check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
	print(("ok   " if ok else "FAIL "), what)
func _initialize() -> void:
	var rm := TinselResourceManager.new()
	rm.initialize("data/DISCWLD")
	var s := TinselSession.new()
	s.start(rm, rm.handles.find_by_name("DUNGEON.SCN"), 1)
	for i in 5:
		s.tick()
	var rt = s.runtime
	var h = rt.host
	check(rt.info.polygons.size() == 26, "the Dungeon now has 26 polygons")
	var hit: int = rt.interaction.hit_test(540, 110)
	check(hit == 25, "a click inside the corners finds the new polygon")
	check(h.strings.get_text(rt.info.polygons[hit].tag_text) == "Cell", "it is named Cell")
	check(h.strings.get_text(900001) == "Hello.", "new line 1 has words")
	check(h.strings.get_bytes(900002).count(10) == 2, "line 2 has two line breaks")
	h.control_on = true
	var ctx = rt.interaction.run_poly(hit, 2)
	var ticks := 0
	var ever_unlocked := false
	var cell_line_seen := false
	while ticks < 6000 and not ctx.is_finished():
		s.tick()
		ticks += 1
		var talking := false
		for l in h.trace:
			if "TALK(" in str(l):
				talking = true
				break
		if talking and not ctx.is_finished() and h.control_on:
			ever_unlocked = true # once the talking has begun, the player must never be free
		if h.talk_colour == TinselAdditions.EXTRA_ACTOR_COLOURS[TinselAdditions.CELL_SPEAKER]:
			cell_line_seen = true
	check(not ever_unlocked, "the player stays locked out during the whole conversation")
	check(cell_line_seen, "the cell's lines use the new actor colour")
	check(h.control_on, "control is handed back at the end")
	check(ctx.is_finished(), "the conversation finishes (%d ticks)" % ticks)
	var said: Array = []
	for line in h.trace:
		if "poly 25" in str(line) or "TALK" in str(line) or "PRINT" in str(line):
			print("  ", line)
	TinselAdditions.off[TinselAdditions.DUNGEON_CELL_LABEL] = true
	var s2 := TinselSession.new()
	s2.start(rm, rm.handles.find_by_name("DUNGEON.SCN"), 1)
	for i in 5:
		s2.tick()
	check(s2.runtime.info.polygons.size() == 25, "switch off: back to 25 polygons")
	print("TEST S63 OK" if failures == 0 else "TEST S63 FAIL (%d)" % failures)
	quit()
