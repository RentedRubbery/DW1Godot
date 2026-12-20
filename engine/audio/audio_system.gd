class_name TinselAudioSystem
extends Node

## Plays a scene host's music through a generator stream (the built-in synth).
## Add it to the tree, then attach(host). Sample voices (effects, speech) are
## played from the host's TinselSound queue.

var synth: TinselMidiSynth = TinselMidiSynth.new()
var chiptune: TinselMidiSynth = synth
var sf_synth: TinselSfSynth ## set by load_soundfont()
var soundfont_path := ""
var soundfont_error := ""
var player: AudioStreamPlayer
var _playback: AudioStreamGeneratorPlayback
var muted := false
var settings := TinselAudioSettings.new() ## player volume choices (music / sfx / speech)
const MUSIC_BASE := 0.5 ## the synth level at 100 %
var _host: TinselSceneHost
var _players: Array[AudioStreamPlayer] = []

func _ready() -> void:
	settings.load_saved()
	settings.changed.connect(apply_volumes)
	apply_volumes()
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = TinselSfSynth.SF_RATE
	gen.buffer_length = 0.3
	player = AudioStreamPlayer.new()
	player.stream = gen
	add_child(player)
	player.play()
	_playback = player.get_stream_playback()

## Make a host's music object render through this synth. Carries over a song
## that is already playing (a scene starting its tune before the node existed).
func attach(host: TinselSceneHost) -> void:
	if _host != null and _host != host:
		_host.sound.stop_all()
		_pump_samples() # cut the old scene's voices
	_host = host
	host.music.synth = synth
	# A scene change does not touch the music (ScummVM scene.cpp EndScene/StartNewScene: only stopAllSamples), so a tune the
	# synth is already rendering must carry on, not start again from the top. Only a song the synth is not playing starts here.
	if host.music.is_playing() and not (synth.playing and synth.song == host.music.song and synth.loop == host.music.loop):
		synth.play(host.music.song, host.music.loop)

static func cfg_path() -> String:
	return TinselPaths.config("audio.cfg")
const DRV_CHIPTUNE := "chiptune"
const DRV_SOUNDFONT := "soundfont"
const DRV_MT32 := "mt32"
const DRV_WINDOWS_MIDI := "windows_midi"

var mt32_synth: TinselMt32Synth ## set by setup_mt32() when the library and ROMs are usable
var mt32_status := {"state": "not_tried", "message": "MT-32 not set up"}
var windows_midi_synth: TinselWindowsMidiSynth
var windows_midi_status := {"state": "not_tried", "message": "Windows MIDI not set up"}
var _driver := DRV_CHIPTUNE

## Load a user-supplied .sf2. Returns false (nothing changes) if it can't be read.
func load_soundfont(path: String) -> bool:
	var sf := TinselSoundfont.load_file(path)
	if sf == null:
		soundfont_error = "cannot read %s" % path
		return false
	sf_synth = TinselSfSynth.new(sf)
	soundfont_path = path
	return true

## Try to bring the MT-32 emulation up from the user's ROMs. Never fails loudly:
## the outcome is in mt32_status (state + a message saying what is missing).
func setup_mt32(dirs: Array) -> void:
	mt32_status = TinselMt32Synth.create(dirs, TinselSfSynth.SF_RATE)
	if mt32_status["state"] == "ready":
		mt32_synth = mt32_status["synth"]

func setup_windows_midi() -> void:
	windows_midi_status = TinselWindowsMidiSynth.create()
	if windows_midi_status["state"] == "ready":
		windows_midi_synth = windows_midi_status["synth"]

func _synth_for(id: String) -> TinselMidiSynth:
	match id:
		DRV_SOUNDFONT: return sf_synth
		DRV_MT32: return mt32_synth
		DRV_WINDOWS_MIDI: return windows_midi_synth
	return chiptune

## Driver ids that can actually be used right now, in menu order.
func driver_ids() -> Array:
	var out: Array = [DRV_CHIPTUNE]
	if sf_synth != null:
		out.append(DRV_SOUNDFONT)
	if mt32_synth != null:
		out.append(DRV_MT32)
	if windows_midi_synth != null:
		out.append(DRV_WINDOWS_MIDI)
	return out

static func driver_name(id: String) -> String:
	match id:
		DRV_SOUNDFONT: return "SoundFont (General MIDI)"
		DRV_MT32: return "Roland MT-32 (Munt)"
		DRV_WINDOWS_MIDI: return "Microsoft GS Wavetable Synth"
	return "Chiptune (built-in)"

## Short form for the pause menu's row (the full name goes in the line under the window).
static func driver_short(id: String) -> String:
	match id:
		DRV_SOUNDFONT: return "SoundFont"
		DRV_MT32: return "Roland MT-32"
		DRV_WINDOWS_MIDI: return "Windows GS"
	return "Built-in"

## What the line under the window says about a renderer: its full name, and why the others are missing when they are.
func driver_note(id: String) -> String:
	var text := driver_name(id)
	if driver_ids().size() < 2:
		text += " - the others need extras (see the README)"
	return text

func drivers() -> Array:
	var out: Array = []
	for id in driver_ids():
		out.append(driver_name(id))
	return out

func current_driver_id() -> String:
	return _driver

func current_driver() -> int:
	return maxi(driver_ids().find(_driver), 0)

## Switch the music driver (also remembered in audio.cfg).
func set_driver_id(id: String, remember: bool = true) -> void:
	var target := _synth_for(id)
	if id not in driver_ids():
		id = DRV_CHIPTUNE
		target = chiptune
	if target != synth:
		synth.stop()
		synth = target
		_apply_music()
		if _host != null:
			_host.music.synth = synth
			if _host.music.is_playing():
				synth.play(_host.music.song, _host.music.loop)
	_driver = id
	_apply_music()
	if remember:
		var c := ConfigFile.new()
		c.load(cfg_path()) # keep the [volume] section
		c.set_value("audio", "driver", id)
		c.save(cfg_path())

func set_driver(i: int) -> void:
	var ids := driver_ids()
	set_driver_id(ids[clampi(i, 0, ids.size() - 1)])

func cycle_driver() -> void:
	set_driver((current_driver() + 1) % driver_ids().size())

## Restore the saved choice; when none is saved, prefer MT-32 > SoundFont > chiptune
## (the original game's music is for the MT-32), without remembering that default.
func restore_driver() -> void:
	var c := ConfigFile.new()
	var id := ""
	if c.load(cfg_path()) == OK:
		id = str(c.get_value("audio", "driver", ""))
		if id.is_valid_int(): # older builds stored an index
			id = ""
	if id == "" or id not in driver_ids():
		var ids := driver_ids()
		id = ids.back() if id == "" else DRV_CHIPTUNE
	set_driver_id(id, false)

## Kept for older callers.
func use_soundfont(on: bool) -> void:
	set_driver_id(DRV_SOUNDFONT if on else DRV_CHIPTUNE)

func using_soundfont() -> bool:
	return _driver == DRV_SOUNDFONT

func set_muted(m: bool) -> void:
	muted = m
	_apply_music()

## Music level to the active synth. Software synths scale their own output (`volume`); the Windows MIDI synth cannot
## (the hardware does the mixing), so it scales the channel volume controllers instead.
func _apply_music() -> void:
	synth.volume = _music_level()
	if synth.has_method("set_master"):
		synth.set_master(0.0 if _muted_now() else settings.gain("music") * TinselAdditions.music_fade)

func _muted_now() -> bool:
	return muted or AudioServer.is_bus_mute(0)

func _music_level() -> float:
	return 0.0 if _muted_now() else MUSIC_BASE * settings.gain("music") * TinselAdditions.music_fade

## Push the current volume choices to the synth and to every sample voice already playing.
func apply_volumes() -> void:
	_apply_music()
	if _host != null:
		for v in _host.sound.voices:
			if v.player != null:
				v.player.volume_db = _sample_db(v.speech)

func _sample_db(speech: bool) -> float:
	var g := settings.gain("speech" if speech else "sfx")
	return -80.0 if g <= 0.0 else linear_to_db(g)

var samples_paused := false ## the game is paused (the menu is open): voices and sound effects hold still, and carry on from there
var _bus_was_muted := false

var _last_fade := 1.0

func _process(_delta: float) -> void:
	if _last_fade != TinselAdditions.music_fade: # the credits fade the tune with the picture
		_last_fade = TinselAdditions.music_fade
		_apply_music()
	var bm := AudioServer.is_bus_mute(0)
	if bm != _bus_was_muted: # Godot's own mute (Master bus) must silence MIDI hardware too
		_bus_was_muted = bm
		_apply_music()
	if _host != null:
		_pump_samples()
		_hold_samples()
	if _playback == null:
		return
	var n := _playback.get_frames_available()
	if n > 0:
		_push(n)

## Pull n frames at the generator rate from the active synth, resampling linearly
## when the synth runs at another rate (chiptune 22050 Hz, Munt maybe 32000 Hz).
func _push(n: int) -> void:
	var r := synth.rate
	if r == TinselSfSynth.SF_RATE:
		_playback.push_buffer(synth.fill(n))
		return
	var step := float(r) / TinselSfSynth.SF_RATE
	var need := int(ceil(n * step)) + 2
	var src := synth.fill(need)
	var out := PackedVector2Array()
	out.resize(n)
	for i in n:
		var p := i * step
		var i0 := int(p)
		var f := p - i0
		out[i] = src[i0].lerp(src[mini(i0 + 1, need - 1)], f)
	_playback.push_buffer(out)

## Pause or resume the voices already playing when `samples_paused` changes (a stream_paused player keeps its place).
func _hold_samples() -> void:
	for v in _host.sound.voices:
		if v.player != null and v.player.stream_paused != samples_paused:
			v.player.stream_paused = samples_paused

## Start/cut sample voices the logic layer asked for.
func _pump_samples() -> void:
	var snd := _host.sound
	for v in snd.stopped:
		if v.player != null:
			v.player.stop()
			_players.append(v.player)
			v.player = null
	snd.stopped.clear()
	for v in snd.started:
		if not v.active:
			continue
		var st := snd.bank.stream(v.id)
		if st == null:
			continue
		var p: AudioStreamPlayer = _players.pop_back() if not _players.is_empty() else null
		if p == null:
			p = AudioStreamPlayer.new()
			add_child(p)
		p.stream = st
		p.volume_db = _sample_db(v.speech)
		p.play(v.skip_s)
		p.stream_paused = samples_paused # (a player only keeps a pause once it is playing)
		v.player = p
	snd.started.clear()
