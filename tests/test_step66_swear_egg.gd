extends SceneTree
## S66 (sheet addition 8): the swear easter egg in FINALE: ACTION spots 1-4 in order, then LOOK at spot 5.
var failures := 0
var s: TinselSession
var rt
var h
func check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
	print(("ok   " if ok else "FAIL "), what)
func poly_of(tag_id: int) -> int:
	for p in rt.info.polygons:
		if p.type == 6 and p.id == tag_id:
			return p.index
	return -1
func run(tag_id: int, ev: int) -> Array:
	## sends the event, lets the script run to its end; returns the trace lines it produced
	var before: int = h.trace.size()
	var ctx = rt.interaction.run_poly(poly_of(tag_id), ev)
	var n := 0
	while n < 6000 and ctx != null and not ctx.is_finished():
		s.tick()
		n += 1
	var out: Array = []
	for i in range(before, h.trace.size()):
		out.append(str(h.trace[i]))
	return out
func says_egg(lines: Array) -> bool:
	for l in lines:
		if ("TALK(0, text %d " % TinselAdditions.SWEAR_LINE) in l:
			return true
	return false
## What name the pointer shows over a spot: the text id, or -1 for no name at all.
func label_of(tag_id: int) -> int:
	h.printed_tag = {}
	run(tag_id, 0)
	if h.printed_tag.is_empty():
		return -1
	var t: int = h.printed_tag.get("text", 0)
	return t if t != 0 else rt.info.polygons[poly_of(tag_id)].tag_text
func fresh() -> void:
	var rm := TinselResourceManager.new()
	rm.initialize("data/DISCWLD")
	s = TinselSession.new()
	s.start(rm, rm.handles.find_by_name("FINALE.SCN"), 1)
	for i in 5:
		s.tick()
	rt = s.runtime
	h = rt.host
	h.control_on = true
	TinselAdditions.swear_state = 0
func _initialize() -> void:
	fresh()
	check(rt.info.polygons.size() == 23, "FINALE now has 23 polygons (18 + 5)")
	var ok_ids := true
	for i in rt.info.polygons.size():
		if rt.info.polygons[i].index != i:
			ok_ids = false
	check(ok_ids, "polygon indexes are still 0..22")
	check(poly_of(601) < poly_of(593) and poly_of(605) < poly_of(533), "the five spots come before the other tags (found first)")
	var sp: Array = TinselAdditions.SWEAR_SPOTS
	var ids := [601, 602, 603, 604, 605]
	var all_hit := true
	for n in 5:
		var hit: int = rt.interaction.hit_test(sp[n].x, sp[n].y)
		if hit < 0 or rt.info.polygons[hit].id != ids[n]:
			all_hit = false
			print("   spot ", n + 1, " at ", sp[n], " hit polygon ", hit)
	check(all_hit, "a click on each spot's pixel finds that spot, not the Crowd")
	var away: int = rt.interaction.hit_test(sp[0].x + 5, sp[0].y)
	check(away >= 0 and not (rt.info.polygons[away].id in ids), "a few pixels away it is not a spot any more")
	# the hover name: the spot needed next shows nothing, the others say Crowd
	check(label_of(605) == 4287, "hover: spot 5 says Crowd until the sequence is done")
	check(label_of(601) == -1, "hover: the next spot (1) shows no name (the Crowd label disappears)")
	check(label_of(602) == 4287, "hover: spot 2 still says Crowd")
	check(not says_egg(run(605, 3)), "LOOK at spot 5 too early: nothing")
	# wrong order, then a stray walk-to
	run(602, 2); run(603, 2); run(604, 2)
	check(not says_egg(run(605, 3)), "wrong order does not trigger it")
	run(601, 2); run(602, 2); run(603, 1); run(604, 2)
	check(not says_egg(run(605, 3)), "a stray walk-to in the middle resets it")
	# the right order
	run(601, 2)
	check(TinselAdditions.swear_state == 1, "step 1 counted")
	check(label_of(601) == 4287, "hover: spot 1 says Crowd once it is done")
	check(label_of(602) == -1, "hover: spot 2 is the one that is blank now")
	run(602, 2); run(603, 2); run(604, 2)
	check(TinselAdditions.swear_state == 4, "four steps counted")
	check(label_of(605) == 3, "spot 5 now reads text 3, Fascinating...")
	var egg := run(605, 3)
	check(says_egg(egg), "LOOK at spot 5: Rincewind says text 5931")
	check(h.control_on, "control is back afterwards")
	check(TinselAdditions.swear_state == 0, "the sequence is reset (repeatable)")
	run(601, 2); run(602, 2); run(603, 2); run(604, 2)
	check(says_egg(run(605, 3)), "second run works too")
	# the real crowd is untouched
	check(not says_egg(run(533, 3)) and TinselAdditions.swear_state == 0, "the Crowd's own look is the normal script")
	# switch off
	TinselAdditions.off[TinselAdditions.SWEAR_EGG] = true
	fresh()
	check(rt.info.polygons.size() == 18 and poly_of(601) < 0, "switch off: back to the original 18 polygons")
	print("TEST S66 OK" if failures == 0 else "TEST S66 FAIL (%d)" % failures)
	quit()
