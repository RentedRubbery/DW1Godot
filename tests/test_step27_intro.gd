extends SceneTree
## Step 27: intro music no longer restarted at every scene change; PLAYMIDI restarts (ScummVM); scene-change latency holds the old picture.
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
		if a.begins_with("--data="): data = a.substr(7)
	var rm := TinselResourceManager.new()
	if not rm.initialize(data):
		print("no data folder"); quit(2); return
	# PLAYMIDI of the tune that is already playing restarts it (ScummVM PlayMidiSequence has no same-tune check)
	var m := TinselMusic.new(rm)
	var synth := TinselMidiSynth.new()
	m.synth = synth
	m.play(414762, true)
	for i in 48: m.tick()
	m.play(414762, true)
	check(m.elapsed_ticks == 0.0, "same tune asked for again starts from the top")
	# a scene change does not restart the synth's tune
	var audio := TinselAudioSystem.new()
	var rt := TinselSceneRuntime.new()
	rt.start(rm, rm.handles.find_by_name("MONK3.SCN"), 1)
	rt.host.music.play(217662, true)
	audio.attach(rt.host)
	check(audio.synth.playing, "tune playing after attach")
	for i in 100:
		audio.synth.fill(2205)
	var pos_before := audio.synth.position_seconds() if audio.synth.has_method("position_seconds") else -1.0
	var rt2 := TinselSceneRuntime.new()
	rt2.start(rm, rm.handles.find_by_name("MONK2.SCN"), 1, PackedInt32Array(), true, rt.host)
	audio.attach(rt2.host)
	var pos_after := audio.synth.position_seconds() if audio.synth.has_method("position_seconds") else -1.0
	check(pos_before < 0.0 or pos_after >= pos_before, "attach to the next scene keeps the tune going (%.2f -> %.2f)" % [pos_before, pos_after])
	# cut latency: the old scene stays up for N ticks, then the new one
	var s := TinselSession.new()
	s.cut_latency = 6
	s.start(rm, rm.handles.find_by_name("MONK3.SCN"), 1)
	var first := s.runtime
	var n := 0
	while s.runtime == first and n < 400:
		s.tick(); n += 1
	var s0 := TinselSession.new()
	s0.start(rm, rm.handles.find_by_name("MONK3.SCN"), 1)
	var first0 := s0.runtime
	var n0 := 0
	while s0.runtime == first0 and n0 < 400:
		s0.tick(); n0 += 1
	check(n - n0 == 6, "a scene change takes 6 ticks longer with cut_latency 6 (%d vs %d)" % [n, n0])
	var th := TinselSceneHost.new()
	var b := PackedByteArray([65, 66, 67, 68, 69])
	check(th.text_time(b) == 5 + 24, "text speed 0: length + 1 s")
	TinselSceneHost.text_speed = 23
	check(th.text_time(b) == 5 + 24 + 27, "text speed 23: + (23*5*24)/100 = 27 ticks")
	TinselSceneHost.text_speed = 0
	print("step27: %d checks, %d failed" % [checks, fails])
	quit(1 if fails > 0 else 0)
