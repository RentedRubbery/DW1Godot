class_name TinselSfSynth
extends TinselMidiSynth

## XMIDI sequencer (inherited) + SoundFont voice renderer.
## Linear-interpolated sample playback with SF2 volume envelope, loop, tuning,
## pan, attenuation and a one-pole low-pass for the cutoff generator.
## Bank 0 / program for melodic channels, bank 128 for channel 10 drums
## (falling back to preset 0 of the bank, then to any preset).

const SF_RATE := 44100
const MAX_SF_VOICES := 40

class SfVoice extends RefCounted:
	var active := false
	var channel := 0
	var key := 0
	var floats: PackedFloat32Array
	var pos := 0.0 ## position inside floats
	var step := 1.0
	var loop := false
	var loop_start := 0.0
	var loop_end := 0.0
	var end := 0.0
	var gain := 1.0 ## vel + attenuation
	var pan := 0.5
	var env_level := 0.0 ## 0..1 amplitude
	var stage := 0 ## 0 delay/attack, 1 hold, 2 decay, 3 sustain, 4 release
	var attack_inc := 0.0
	var hold_left := 0
	var decay_mul := 1.0
	var sustain := 1.0
	var release_mul := 0.999
	var lp_a := 1.0
	var lp_z := 0.0
	var exclusive := 0
	var age := 0
	var cents_base := 0.0 ## tuning excluding bend

var sf: TinselSoundfont
var _sv: Array[SfVoice] = []
var _preset_cache: Dictionary = {}

func _init(p_sf: TinselSoundfont) -> void:
	super._init()
	sf = p_sf
	rate = SF_RATE
	for i in MAX_SF_VOICES:
		_sv.append(SfVoice.new())

func _stop_voices() -> void:
	for v in _sv:
		v.active = false

func _any_voice() -> bool:
	for v in _sv:
		if v.active:
			return true
	return false

func _all_off(ch: int) -> void:
	for v in _sv:
		if v.active and v.channel == ch:
			_release(v)

func _release(v: SfVoice) -> void:
	if v.stage != 4:
		v.stage = 4

func _note_off(ch: int, note: int) -> void:
	for v in _sv:
		if v.active and v.channel == ch and v.key == note and v.stage != 4:
			if _sustain[ch] == 0:
				_release(v)
			return

func _preset_for(ch: int) -> TinselSoundfont.Preset:
	var bank := 128 if ch == 9 else 0
	var prog: int = _program[ch] if ch != 9 else 0
	var k := bank * 1000 + prog
	if _preset_cache.has(k):
		return _preset_cache[k]
	var p := sf.find_preset(bank, prog)
	if p == null and ch == 9:
		p = sf.find_preset(128, 0)
	if p == null:
		p = sf.find_preset(0, prog)
	if p == null and not sf.presets.is_empty():
		p = sf.presets[0]
	_preset_cache[k] = p
	return p

func _note_on(ch: int, note: int, vel: int) -> void:
	var preset := _preset_for(ch)
	if preset == null:
		return
	for g in sf.layers_for(preset, note, vel):
		_start_layer(ch, note, vel, g)

func _gi(g: Dictionary, oper: int) -> int:
	return int(g.get(oper, TinselSoundfont._default(oper)))

func _start_layer(ch: int, note: int, vel: int, g: Dictionary) -> void:
	if not g.has(TinselSoundfont.G_SAMPLE_ID):
		return
	var sid: int = g[TinselSoundfont.G_SAMPLE_ID]
	if sid >= sf.samples.size():
		return
	var smp := sf.samples[sid]
	var fl := sf.sample_floats(sid)
	if fl.size() < 2:
		return
	var excl: int = _gi(g, TinselSoundfont.G_EXCLUSIVE)
	if excl != 0:
		for o in _sv:
			if o.active and o.exclusive == excl and o.channel == ch:
				_release(o)
	var v: SfVoice = null
	for c in _sv:
		if not c.active:
			v = c
			break
	if v == null:
		v = _sv[0]
		for c in _sv:
			if c.age > v.age:
				v = c
	v.active = true
	v.channel = ch
	v.key = note
	v.exclusive = excl
	v.floats = fl
	v.age = 0
	var start_off := _gi(g, TinselSoundfont.G_START) + _gi(g, TinselSoundfont.G_START_COARSE) * 32768
	var end_off := _gi(g, TinselSoundfont.G_END) + _gi(g, TinselSoundfont.G_END_COARSE) * 32768
	v.pos = float(maxi(start_off, 0))
	v.end = float(fl.size() + minf(end_off, 0))
	var ls := smp.loop_start - smp.start + _gi(g, TinselSoundfont.G_LOOP_START) + _gi(g, TinselSoundfont.G_LOOP_START_COARSE) * 32768
	var le := smp.loop_end - smp.start + _gi(g, TinselSoundfont.G_LOOP_END) + _gi(g, TinselSoundfont.G_LOOP_END_COARSE) * 32768
	var mode: int = _gi(g, TinselSoundfont.G_SAMPLE_MODES) & 3
	v.loop = (mode == 1 or mode == 3) and le > ls + 1 and le <= fl.size()
	v.loop_start = float(ls)
	v.loop_end = float(le)
	# pitch
	var root: int = _gi(g, TinselSoundfont.G_ROOT_KEY) if g.has(TinselSoundfont.G_ROOT_KEY) and g[TinselSoundfont.G_ROOT_KEY] >= 0 else smp.root_key
	var scale := _gi(g, TinselSoundfont.G_SCALE_TUNING)
	v.cents_base = (note - root) * scale + _gi(g, TinselSoundfont.G_COARSE_TUNE) * 100 + _gi(g, TinselSoundfont.G_FINE_TUNE) + smp.correction
	v.step = float(smp.rate) / rate * pow(2.0, (v.cents_base + _bend[ch] * 100.0) / 1200.0)
	# level: velocity curve and attenuation
	var vv := vel / 127.0
	v.gain = vv * vv * pow(10.0, -_gi(g, TinselSoundfont.G_ATTENUATION) / 200.0)
	v.pan = clampf(0.5 + _gi(g, TinselSoundfont.G_PAN) / 1000.0, 0.0, 1.0)
	# envelope
	v.env_level = 0.0
	v.stage = 0
	var atk := TinselSoundfont.tc_seconds(_gi(g, TinselSoundfont.G_ATTACK))
	v.attack_inc = 1.0 / maxf(atk * rate, 1.0)
	v.hold_left = int(TinselSoundfont.tc_seconds(_gi(g, TinselSoundfont.G_HOLD)) * rate)
	var dec := TinselSoundfont.tc_seconds(_gi(g, TinselSoundfont.G_DECAY))
	var sus_db := clampf(_gi(g, TinselSoundfont.G_SUSTAIN) / 10.0, 0.0, 100.0)
	v.sustain = pow(10.0, -sus_db / 20.0)
	# decay: 100 dB over `dec` seconds
	v.decay_mul = pow(10.0, -5.0 / maxf(dec * rate, 1.0))
	var rel := TinselSoundfont.tc_seconds(_gi(g, TinselSoundfont.G_RELEASE))
	v.release_mul = pow(10.0, -5.0 / maxf(rel * rate, 1.0))
	# low-pass from the cutoff generator
	var fc := _gi(g, TinselSoundfont.G_FILTER_FC)
	if fc >= 13000:
		v.lp_a = 1.0
	else:
		var hz := 8.176 * pow(2.0, fc / 1200.0)
		v.lp_a = clampf(1.0 - exp(-TAU * hz / rate), 0.02, 1.0)
	v.lp_z = 0.0

func _render(out: PackedVector2Array, start: int, count: int) -> void:
	for v in _sv:
		if not v.active:
			continue
		var ch := v.channel
		var cvol := _chan_vol[ch] * _chan_expr[ch]
		var base := volume * v.gain * cvol * cvol * 2.0
		var pan := clampf(v.pan + (_chan_pan[ch] - 0.5), 0.0, 1.0)
		var left := base * cos(pan * PI * 0.5)
		var right := base * sin(pan * PI * 0.5)
		var fl := v.floats
		var step := v.step * pow(2.0, _bend[ch] * 100.0 / 1200.0) if _bend[ch] != 0.0 else v.step
		var pos := v.pos
		var lvl := v.env_level
		var lp := v.lp_z
		var a := v.lp_a
		var filtered := a < 1.0
		var n := fl.size()
		for i in count:
			# envelope
			match v.stage:
				0:
					lvl += v.attack_inc
					if lvl >= 1.0:
						lvl = 1.0
						v.stage = 1
				1:
					v.hold_left -= 1
					if v.hold_left <= 0:
						v.stage = 2
				2:
					lvl *= v.decay_mul
					if lvl <= v.sustain:
						lvl = v.sustain
						v.stage = 3
				4:
					lvl *= v.release_mul
					if lvl < 0.0003:
						v.active = false
						break
			# sample
			var ip := int(pos)
			if ip >= n - 1:
				v.active = false
				break
			var fr := pos - ip
			var s := fl[ip] + (fl[ip + 1] - fl[ip]) * fr
			if filtered:
				lp += a * (s - lp)
				s = lp
			s *= lvl
			var o := start + i
			out[o] = Vector2(out[o].x + s * left, out[o].y + s * right)
			pos += step
			if v.loop and pos >= v.loop_end:
				pos -= (v.loop_end - v.loop_start)
			elif pos >= v.end:
				v.active = false
				break
		v.pos = pos
		v.env_level = lvl
		v.lp_z = lp
		v.age += count
