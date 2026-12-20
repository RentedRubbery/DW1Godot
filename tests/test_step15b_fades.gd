extends SceneTree
## Step 15b: scene-change fades (ScummVM faders.cpp tables). Needs --data=<folder>.
var fails := 0
var checks := 0
func check(c: bool, msg: String) -> void:
	checks += 1
	if not c:
		fails += 1
		print("FAIL: ", msg)

var rm: TinselResourceManager

func make(mode: int, hold: int) -> TinselSession:
	var s := TinselSession.new()
	s.fade_mode = mode
	s.hold_ticks = hold
	s.start(rm, rm.handles.find_by_name("RINCEROO.SCN"), 2)
	for i in 30:
		s.tick()
	return s

func request(s: TinselSession, transition: int) -> void:
	var fi := rm.handles.find_by_name("UNSEEN.SCN")
	s.runtime.host.scene_request = {"scene": fi << 23, "entrance": 1, "transition": transition}

func _initialize() -> void:
	var data := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--data="): data = a.substr(7)
	rm = TinselResourceManager.new()
	if not rm.initialize(data):
		print("no data"); quit(2); return

	# off: instant, as before
	var s := make(TinselSession.FadeMode.OFF, 3)
	request(s, 0)
	s.tick()
	check(s.changes.size() == 1 and not s.is_fading() and s.brightness == 1.0, "fades off: instant change")

	# transition 1 = cut: instant even with fades on
	s = make(TinselSession.FadeMode.FAST, 3)
	request(s, TinselSession.TRANS_CUT)
	s.tick()
	check(s.changes.size() == 1 and not s.is_fading() and s.brightness == 1.0, "TRANS_CUT is an instant cut")

	# fast fade, hold 3: out 6 steps, change at black, hold 3, in 7 steps
	s = make(TinselSession.FadeMode.FAST, 3)
	var old_rt := s.runtime
	request(s, 0)
	s.tick() # the tick in which the script asked; the fade starts
	check(s.is_fading() and s.phase == TinselSession.Phase.OUT and s.changes.is_empty(), "request starts a fade out; scene not changed yet")
	var frozen_tick := old_rt.scheduler.tick_count
	var seen: Array = []
	var changed_at := -1
	for i in 6:
		s.tick()
		seen.append(snappedf(s.brightness, 0.001))
		if changed_at < 0 and not s.changes.is_empty():
			changed_at = i
	check(seen == [snappedf(0xd000 / 65536.0, 0.001), snappedf(0xa000 / 65536.0, 0.001), snappedf(0x7000 / 65536.0, 0.001), snappedf(0x4000 / 65536.0, 0.001), snappedf(0x1000 / 65536.0, 0.001), 0.0], "fast out multipliers match faders.cpp: %s" % [seen])
	check(old_rt.scheduler.tick_count == frozen_tick, "the old scene is held still while fading out")
	check(changed_at == 5 and s.runtime != old_rt, "scene changes on the last (black) step")
	check(s.phase == TinselSession.Phase.HOLD, "then a black hold")
	var holds := 0
	while s.phase == TinselSession.Phase.HOLD:
		check(s.brightness == 0.0, "black during the hold")
		s.tick()
		holds += 1
	check(holds == 3, "hold lasts 3 ticks, got %d" % holds)
	var new_tick := s.runtime.scheduler.tick_count
	var ups: Array = []
	var n := 0
	while s.is_fading() and n < 40:
		s.tick()
		ups.append(snappedf(s.brightness, 0.001))
		n += 1
	check(ups.size() == 7 and ups[0] == 0.0 and ups[6] == 1.0 and ups[1] < ups[2], "fast in: 7 rising steps, got %s" % [ups])
	check(s.brightness == 1.0 and s.runtime.scheduler.tick_count > new_tick, "fully bright again; the new scene ran while fading in")

	# medium tables
	s = make(TinselSession.FadeMode.MEDIUM, 0)
	request(s, 2)
	s.tick()
	var steps_out := 0
	while s.phase == TinselSession.Phase.OUT:
		s.tick()
		steps_out += 1
	var steps_in := 0
	while s.is_fading():
		s.tick()
		steps_in += 1
	check(steps_out == 10 and steps_in == 11, "medium fade: 10 steps out, 11 in (%d, %d)" % [steps_out, steps_in])

	# RESTORESCENE fades too
	s = make(TinselSession.FadeMode.FAST, 0)
	s.runtime.host.save_requested = true
	request(s, 1)
	s.tick()
	check(s.saved != null and s.changes.size() == 1, "SAVESCENE + cut keeps the old scene frozen")
	s.runtime.host.restore_requested = true
	s.tick()
	check(s.phase == TinselSession.Phase.OUT, "RESTORESCENE starts a fade out")
	var guard := 0
	while s.is_fading() and guard < 60:
		s.tick()
		guard += 1
	check(not s.is_fading() and s.saved == null and s.runtime.info.name.to_upper().begins_with("RINCEROO"), "thawed scene is back after the fade")

	# first picture fades in from black
	s = make(TinselSession.FadeMode.FAST, 3)
	s.begin_fade_in()
	check(s.brightness == 0.0 and s.phase == TinselSession.Phase.IN, "begin_fade_in starts from black")
	print("checks %d, failures %d" % [checks, fails])
	quit(1 if fails > 0 else 0)
