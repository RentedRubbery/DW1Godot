extends SceneTree
## Step 10: XMIDI, synth, music state, sample index. Needs --data=<folder>.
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
	# every record of MIDI.DAT parses
	var m := FileAccess.get_file_as_bytes(rm.data_dir.resolve("MIDI.DAT"))
	var off := 4
	var n := 0
	var bad := 0
	var handles: Array[int] = []
	while off + 8 <= m.size():
		var x := TinselXmidi.load_handle(rm, off)
		if x == null or x.event_count() == 0 or x.length_seconds() < 1.0: bad += 1
		handles.append(off)
		off += 4 + m.decode_u32(off)
		n += 1
	check(n == 154 and bad == 0 and off == m.size(), "154 XMIDI records parse (%d, bad %d)" % [n, bad])
	check(635944 in handles, "RINCEROO's handle 635944 is a record start")
	var song := TinselXmidi.load_handle(rm, 635944)
	check(song.timbres.size() == 7 and absf(song.length_seconds() - 78.23) < 0.1, "RINCEROO tune: 7 timbres, 78.2 s")
	# synth makes sound, bounded
	var synth := TinselMidiSynth.new()
	synth.play(song, false)
	var peak := 0.0
	var energy := 0.0
	for i in 40:
		for f in synth.fill(2205):
			peak = maxf(peak, maxf(absf(f.x), absf(f.y)))
			energy += f.x * f.x
	check(peak > 0.05 and peak <= 1.0, "synth output audible and bounded (peak %.2f)" % peak)
	check(energy > 1.0, "synth output has energy")
	check(synth.position_seconds() > 3.9 and synth.position_seconds() < 4.1, "synth clock follows frames (%.2f s)" % synth.position_seconds())
	# a non-looping song finishes; a looping one does not
	check(song.loops_forever, "RINCEROO's tune carries its own forever-loop (FOR 0 / NEXT 127)")
	var one_shot: TinselXmidi = null
	var one_shot_handle := 0
	for hnd in handles:
		var cand := TinselXmidi.load_handle(rm, hnd)
		if not cand.loops_forever and cand.length_seconds() < 60.0:
			one_shot = cand
			one_shot_handle = hnd
			break
	check(one_shot != null, "found a tune without a forever-loop")
	var s2 := TinselMidiSynth.new()
	s2.play(one_shot, false)
	for i in 50:
		s2.fill(TinselMidiSynth.RATE * 2)
	check(not s2.playing, "non-looping song ends")
	var s3 := TinselMidiSynth.new()
	s3.play(one_shot, true)
	for i in 50:
		s3.fill(TinselMidiSynth.RATE * 2)
	check(s3.playing, "looping song keeps going")
	# sample index
	var bank := TinselSampleBank.new(rm)
	check(bank.index.size() == 6850, "IDX has 6850 entries")
	check(bank.offset_of(6001) == 309214196 and bank.offset_of(3992) == 0, "sample offsets (6001) and tag labels (0)")
	check(bank.exists(6001) == bank.has_data_file(), "samples exist only when ENGLISH.SMP is present")
	if bank.has_data_file():
		_samples(rm, bank)
	else:
		print("(ENGLISH.SMP not found: sample checks skipped)")
	# music in a running scene
	var fi := -1
	for i in rm.handles.entries.size():
		if rm.handles.entries[i].name.to_upper() == "RINCEROO.SCN": fi = i
	var rt := TinselSceneRuntime.new()
	rt.start(rm, fi, 1)
	for i in 5: rt.tick()
	var h := rt.host
	check(h.music.history == [635944] and h.music.loop and h.music.is_playing(), "RINCEROO starts its looping tune")
	for i in 2000: rt.tick()
	check(h.music.is_playing(), "looping tune still playing after 83 s")
	# PLAYMIDI(complete) waits for a one-shot song
	var h2 := TinselSceneHost.new()
	h2.setup(rm, TinselSceneLoader.load_scene_info(rm, fi))
	var ctx := TinselVmContext.new(PackedByteArray(), "t")
	var lib := TinselDw1Library.index_of("PLAYMIDI")
	var res := h2.call_library(ctx, lib, PackedInt32Array([one_shot_handle, 0, 1]))
	check(res.wait.is_valid() and h2.music.is_playing(), "PLAYMIDI(.., 0, complete) blocks while it plays")
	for i in 3000: h2.music.tick()
	check(res.wait.call(), "...and releases when the song ends")
	h2.call_library(ctx, lib, PackedInt32Array([635944, 1, 0]))
	h2.call_library(ctx, TinselDw1Library.index_of("STOPMIDI"), PackedInt32Array())
	check(not h2.music.is_playing(), "STOPMIDI stops")
	check(rt.faults().is_empty(), "no VM faults")
	print("%d checks, %d failures" % [checks, fails])
	rm.free()
	quit(1 if fails else 0)

func _samples(rm: TinselResourceManager, bank: TinselSampleBank) -> void:
	# record layout: consecutive ids' offsets differ by count + 4
	var sorted: Array = []
	for i in bank.index.size():
		if bank.index[i] != 0:
			sorted.append([bank.index[i], i])
	sorted.sort()
	var mismatches := 0
	for k in range(0, sorted.size() - 1, 7):
		var n := bank.length_frames(sorted[k][1])
		if sorted[k][0] + 4 + n != sorted[k + 1][0]:
			mismatches += 1
	check(mismatches == 0, "sample records are [u32 length][bytes] back to back (%d mismatches)" % mismatches)
	var pcm := bank.read_pcm(3993)
	check(pcm.size() == bank.length_frames(3993) and pcm.size() > 20000, "speech line 3993 reads (%d bytes)" % pcm.size())
	var secs := bank.length_seconds(3993)
	check(secs > 1.5 and secs < 3.5, "'This soddin' thing...' lasts %.2f s" % secs)
	var lo := 255
	var hi := 0
	for b in pcm:
		lo = mini(lo, b)
		hi = maxi(hi, b)
	check(lo < 100 and hi > 160 and lo > 0, "8-bit data swings around 0x80 (%d..%d)" % [lo, hi])
	var st := bank.stream(3993)
	check(st != null and st.mix_rate == 22050 and st.data.size() == pcm.size(), "Godot stream built")
	# in a running scene: PLAYSAMPLE completes, speech drives TALK
	var fi := -1
	for i in rm.handles.entries.size():
		if rm.handles.entries[i].name.to_upper() == "RINCEROO.SCN": fi = i
	var h := TinselSceneHost.new()
	h.setup(rm, TinselSceneLoader.load_scene_info(rm, fi))
	var ctx := TinselVmContext.new(PackedByteArray(), "t")
	var r := h.call_library(ctx, TinselDw1Library.index_of("PLAYSAMPLE"), PackedInt32Array([6002, 1]))
	check(r.wait.is_valid() and h.sound.any_active(), "PLAYSAMPLE(6002, complete) waits while it plays")
	var secs2 := bank.length_seconds(6002)
	for i in int(secs2 * 24.0) + 2:
		h.sound.tick()
	check(r.wait.call() and not h.sound.any_active(), "...and finishes after %.2f s" % secs2)
	var r2 := h.call_library(ctx, TinselDw1Library.index_of("PLAYSAMPLE"), PackedInt32Array([6002, 0]))
	check(not r2.wait.is_valid() and h.sound.any_active(), "PLAYSAMPLE without complete returns at once")
	h.call_library(ctx, TinselDw1Library.index_of("STOPSAMPLE"), PackedInt32Array())
	check(not h.sound.any_active(), "STOPSAMPLE cuts it")
	# speech: LOOK at the wardrobe -> the line lasts as long as the recording
	var rt := TinselSceneRuntime.new()
	rt.start(rm, fi, 2)
	for i in 70: rt.tick()
	rt.pointer_move(150, 100)
	rt.pointer_click(TinselInteraction.Click.RIGHT)
	var talk_ticks := 0
	var saw_voice := false
	for i in 300:
		rt.tick()
		if rt.host.sound.speech_active():
			saw_voice = true
			talk_ticks += 1
	check(saw_voice, "the wardrobe line plays its voice sample")
	var expect := int(secs * 24.0)
	check(absi(talk_ticks - expect) <= 3, "voice lasts %d ticks, recording is %d" % [talk_ticks, expect])
	check(rt.host.control_on and rt.host.tags_active, "control and tags returned after the voiced line")
	check(rt.host.sound.history.has(3993), "sample 3993 was the one played")
