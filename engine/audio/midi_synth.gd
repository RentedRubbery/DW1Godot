class_name TinselMidiSynth
extends RefCounted

## A small General-MIDI-ish software synth and XMIDI sequencer, written from
## scratch so the project ships no instrument samples. It is NOT the sound of
## the original (which used the player's MIDI hardware / a patch set): each GM
## program family just gets a plausible waveform and envelope, and channel 10
## is synthesised drums. Good enough to hear the tunes; swap for a SoundFont
## renderer later if wanted.
##
## Usage: play(song, loop); then fill(frames) repeatedly -> PackedVector2Array.

const RATE := 22050
const MAX_VOICES := 20
const TAU2 := TAU

class Voice extends RefCounted:
	var active := false
	var channel := 0
	var note := 0
	var freq := 0.0
	var phase := 0.0
	var phase2 := 0.0
	var vel := 0.0
	var age := 0 ## samples since note on
	var released := false
	var rel_age := 0
	var kind := 0 ## waveform family
	var drum := false
	var pan := 0.5
	var decay := 0.0 ## per-sample amplitude multiplier for plucked/percussive kinds
	var amp := 1.0
	var noise_state := 1

var rate: int = RATE ## output sample rate (subclasses may change it before play)
var song: TinselXmidi
var loop := false
var playing := false
var volume := 0.5
var soft_limit := true ## the built-in synths squash peaks; a hardware emulation should not
var _pos := 0 ## next event index
var _sample_clock := 0.0 ## position in song ticks (fractional)
var _voices: Array[Voice] = []
var _program := PackedByteArray()
var _chan_vol := PackedFloat32Array()
var _chan_expr := PackedFloat32Array()
var _chan_pan := PackedFloat32Array()
var _bend := PackedFloat32Array()
var _sustain := PackedByteArray()
var _loop_stack: Array = [] ## [event index, remaining, start tick]
var _tick_offset := 0 ## event time -> clock mapping is (t - _tick_offset); loops lower it to replay events

func _init() -> void:
	for i in MAX_VOICES:
		_voices.append(Voice.new())
	_reset_channels()

func _reset_channels() -> void:
	_program.resize(16); _program.fill(0)
	_chan_vol.resize(16); _chan_vol.fill(100.0 / 127.0)
	_chan_expr.resize(16); _chan_expr.fill(1.0)
	_chan_pan.resize(16); _chan_pan.fill(0.5)
	_bend.resize(16); _bend.fill(0.0)
	_sustain.resize(16); _sustain.fill(0)

func play(p_song: TinselXmidi, p_loop: bool) -> void:
	stop()
	song = p_song
	loop = p_loop
	playing = song != null and song.event_count() > 0
	_pos = 0
	_sample_clock = 0.0
	_tick_offset = 0
	_loop_stack.clear()
	_reset_channels()

func stop() -> void:
	playing = false
	_stop_voices()

func _stop_voices() -> void:
	for v in _voices:
		v.active = false

## Seconds of song played so far (for logic/tests).
func position_seconds() -> float:
	return _sample_clock / TinselXmidi.TICKS_PER_SECOND

func fill(frames: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(frames)
	if not playing and not _any_voice():
		return out
	var done := 0
	var ticks_per_sample := TinselXmidi.TICKS_PER_SECOND / rate
	while done < frames:
		# run every event that is due at the current clock
		if playing:
			_run_due_events()
		# render up to the next event or the end of the request
		var chunk := frames - done
		if playing and _pos < song.event_count():
			var next_t := song.times[_pos] - _tick_offset
			var samples_to_next := int(ceil((next_t - _sample_clock) / ticks_per_sample))
			chunk = clampi(samples_to_next, 1, chunk)
		_render(out, done, chunk)
		if soft_limit:
			for k in range(done, done + chunk):
				var f := out[k]
				out[k] = Vector2(f.x / (1.0 + absf(f.x)), f.y / (1.0 + absf(f.y))) # soft limiter
		_sample_clock += chunk * ticks_per_sample
		done += chunk
	return out

func _any_voice() -> bool:
	for v in _voices:
		if v.active:
			return true
	return false

func _run_due_events() -> void:
	while playing:
		if _pos >= song.event_count():
			if _sample_clock >= song.length_ticks - _tick_offset:
				_song_end()
			return
		var t := song.times[_pos] - _tick_offset
		if t > _sample_clock:
			return
		_event(song.status[_pos], song.data1[_pos], song.data2[_pos])
		_pos += 1

func _song_end() -> void:
	if loop:
		_tick_offset -= song.length_ticks + 1 # events map to (t - offset): a smaller offset replays later
		_pos = 0
		_loop_stack.clear()
		for v in _voices:
			if v.active and not v.released:
				v.released = true
	else:
		playing = false

## Hook: every sequencer event, before the built-in handling. The MT-32 path
## overrides this to send the raw MIDI message to the device.
func _forward(_st: int, _a: int, _b: int) -> void:
	pass

func _event(st: int, a: int, b: int) -> void:
	_forward(st, a, b)
	var ch := st & 0x0F
	match st & 0xF0:
		0x90:
			if b > 0:
				_note_on(ch, a, b)
			else:
				_note_off(ch, a)
		0x80:
			_note_off(ch, a)
		0xB0:
			match a:
				7: _chan_vol[ch] = b / 127.0
				11: _chan_expr[ch] = b / 127.0
				10: _chan_pan[ch] = b / 127.0
				64: _sustain[ch] = 1 if b >= 64 else 0
				120, 123: _all_off(ch)
				116: # FOR: remember where the loop starts
					_loop_stack.append([_pos + 1, b, song.times[_pos]])
				117: # NEXT: jump back unless the count ran out (0 = forever)
					if not _loop_stack.is_empty() and b >= 64:
						var top: Array = _loop_stack.back()
						if top[1] == 0 or top[1] > 1:
							if top[1] > 1:
								top[1] -= 1
							var span: int = song.times[_pos] - top[2]
							if span > 0: # a zero-length loop would spin forever
								_tick_offset -= span # replay the body: later events shift forward
								_pos = top[0] - 1
						else:
							_loop_stack.pop_back()
		0xC0:
			_program[ch] = a
		0xE0:
			_bend[ch] = (((b << 7) | a) - 8192) / 8192.0 * 2.0 # +-2 semitones

func _all_off(ch: int) -> void:
	for v in _voices:
		if v.active and v.channel == ch:
			v.released = true

func _note_off(ch: int, note: int) -> void:
	for v in _voices:
		if v.active and v.channel == ch and v.note == note and not v.released:
			v.released = true
			v.rel_age = 0
			return

func _note_on(ch: int, note: int, vel: int) -> void:
	var v: Voice = null
	for c in _voices:
		if not c.active:
			v = c
			break
	if v == null: # steal the oldest
		v = _voices[0]
		for c in _voices:
			if c.age > v.age:
				v = c
	v.active = true
	v.released = false
	v.rel_age = 0
	v.channel = ch
	v.note = note
	v.vel = vel / 127.0
	v.age = 0
	v.phase = 0.0
	v.phase2 = 0.0
	v.freq = 440.0 * pow(2.0, (note - 69) / 12.0)
	v.drum = ch == 9
	v.pan = _chan_pan[ch]
	v.noise_state = 12345 + note * 7919
	if v.drum:
		v.kind = _drum_kind(note)
		v.decay = [0.9992, 0.9988, 0.9975, 0.9994, 0.9998][v.kind]
		v.amp = 1.0
		v.freq = [55.0, 190.0, 7000.0, 120.0, 4500.0][v.kind]
	else:
		var p := _program[ch]
		v.kind = _family(p)
		v.decay = _decay_for(p)
		v.amp = 1.0

## drum kinds: 0 kick, 1 snare, 2 hat, 3 tom, 4 cymbal
static func _drum_kind(n: int) -> int:
	if n == 35 or n == 36: return 0
	if n == 38 or n == 40 or n == 37 or n == 39: return 1
	if n == 42 or n == 44 or n == 46 or n == 69 or n == 70 or n == 82: return 2
	if n >= 41 and n <= 50 and n != 42 and n != 44 and n != 46 and n != 49: return 3
	return 4

## waveform families: 0 piano/pluck, 1 organ, 2 strings/pad, 3 brass/saw, 4 reed/square, 5 bell, 6 bass, 7 noise fx
static func _family(p: int) -> int:
	if p < 8: return 0
	if p < 16: return 5
	if p < 24: return 1
	if p < 32: return 0
	if p < 40: return 6
	if p < 56: return 2
	if p < 64: return 3
	if p < 80: return 4
	if p < 88: return 3
	if p < 104: return 2
	if p < 120: return 0
	return 7

static func _decay_for(p: int) -> float:
	if p < 8: return 0.99985
	if p < 16: return 0.99975
	if p >= 24 and p < 32: return 0.9998
	if p >= 104 and p < 120: return 0.9996
	return 1.0

func _render(out: PackedVector2Array, start: int, count: int) -> void:
	for v in _voices:
		if not v.active:
			continue
		var ch := v.channel
		var gain := volume * v.vel * _chan_vol[ch] * _chan_expr[ch] * 4.0
		var bend := pow(2.0, _bend[ch] / 12.0)
		var inc := v.freq * bend / RATE
		var left := gain * (1.0 - v.pan) * 1.4
		var right := gain * v.pan * 1.4
		for i in count:
			var env := 1.0
			var s := 0.0
			var age := v.age
			if v.drum:
				env = v.amp
				v.amp *= v.decay
				if v.kind == 0:
					v.freq = maxf(v.freq * 0.9996, 38.0)
					v.phase += v.freq / RATE
					s = sin(v.phase * TAU2) * env
				elif v.kind == 3:
					v.phase += (v.freq * (0.6 + 0.4 * env)) / RATE
					s = sin(v.phase * TAU2) * env
				else:
					v.noise_state = (v.noise_state * 1103515245 + 12345) & 0x7FFFFFFF
					var n := (v.noise_state / 1073741824.0) - 1.0
					s = n * env
					if v.kind == 1:
						v.phase += v.freq / RATE
						s = s * 0.7 + sin(v.phase * TAU2) * env * 0.4
				if env < 0.002:
					v.active = false
			else:
				var attack := 0.004 if v.kind != 2 and v.kind != 3 else 0.06
				var t := age / float(RATE)
				env = minf(t / attack, 1.0)
				env *= pow(v.decay, age) if v.decay < 1.0 else 1.0
				if v.released:
					var rt := v.rel_age / (0.06 if v.decay < 1.0 else 0.12) / RATE
					env *= maxf(1.0 - rt, 0.0)
					v.rel_age += 1
					if rt >= 1.0 or env < 0.0005:
						v.active = false
				v.phase += inc
				if v.phase >= 1.0:
					v.phase -= 1.0
				var ph := v.phase
				match v.kind:
					0: s = sin(ph * TAU2) + 0.5 * sin(ph * TAU2 * 2.0) * env + 0.25 * sin(ph * TAU2 * 3.0)
					1: s = sin(ph * TAU2) + 0.5 * sin(ph * TAU2 * 2.0) + 0.25 * sin(ph * TAU2 * 4.0)
					2: s = (ph * 2.0 - 1.0) * 0.6 + sin(ph * TAU2) * 0.4
					3: s = (ph * 2.0 - 1.0) * 0.8
					4: s = (1.0 if ph < 0.5 else -1.0) * 0.5 + sin(ph * TAU2) * 0.3
					5: s = sin(ph * TAU2) + 0.4 * sin(ph * TAU2 * 3.5) * env
					6: s = (1.0 if ph < 0.45 else -1.0) * 0.6 + sin(ph * TAU2) * 0.5
					7:
						v.noise_state = (v.noise_state * 1103515245 + 12345) & 0x7FFFFFFF
						s = (v.noise_state / 1073741824.0) - 1.0
				s *= env * 0.5
			v.age += 1
			var o := start + i
			out[o] = Vector2(out[o].x + s * left, out[o].y + s * right)
		# note: voices finishing mid-chunk simply stop contributing next chunk
		if v.active and v.age > RATE * 30 and not v.drum and v.decay < 1.0:
			v.active = false
