extends SceneTree
## Renders a MIDI.DAT sequence to a WAV with the built-in synth (so you can listen without the game).
##   godot --headless --path . --script res://tools/render_midi.gd -- --data=<folder> --handle=635944 --seconds=30 --out=song.wav
func _initialize() -> void:
	var data := ""; var handle := 635944; var seconds := 30.0; var out := "song.wav"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--data="): data = a.substr(7)
		elif a.begins_with("--handle="): handle = int(a.substr(9))
		elif a.begins_with("--seconds="): seconds = float(a.substr(10))
		elif a.begins_with("--out="): out = a.substr(6)
	var rm := TinselResourceManager.new(); rm.initialize(data)
	var song := TinselXmidi.load_handle(rm, handle)
	if song == null:
		print("bad handle: ", rm.errors); quit(1); return
	var synth := TinselMidiSynth.new()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--soundfont="):
			var sf := TinselSoundfont.load_file(a.substr(12))
			if sf == null:
				print("bad soundfont"); quit(1); return
			synth = TinselSfSynth.new(sf)
	synth.play(song, false)
	var frames := int(seconds * synth.rate)
	var pcm := PackedByteArray()
	var done := 0
	var peak := 0.0
	while done < frames:
		var n := mini(4096, frames - done)
		for f in synth.fill(n):
			peak = maxf(peak, maxf(absf(f.x), absf(f.y)))
			pcm.append_array(PackedByteArray([0, 0, 0, 0]))
			var o := pcm.size() - 4
			pcm.encode_s16(o, int(clampf(f.x, -1.0, 1.0) * 32000))
			pcm.encode_s16(o + 2, int(clampf(f.y, -1.0, 1.0) * 32000))
		done += n
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.stereo = true
	wav.mix_rate = synth.rate
	wav.data = pcm
	wav.save_to_wav(out)
	print("wrote %s (%.1f s of a %.1f s song), peak %.2f" % [out, seconds, song.length_seconds(), peak])
	quit()
