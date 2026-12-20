class_name TinselSoundfont
extends RefCounted

## SoundFont 2 (.sf2) reader: presets, instruments, zones, sample headers and
## the 16-bit sample pool. Only what the XMIDI player needs. No instrument data
## ships with the project; the user supplies an .sf2.
##
## Generator numbers used (SF2 spec 2.01 section 8.1.2): 0/1 start/end offset,
## 2/3 loop start/end offset, 8 filter cutoff, 17 pan, 33-38 volume envelope
## (delay, attack, hold, decay, sustain, release), 41 instrument, 43 key range,
## 44 velocity range, 45/12/4 coarse offsets, 48 attenuation, 50 coarse loop end,
## 51/52 coarse/fine tune, 53 sample id, 54 sample modes, 56 scale tuning,
## 57 exclusive class, 58 root key override.

const G_START := 0
const G_END := 1
const G_LOOP_START := 2
const G_LOOP_END := 3
const G_START_COARSE := 4
const G_FILTER_FC := 8
const G_END_COARSE := 12
const G_PAN := 17
const G_ATTACK := 34
const G_HOLD := 35
const G_DECAY := 36
const G_SUSTAIN := 37
const G_RELEASE := 38
const G_INSTRUMENT := 41
const G_KEY_RANGE := 43
const G_VEL_RANGE := 44
const G_LOOP_START_COARSE := 45
const G_ATTENUATION := 48
const G_LOOP_END_COARSE := 50
const G_COARSE_TUNE := 51
const G_FINE_TUNE := 52
const G_SAMPLE_ID := 53
const G_SAMPLE_MODES := 54
const G_SCALE_TUNING := 56
const G_EXCLUSIVE := 57
const G_ROOT_KEY := 58

class Sample extends RefCounted:
	var name := ""
	var start := 0
	var end := 0
	var loop_start := 0
	var loop_end := 0
	var rate := 44100
	var root_key := 60
	var correction := 0 ## cents
	var floats: PackedFloat32Array ## decoded lazily (start..end)

## One zone: generators as {oper: value}; ranges stored as Vector2i.
class Zone extends RefCounted:
	var gens: Dictionary = {}

class Instrument extends RefCounted:
	var name := ""
	var global_zone: Zone
	var zones: Array[Zone] = []

class Preset extends RefCounted:
	var name := ""
	var program := 0
	var bank := 0
	var global_zone: Zone
	var zones: Array[Zone] = [] ## each has G_INSTRUMENT

var path := ""
var presets: Array[Preset] = []
var instruments: Array[Instrument] = []
var samples: Array[Sample] = []
var smpl_offset := 0 ## file offset of the sample pool
var _file_bytes: PackedByteArray ## whole file (the pool is read from here)
var error := ""

static func load_file(p_path: String) -> TinselSoundfont:
	var f := TinselSoundfont.new()
	f.path = p_path
	f._file_bytes = FileAccess.get_file_as_bytes(p_path)
	if f._file_bytes.size() < 12 or f._file_bytes.slice(0, 4).get_string_from_ascii() != "RIFF" or f._file_bytes.slice(8, 12).get_string_from_ascii() != "sfbk":
		f.error = "not a SoundFont 2 file"
		return null
	if not f._parse():
		return null
	return f

func _parse() -> bool:
	var b := _file_bytes
	var pdta := {}
	var p := 12
	while p + 8 <= b.size():
		var tag := b.slice(p, p + 4).get_string_from_ascii()
		var len := b.decode_u32(p + 4)
		if tag == "LIST":
			var kind := b.slice(p + 8, p + 12).get_string_from_ascii()
			var q := p + 12
			var end := p + 8 + len
			while q + 8 <= end:
				var t2 := b.slice(q, q + 4).get_string_from_ascii()
				var l2 := b.decode_u32(q + 4)
				if kind == "sdta" and t2 == "smpl":
					smpl_offset = q + 8
				elif kind == "pdta":
					pdta[t2] = [q + 8, l2]
				q += 8 + l2 + (l2 & 1)
		p += 8 + len + (len & 1)
	for need in ["phdr", "pbag", "pgen", "inst", "ibag", "igen", "shdr"]:
		if not pdta.has(need):
			error = "missing %s chunk" % need
			return false
	if smpl_offset == 0:
		error = "no sample data"
		return false
	_read_samples(pdta["shdr"])
	_read_instruments(pdta["inst"], pdta["ibag"], pdta["igen"])
	_read_presets(pdta["phdr"], pdta["pbag"], pdta["pgen"])
	return true

func _read_samples(c: Array) -> void:
	var n: int = c[1] / 46
	for i in n - 1: # last record is the EOS terminator
		var o: int = c[0] + i * 46
		var s := Sample.new()
		s.name = _file_bytes.slice(o, o + 20).get_string_from_ascii()
		s.start = _file_bytes.decode_u32(o + 20)
		s.end = _file_bytes.decode_u32(o + 24)
		s.loop_start = _file_bytes.decode_u32(o + 28)
		s.loop_end = _file_bytes.decode_u32(o + 32)
		s.rate = _file_bytes.decode_u32(o + 36)
		s.root_key = _file_bytes[o + 40]
		s.correction = _file_bytes.decode_s8(o + 41) if false else (_file_bytes[o + 41] - 256 if _file_bytes[o + 41] > 127 else _file_bytes[o + 41])
		samples.append(s)

func _gen_value(oper: int, o: int) -> Variant:
	if oper == G_KEY_RANGE or oper == G_VEL_RANGE:
		return Vector2i(_file_bytes[o], _file_bytes[o + 1])
	var v := _file_bytes.decode_u16(o)
	if oper == G_INSTRUMENT or oper == G_SAMPLE_ID:
		return v
	return v - 65536 if v > 32767 else v

func _read_zones(bag: Array, gen: Array, first: int, last: int) -> Array[Zone]:
	var out: Array[Zone] = []
	for z in range(first, last):
		var g0 := _file_bytes.decode_u16(bag[0] + z * 4)
		var g1 := _file_bytes.decode_u16(bag[0] + (z + 1) * 4)
		var zone := Zone.new()
		for g in range(g0, g1):
			var o: int = gen[0] + g * 4
			var oper := _file_bytes.decode_u16(o)
			zone.gens[oper] = _gen_value(oper, o + 2)
		out.append(zone)
	return out

func _read_instruments(inst: Array, bag: Array, gen: Array) -> void:
	var n: int = inst[1] / 22
	for i in n - 1:
		var o: int = inst[0] + i * 22
		var ins := Instrument.new()
		ins.name = _file_bytes.slice(o, o + 20).get_string_from_ascii()
		var b0 := _file_bytes.decode_u16(o + 20)
		var b1 := _file_bytes.decode_u16(o + 22 + 20)
		var zs := _read_zones(bag, gen, b0, b1)
		for z in zs:
			if not z.gens.has(G_SAMPLE_ID) and ins.global_zone == null and ins.zones.is_empty():
				ins.global_zone = z
			else:
				ins.zones.append(z)
		instruments.append(ins)

func _read_presets(phdr: Array, bag: Array, gen: Array) -> void:
	var n: int = phdr[1] / 38
	for i in n - 1:
		var o: int = phdr[0] + i * 38
		var pr := Preset.new()
		pr.name = _file_bytes.slice(o, o + 20).get_string_from_ascii()
		pr.program = _file_bytes.decode_u16(o + 20)
		pr.bank = _file_bytes.decode_u16(o + 22)
		var b0 := _file_bytes.decode_u16(o + 24)
		var b1 := _file_bytes.decode_u16(o + 38 + 24)
		var zs := _read_zones(bag, gen, b0, b1)
		for z in zs:
			if not z.gens.has(G_INSTRUMENT) and pr.global_zone == null and pr.zones.is_empty():
				pr.global_zone = z
			else:
				pr.zones.append(z)
		presets.append(pr)

func find_preset(bank: int, program: int) -> Preset:
	for p in presets:
		if p.bank == bank and p.program == program:
			return p
	return null

## Decoded float samples (-1..1) of a sample header, cached.
func sample_floats(idx: int) -> PackedFloat32Array:
	var s := samples[idx]
	if s.floats.is_empty():
		var n := s.end - s.start
		var out := PackedFloat32Array()
		out.resize(maxi(n, 0))
		var base := smpl_offset + s.start * 2
		for i in n:
			var v := _file_bytes.decode_s16(base + i * 2)
			out[i] = v / 32768.0
		s.floats = out
	return s.floats

## Everything needed to play (key, velocity) on a preset: one entry per layer,
## generators resolved (instrument value + preset value, defaults filled in).
func layers_for(preset: Preset, key: int, vel: int) -> Array:
	var out: Array = []
	for pz in preset.zones:
		if not _in_range(pz, key, vel):
			continue
		if preset.global_zone != null and not _in_range(preset.global_zone, key, vel):
			continue
		var ins: Instrument = instruments[pz.gens[G_INSTRUMENT]]
		for iz in ins.zones:
			if not _in_range(iz, key, vel):
				continue
			var g := {}
			if ins.global_zone != null:
				g.merge(ins.global_zone.gens)
			g.merge(iz.gens, true)
			# preset-level generators add to instrument-level ones (not ranges/ids)
			var pg := {}
			if preset.global_zone != null:
				pg.merge(preset.global_zone.gens)
			pg.merge(pz.gens, true)
			for k in pg:
				if k in [G_KEY_RANGE, G_VEL_RANGE, G_INSTRUMENT, G_SAMPLE_ID, G_SAMPLE_MODES, G_EXCLUSIVE, G_ROOT_KEY]:
					continue
				g[k] = int(g.get(k, _default(k))) + int(pg[k])
			out.append(g)
	return out

func _in_range(z: Zone, key: int, vel: int) -> bool:
	if z.gens.has(G_KEY_RANGE):
		var r: Vector2i = z.gens[G_KEY_RANGE]
		if key < r.x or key > r.y:
			return false
	if z.gens.has(G_VEL_RANGE):
		var r2: Vector2i = z.gens[G_VEL_RANGE]
		if vel < r2.x or vel > r2.y:
			return false
	return true

static func _default(oper: int) -> int:
	match oper:
		G_FILTER_FC: return 13500
		G_ATTACK, G_HOLD, G_DECAY, G_RELEASE: return -12000
		G_SCALE_TUNING: return 100
		_: return 0

## Timecents -> seconds.
static func tc_seconds(tc: int) -> float:
	return pow(2.0, tc / 1200.0)
