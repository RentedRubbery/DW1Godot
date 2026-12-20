extends SceneTree
## S65 (sheet addition 13): quitting from the menu plays one of Rincewind's goodbye lines first.
var failures := 0
func check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
	print(("ok   " if ok else "FAIL "), what)
func _initialize() -> void:
	var seen := {}
	var last := 0
	var repeats := 0
	for i in 200:
		var id := TinselAdditions.pick_goodbye()
		seen[id] = true
		if id == last:
			repeats += 1
		last = id
	check(seen.size() == TinselAdditions.GOODBYE_LINES.size(), "all %d lines get picked" % TinselAdditions.GOODBYE_LINES.size())
	check(repeats == 0, "never the same line twice in a row")
	var rm := TinselResourceManager.new()
	rm.initialize("data/DISCWLD")
	var s := TinselSession.new()
	s.start(rm, rm.handles.find_by_name("DUNGEON.SCN"), 1)
	for i in 5:
		s.tick()
	var rt = s.runtime
	var h = rt.host
	h.control_on = true
	var line := TinselAdditions.pick_goodbye()
	var ctx = rt.spawn_context(TinselAdditions.GOODBYE_SCRIPT, "goodbye", 0)
	check(ctx != null, "the goodbye script exists")
	var ticks := 0
	while ticks < 3000 and not ctx.is_finished():
		s.tick()
		ticks += 1
	check(ctx.is_finished(), "it finishes (%d ticks)" % ticks)
	var talked := false
	for l in h.trace:
		if ("TALK(0, text %d " % line) in str(l):
			talked = true
	check(talked, "Rincewind said line %d" % line)
	check(h.control_on, "control is back afterwards")
	TinselAdditions.off[TinselAdditions.GOODBYE_QUIT] = true
	check(rt.spawn_context(TinselAdditions.GOODBYE_SCRIPT, "goodbye", 0) == null, "switch off: no goodbye script")
	TinselAdditions.off.erase(TinselAdditions.GOODBYE_QUIT)
	print("TEST S65 OK" if failures == 0 else "TEST S65 FAIL (%d)" % failures)
	quit()
