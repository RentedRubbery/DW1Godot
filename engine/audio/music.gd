class_name TinselMusic
extends RefCounted

## PLAYMIDI / STOPMIDI state for a scene host. The song clock advances with the
## game ticks (24 per second), so "is the song still playing" - which
## PLAYMIDI(.., complete) waits on - is deterministic and works without any
## audio device. A TinselMidiSynth, if attached, renders the same song to
## sound; it is driven by the audio callback, not by this class.

var rm: TinselResourceManager
var synth: TinselMidiSynth ## optional (set by the audio node)
var handle: int = 0
var loop: bool = false
var playing: bool = false
var song: TinselXmidi
var elapsed_ticks: float = 0.0
var history: Array[int] = [] ## every handle started (tests, debugging)

func _init(p_rm: TinselResourceManager) -> void:
	rm = p_rm

func play(p_handle: int, p_loop: bool) -> void:
	# PLAYMIDI always stops whatever is playing and starts the sequence from the top, even when it is the tune already
	# playing (ScummVM music.cpp PlayMidiSequence: no comparison with the last tune; MidiMusicPlayer::stop() then playMIDI()).
	# A scene change does not call it, so the carried-over tune is not restarted by that (see TinselAudio.attach).
	song = TinselXmidi.load_handle(rm, p_handle)
	handle = p_handle
	loop = p_loop
	elapsed_ticks = 0.0
	playing = song != null and song.event_count() > 0
	history.append(p_handle)
	if synth != null:
		synth.play(song, loop)

func stop() -> void:
	playing = false
	if synth != null:
		synth.stop()

func tick() -> void:
	if not playing:
		return
	elapsed_ticks += 1.0
	if not loop and not song.loops_forever and elapsed_ticks / TinselAnimStepper.ONE_SECOND >= song.length_seconds():
		playing = false

func is_playing() -> bool:
	return playing
