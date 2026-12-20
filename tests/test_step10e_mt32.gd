extends SceneTree
## Step 10e: MT-32 driver behaviour + native extension, WITHOUT needing any ROM.
## Optional: --data=<folder> for the pass-through test on a real tune.
var fails := 0
var checks := 0
func check(c: bool, msg: String) -> void:
	checks += 1
	if not c:
		fails += 1
		print("FAIL: ", msg)

class FakeDevice extends RefCounted:
	var msgs: Array = []
	var sysex: Array = []
	var rendered := 0
	func play_msg(m: int) -> void: msgs.append(m)
	func play_sysex(b: PackedByteArray) -> int:
		sysex.append(b)
		return 0
	func render(n: int) -> PackedVector2Array:
		rendered += n
		var o := PackedVector2Array()
		o.resize(n)
		return o

func _initialize() -> void:
	var data := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--data="): data = a.substr(7)

	# --- the four documented SysEx messages (docs/MT32_DRIVER.md section 2), exact bytes
	var want := [
		"f0 41 10 16 12 7f 00 00 01 00 f7",
		"f0 41 10 16 12 10 00 0d 01 02 03 04 05 06 07 08 09 36 f7",
		"f0 41 10 16 12 10 00 04 03 04 03 04 03 04 03 04 04 4c f7",
		"f0 41 10 16 12 10 00 01 00 03 02 6a f7"]
	var msgs := TinselMt32Driver.init_messages()
	check(msgs.size() == 4, "four init messages")
	for i in mini(4, msgs.size()):
		check((msgs[i]["bytes"] as PackedByteArray).hex_encode() == want[i].replace(" ", ""), "message %d bytes" % (i + 1))
	check([msgs[0]["delay_frames"], msgs[1]["delay_frames"], msgs[2]["delay_frames"], msgs[3]["delay_frames"]] == [12, 4, 4, 4], "pause lengths 12,4,4,4 frames")

	# --- controller filtering (section 3)
	for cc in [0, 1, 6, 7, 10, 11, 64, 91, 93, 100, 101, 121, 123]:
		check(TinselMt32Driver.forwards(0xB1, cc), "CC %d is forwarded" % cc)
	for cc in [32, 40, 46, 58, 59, 63, 113, 114, 110, 116, 117, 120]:
		check(not TinselMt32Driver.forwards(0xB1, cc), "CC %d is consumed" % cc)
	check(TinselMt32Driver.forwards(0xC3, 116) and TinselMt32Driver.forwards(0x93, 60) and TinselMt32Driver.forwards(0xE2, 0), "non-CC messages always forwarded")

	# --- pass-through on a real tune, using a fake device (no extension needed)
	if data != "":
		var rm := TinselResourceManager.new()
		rm.initialize(data)
		var song := TinselXmidi.load_handle(rm, 635944)
		var s := TinselMt32Synth.new()
		var dev := FakeDevice.new()
		s.device = dev
		s.rate = 32000
		s.soft_limit = false
		s.driver_init()
		check(dev.sysex.size() == 4, "driver_init sends 4 SysEx")
		for i in mini(4, dev.sysex.size()):
			check((dev.sysex[i] as PackedByteArray).hex_encode() == want[i].replace(" ", ""), "sent %d matches" % (i + 1))
		check(dev.rendered == int(ceil(12 / 70.0 * 32000)) + 3 * int(ceil(4 / 70.0 * 32000)), "pauses rendered (%d frames)" % dev.rendered)
		dev.msgs.clear()
		s.play(song, false)
		dev.msgs.clear() # play() sends the all-notes-off for the previous tune
		var secs := minf(song.length_seconds(), 20.0)
		var done := 0
		while done < int(secs * 32000):
			s.fill(2048)
			done += 2048
		# expected: every song event up to the clock that the driver would forward
		var upto := s._pos
		var exp_cnt := 0
		var progs_song := {}
		var progs_sent := {}
		for i in upto:
			var st: int = song.status[i]
			if TinselMt32Driver.forwards(st, song.data1[i]):
				exp_cnt += 1
			if (st & 0xF0) == 0xC0:
				progs_song[song.data1[i]] = true
		for m in dev.msgs:
			if (m & 0xF0) == 0xC0:
				progs_sent[(m >> 8) & 0xFF] = true
			var cc: int = (m >> 8) & 0xFF
			if (m & 0xF0) == 0xB0:
				check(not (cc >= 110 and cc <= 120), "no AIL controller leaked to the device (CC %d)" % cc)
		check(dev.msgs.size() == exp_cnt, "forwarded %d of %d expected events" % [dev.msgs.size(), exp_cnt])
		check(progs_sent == progs_song and not progs_sent.is_empty(), "program numbers pass through untranslated %s" % [progs_sent.keys()])
		s.stop()
		check(dev.msgs.size() > exp_cnt, "stop sends All Notes Off")
	else:
		print("(no --data: pass-through test skipped)")

	# --- native extension and ROM validation, ROM-less
	var tmp := OS.get_user_data_dir().path_join("mt32test")
	DirAccess.make_dir_recursive_absolute(tmp)
	var res := TinselMt32Synth.create([tmp])
	if not TinselMt32Synth.extension_available():
		check(res["state"] == "no_extension", "without the library the state is no_extension")
		print("(native library not loaded: extension checks skipped)")
	else:
		check(res["state"] == "no_roms" and "MT32_CONTROL.ROM" in res["message"] and "MT32_PCM.ROM" in res["message"], "no ROMs -> no_roms naming both files: %s" % res["message"])
		var dev: Object = ClassDB.instantiate("TinselMt32Device")
		check(str(dev.get_library_version()) != "", "libmt32emu version %s" % dev.get_library_version())
		var r: Dictionary = dev.load_roms(tmp.path_join("nope_c.rom"), tmp.path_join("nope_p.rom"))
		check(not r["ok"] and r["code"] == "file_not_found", "missing file -> file_not_found")
		# fake files of the right sizes: must be rejected by checksum, not accepted
		var c := FileAccess.open(tmp.path_join("MT32_CONTROL.ROM"), FileAccess.WRITE)
		c.store_buffer(PackedByteArray(Array(range(65536)).map(func(i): return i * 7 % 251)))
		c.close()
		var p := FileAccess.open(tmp.path_join("MT32_PCM.ROM"), FileAccess.WRITE)
		p.store_buffer(PackedByteArray(Array(range(524288)).map(func(i): return i * 13 % 247)))
		p.close()
		r = dev.load_roms(tmp.path_join("MT32_CONTROL.ROM"), tmp.path_join("MT32_PCM.ROM"))
		check(not r["ok"] and r["code"] == "not_a_rom", "fake ROMs -> not_a_rom: %s" % r["error"])
		var res2 := TinselMt32Synth.create([tmp])
		check(res2["state"] == "invalid_roms", "create() with fake ROMs -> invalid_roms")
		var e := FileAccess.open(tmp.path_join("empty.rom"), FileAccess.WRITE)
		e.close()
		r = dev.load_roms(tmp.path_join("empty.rom"), tmp.path_join("empty.rom"))
		check(not r["ok"], "empty file rejected (%s)" % r["code"])
		var o: Dictionary = dev.open(44100)
		check(not o["ok"] and o["code"] == "missing_roms", "open() without ROMs fails clearly")
		check(dev.render(64).size() == 64 and not dev.is_open(), "render without a synth returns silence, no crash")
		dev.play_msg(0x007F3C90)
		check(true, "play_msg on a closed device is harmless")
		DirAccess.remove_absolute(tmp.path_join("MT32_CONTROL.ROM"))
		DirAccess.remove_absolute(tmp.path_join("MT32_PCM.ROM"))
		DirAccess.remove_absolute(tmp.path_join("empty.rom"))

	# --- audio system keeps the other drivers when MT-32 is unavailable
	var au := TinselAudioSystem.new()
	au.setup_mt32([tmp])
	check(au.mt32_status["state"] != "ready", "audio system: MT-32 not ready without ROMs")
	check(au.driver_ids() == ["chiptune"], "only chiptune listed without SoundFont/MT-32")
	au.set_driver_id("mt32", false)
	check(au.current_driver_id() == "chiptune", "asking for an unavailable driver falls back to chiptune")
	au.free()
	print("step10e: %d checks, %d failed" % [checks, fails])
	quit(0 if fails == 0 else 1)
