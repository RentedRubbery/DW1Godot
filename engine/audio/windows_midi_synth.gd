class_name TinselWindowsMidiSynth
extends TinselMidiSynth

## Sends XMIDI events to a real Windows MIDI output device through WinMM.
## The sequencer clock and event ordering remain in TinselMidiSynth.

var device: Object
var device_status := {"state": "not_tried", "message": "Windows MIDI not set up"}
var _idle_frames := 0
## Hardware MIDI never goes through Godot's audio, so `volume` and the audio bus do nothing to it. Music volume and
## mute are done the MIDI way: every channel's volume controller (CC 7) is scaled by `master`; the song's own CC 7
## values are remembered so the scaling can be redone when `master` changes.
var master := 1.0
var _cc7 := PackedInt32Array()
const DEFAULT_CC7 := 100
const IDLE_SECONDS := 3.0

static func extension_available() -> bool:
	return ClassDB.class_exists("TinselWindowsMidiDevice")

static func output_devices() -> Array:
	if not extension_available():
		return []
	# (looked up by name: the class only exists when the native library is loaded, and a direct mention would stop this script compiling without it)
	var probe: Object = ClassDB.instantiate("TinselWindowsMidiDevice")
	var found: Array = probe.call("get_output_devices") if probe != null else []
	return found

## Opens Microsoft GS Wavetable Synth by its Windows device name.
static func create() -> Dictionary:
	if not extension_available():
		return {"state": "no_extension", "message": "Windows MIDI support is not loaded. Rebuild the native extension."}
	var devices := output_devices()
	var selected: Dictionary = {}
	for item in devices:
		var name := str(item.get("name", ""))
		if name.to_lower().contains("microsoft gs wavetable synth"):
			selected = item
			break
	if selected.is_empty():
		var names: Array[String] = []
		for item in devices:
			names.append(str(item.get("name", "Unknown MIDI device")))
		return {"state": "no_device", "message": "Microsoft GS Wavetable Synth was not found. Available MIDI outputs: %s" % (", ".join(names) if not names.is_empty() else "none")}
	var dev: Object = ClassDB.instantiate("TinselWindowsMidiDevice")
	var opened: Dictionary = dev.open_device(int(selected["id"]))
	if not opened.get("ok", false):
		return {"state": "open_failed", "message": str(opened.get("error", "Could not open MIDI output.")), "devices": devices}
	var synth := TinselWindowsMidiSynth.new()
	synth.device = dev
	synth.device_status = {"state": "ready", "message": "Windows MIDI ready (%s)" % opened["name"], "device": opened["name"], "id": opened["id"]}
	synth.soft_limit = false
	return {"state": "ready", "message": synth.device_status["message"], "synth": synth, "devices": devices}

## 0..1 music level (0 = silent). Rescales every channel at once, so it also works for a tune already playing.
func set_master(level: float) -> void:
	master = clampf(level, 0.0, 1.0)
	if device == null or not device.is_open():
		return
	if master <= 0.0:
		device.all_notes_off() # nothing keeps sounding through the mute (release tails, held notes)
	_send_all_cc7()

func _send_all_cc7() -> void:
	if device == null or not device.is_open():
		return
	if _cc7.size() != 16:
		_cc7.resize(16)
		_cc7.fill(DEFAULT_CC7)
	for ch in 16:
		device.send_message((0xB0 | ch) | (7 << 8) | (int(round(_cc7[ch] * master)) << 16))

func _forward(st: int, a: int, b: int) -> void:
	if device == null or not device.is_open():
		return
	var hi := st & 0xF0
	if hi < 0x80 or hi > 0xE0:
		return
	if hi == 0xB0 and a == 7:
		if _cc7.size() != 16:
			_cc7.resize(16)
			_cc7.fill(DEFAULT_CC7)
		_cc7[st & 0x0F] = b
		b = int(round(b * master))
	elif master <= 0.0 and hi == 0x90:
		return # muted: no new notes at all
	# CC 116/117 are Miles FOR/NEXT loop markers consumed by our sequencer.
	if hi == 0xB0 and (a == 116 or a == 117):
		return
	var d2 := 0 if (hi == 0xC0 or hi == 0xD0) else b
	device.send_message(st | (a << 8) | (d2 << 16))
	_idle_frames = 0

func play(p_song: TinselXmidi, p_loop: bool) -> void:
	# Silence any notes left from the previous tune before starting the next one.
	if device != null and device.is_open():
		device.all_notes_off()
	_cc7.resize(16)
	_cc7.fill(DEFAULT_CC7) # a new tune starts from default controllers
	_send_all_cc7()
	_idle_frames = 0
	super.play(p_song, p_loop)

func _stop_voices() -> void:
	if device != null and device.is_open():
		device.all_notes_off()
	_idle_frames = 0

func _note_on(_ch: int, _note: int, _vel: int) -> void:
	pass

func _note_off(_ch: int, _note: int) -> void:
	pass

func _all_off(_ch: int) -> void:
	pass

func _any_voice() -> bool:
	return device != null and device.is_open() and _idle_frames < int(IDLE_SECONDS * rate)

func _render(out: PackedVector2Array, start: int, count: int) -> void:
	# Hardware MIDI devices render audio outside Godot's AudioStreamGenerator.
	# Advance the idle clock while returning silence to the generator.
	_idle_frames += count
