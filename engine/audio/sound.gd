class_name TinselSound
extends RefCounted

## Sample playback state for a scene host (PLAYSAMPLE, STOPSAMPLE, speech).
## Like TinselMusic it keeps its own clock in game ticks, so "is the sample
## still playing" is deterministic without an audio device. The audio node
## (TinselAudioSystem) drains `started` to make actual sound.

class Voice extends RefCounted:
	var id := 0
	var speech := false
	var ticks_left := 0.0
	var skip_s := 0.0 ## where in the sample playback starts (seconds)
	var active := true
	var player: AudioStreamPlayer ## set by the audio node

var bank: TinselSampleBank
var voices: Array[Voice] = []
var started: Array[Voice] = [] ## new voices waiting for the audio node
var stopped: Array[Voice] = [] ## voices to cut, for the audio node
var history: Array[int] = []
var sfx_on := true
var voice_on := true

func _init(p_bank: TinselSampleBank) -> void:
	bank = p_bank

func sample_exists(id: int, speech: bool) -> bool:
	return bank.exists(id) and (voice_on if speech else sfx_on)

func play(id: int, speech: bool, skip_ticks: int = 0) -> Voice:
	if TinselFixes.on(TinselFixes.SINGLE_SAMPLE_CHANNEL):
		stop_all() # one sample channel in DW1: the new sample replaces whatever was playing
	var v := Voice.new()
	v.id = id
	v.speech = speech
	v.ticks_left = maxf(bank.length_seconds(id) * TinselAnimStepper.ONE_SECOND - skip_ticks, 1.0)
	v.skip_s = float(skip_ticks) / TinselAnimStepper.ONE_SECOND
	voices.append(v)
	started.append(v)
	history.append(id)
	return v

func stop(v: Voice) -> void:
	if v != null and v.active:
		v.active = false
		voices.erase(v)
		stopped.append(v)

func stop_all() -> void:
	for v in voices.duplicate():
		stop(v)

func speech_active() -> bool:
	for v in voices:
		if v.speech:
			return true
	return false

func any_active() -> bool:
	return not voices.is_empty()

func tick() -> void:
	for v in voices.duplicate():
		v.ticks_left -= 1.0
		if v.ticks_left <= 0.0:
			v.active = false
			voices.erase(v)
