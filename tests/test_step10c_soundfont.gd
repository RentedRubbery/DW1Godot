extends SceneTree
## Step 10c: SoundFont renderer. Needs --data=<folder> and --soundfont=<file.sf2> (skips otherwise; no SoundFont ships).
var fails := 0
var checks := 0
func check(c: bool, msg: String) -> void:
	checks += 1
	if not c:
		fails += 1
		print("FAIL: ", msg)

func _initialize() -> void:
	var data := ""; var sfp := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--data="): data = a.substr(7)
		elif a.begins_with("--soundfont="): sfp = a.substr(12)
	check(TinselSoundfont.load_file("/nonexistent.sf2") == null, "missing file -> null")
	if sfp == "":
		print("no --soundfont, skipping renderer checks")
		quit(0 if fails == 0 else 1); return
	var sf := TinselSoundfont.load_file(sfp)
	check(sf != null and sf.presets.size() > 0 and sf.samples.size() > 0, "soundfont parses")
	check(sf.find_preset(0, 0) != null, "bank 0 program 0 exists")
	check(sf.layers_for(sf.find_preset(0, 0), 60, 100).size() >= 1, "middle C has a layer")
	var rm := TinselResourceManager.new()
	rm.initialize(data)
	var song := TinselXmidi.load_handle(rm, 635944)
	var syn := TinselSfSynth.new(sf)
	check(syn.rate == 44100, "soundfont synth runs at 44100")
	syn.play(song, false)
	var peak := 0.0
	var sq := 0.0
	var total := 0
	for i in 220:
		for f in syn.fill(4096):
			peak = maxf(peak, maxf(absf(f.x), absf(f.y)))
			sq += f.x * f.x
			total += 1
	var rms := sqrt(sq / total)
	check(peak > 0.05 and peak <= 1.2, "audible, not clipping hard (peak %.2f)" % peak)
	check(rms > 0.01, "rms %.3f" % rms)
	syn.stop()
	var silent := true
	for f in syn.fill(2048):
		if absf(f.x) > 0.0001: silent = false
	check(silent, "stop() silences all voices")
	print("step10c: %d checks, %d failed" % [checks, fails])
	quit(0 if fails == 0 else 1)
