extends SceneTree
## S69: the title no longer starts the idle credits; ENDGAME's own hand-off to CREDITS.SCN starts the new credits.
var fails := 0
func check(c: bool, m: String) -> void:
	print(("ok   " if c else "FAIL ") + m)
	if not c: fails += 1
func _initialize() -> void:
	var rm := TinselResourceManager.new(); rm.initialize("data/DISCWLD")
	for on in [true, false]:
		TinselAdditions.off.erase("credits_sequence")
		if not on: TinselAdditions.off["credits_sequence"] = true
		var s := TinselSession.new()
		s.start(rm, rm.handles.find_by_name("TITLE.SCN"), 1)
		var left := false
		for i in 1500:
			s.tick()
			if s.runtime.info.name.to_upper() != "TITLE.SCN":
				left = true
				break
		check(left != on, "title screen idle for 1500 ticks: addition %s -> %s" % ["on" if on else "off", "stays on the title" if on else "old credits start"])
	TinselAdditions.off.erase("credits_sequence")
	var s2 := TinselSession.new()
	s2.start(rm, rm.handles.find_by_name("ENDGAME.SCN"), 5)
	var started := false
	for i in 6000:
		s2.tick()
		if s2.credits != null and s2.credits.active:
			started = true
			break
	check(started, "ENDGAME's NEWSCENE to CREDITS.SCN starts the new credits")
	print("TEST S69 OK" if fails == 0 else "TEST S69 FAIL")
	quit()
