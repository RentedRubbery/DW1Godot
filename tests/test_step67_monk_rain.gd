extends SceneTree
## S67: the monk's rain (CUTMONKC.SCN) stops at tick 450 instead of 821; off gives the original.
func _final_tick(on: bool) -> int:
	TinselAdditions.off.erase("monk_rain")
	if not on: TinselAdditions.off["monk_rain"] = true
	var rm := TinselResourceManager.new(); rm.initialize("data/DISCWLD")
	var s := TinselSession.new()
	s.start(rm, rm.handles.find_by_name("CUTMONKC.SCN"), 1)
	var h = s.runtime.host
	for i in 1100:
		s.tick()
		for l in h.trace:
			if "PLAY(0x41819850" in l:
				return int(l.substr(1, l.find("]") - 1))
	return -1
func _initialize() -> void:
	var a := _final_tick(true); var b := _final_tick(false)
	print("last film starts: on ", a, " off ", b)
	var ok := a >= 450 and a <= 460 and b >= 815 and b <= 830
	print("TEST S67 OK" if ok else "TEST S67 FAIL")
	quit()
