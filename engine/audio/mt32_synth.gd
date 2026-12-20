class_name TinselMt32Synth
extends TinselMidiSynth

## Plays XMIDI tunes through a Munt (libmt32emu) MT-32 emulation, using the original
## driver's behaviour (TinselMt32Driver): four start-up SysEx messages, raw pass-through.
## Needs the native extension (addons/tinsel_mt32) and the user's own ROM files.
## It never translates program numbers: that is deliberately left for after listening tests.

const ROM_CONTROL := "MT32_CONTROL.ROM"
const ROM_PCM := "MT32_PCM.ROM"
const IDLE_SECONDS := 3.0

var device: Object ## TinselMt32Device
var _idle_frames := 0
var sent_log: Array = [] ## messages sent by driver_init (for tests and the debug overlay)

static func extension_available() -> bool:
	return ClassDB.class_exists("TinselMt32Device")

## Find the two ROMs (any letter case) in the given folders.
## -> {control: String, pcm: String, searched: Array}
static func find_roms(dirs: Array) -> Dictionary:
	var res := {"control": "", "pcm": "", "searched": []}
	for d in dirs:
		var dir: String = d
		if dir == "" or not DirAccess.dir_exists_absolute(dir):
			continue
		res["searched"].append(dir)
		for f in DirAccess.get_files_at(dir):
			var up := f.to_upper()
			if up == ROM_CONTROL and res["control"] == "":
				res["control"] = dir.path_join(f)
			elif up == ROM_PCM and res["pcm"] == "":
				res["pcm"] = dir.path_join(f)
		if res["control"] != "" and res["pcm"] != "":
			break
	return res

## Try to bring the synth up. Always returns a status dictionary:
##   {state: "ready" | "no_extension" | "no_roms" | "invalid_roms" | "open_failed",
##    message: String (human readable, says what to do), ...}
## Never throws and never needs the ROMs to exist.
static func create(dirs: Array, sample_rate: int = 44100) -> Dictionary:
	if not extension_available():
		return {"state": "no_extension", "message": "MT-32 support library not found (addons/tinsel_mt32/bin). Build or download it; see extension/README.md."}
	var roms := find_roms(dirs)
	if roms["control"] == "" or roms["pcm"] == "":
		var missing: Array = []
		if roms["control"] == "":
			missing.append(ROM_CONTROL)
		if roms["pcm"] == "":
			missing.append(ROM_PCM)
		return {"state": "no_roms", "message": "MT-32 ROMs not found: missing %s. Put your own ROM files in one of: %s" % [", ".join(missing), ", ".join(PackedStringArray(dirs))], "searched": roms["searched"]}
	var dev: Object = ClassDB.instantiate("TinselMt32Device")
	var rep: Dictionary = dev.load_roms(roms["control"], roms["pcm"])
	if not rep["ok"]:
		return {"state": "invalid_roms", "message": rep["error"], "code": rep["code"]}
	var op: Dictionary = dev.open(sample_rate)
	if not op["ok"]:
		return {"state": "open_failed", "message": op["error"], "code": op["code"]}
	var s := TinselMt32Synth.new()
	s.device = dev
	s.rate = int(op["rate"])
	s.soft_limit = false
	s.driver_init()
	return {"state": "ready", "message": "MT-32 ready (%s, control %s, PCM %s, %d Hz)" % [rep["machine"], rep["control"]["description"], rep["pcm"]["description"], s.rate], "synth": s, "roms": rep}

## The original driver's start-up sequence: four SysEx messages, in order, with the same
## pauses (rendered and discarded, since an emulator has no hardware to wait for).
func driver_init() -> void:
	sent_log.clear()
	for m in TinselMt32Driver.init_messages():
		var rc: int = device.play_sysex(m["bytes"])
		sent_log.append({"name": m["name"], "bytes": m["bytes"], "rc": rc})
		device.render(int(ceil(m["delay_frames"] * TinselMt32Driver.FRAME_SECONDS * rate)))

func _forward(st: int, a: int, b: int) -> void:
	if device == null or not TinselMt32Driver.forwards(st, a):
		return
	var hi := st & 0xF0
	if hi < 0x80 or hi > 0xE0:
		return
	var d2 := 0 if (hi == 0xC0 or hi == 0xD0) else b
	device.play_msg(st | (a << 8) | (d2 << 16))
	_idle_frames = 0

func play(p_song: TinselXmidi, p_loop: bool) -> void:
	_idle_frames = 0
	super.play(p_song, p_loop)

## Stopping a tune releases whatever is sounding (All Notes Off on the channels in use).
## Unverified: what the original sequencer sends when a sequence is stopped.
func _stop_voices() -> void:
	if device == null:
		return
	for ch in 10:
		device.play_msg(0xB0 | ch | (123 << 8))
	_idle_frames = 0

func _any_voice() -> bool:
	return device != null and _idle_frames < int(IDLE_SECONDS * rate)

func _render(out: PackedVector2Array, start: int, count: int) -> void:
	if device == null:
		return
	var r: PackedVector2Array = device.render(count)
	var peak := 0.0
	for i in count:
		var f := r[i] * volume
		out[start + i] = f
		peak = maxf(peak, maxf(absf(f.x), absf(f.y)))
	if playing or peak > 0.0005:
		_idle_frames = 0
	else:
		_idle_frames += count
