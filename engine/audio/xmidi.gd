class_name TinselXmidi
extends RefCounted

## XMIDI (Miles "eXtended MIDI") reader for the sequences in MIDI.DAT.
##
## MIDI.DAT: a u32 header word, then back-to-back records [u32 LE size][IFF data].
## A PLAYMIDI handle is the file offset of a record's size word (checked: 154
## records, 635944 is one). IFF lengths are big-endian:
##   FORM XDIR { INFO }  CAT XMID { FORM XMID { TIMB, EVNT } ... }
## EVNT: bytes < 0x80 are delays (summed, units of 1/120 s); 0x9n note-on is
## followed by note, velocity and a VLQ duration (there are no note-offs);
## 0xFF is a meta event. Controllers 116 (FOR loop, value = repeat count, 0 =
## forever) and 117 (NEXT) mark loops; 110-115 and 118-120 are driver hints.
## Timing: 60 ppqn at the default 500000 us tempo = 120 ticks per second.

const TICKS_PER_SECOND := 120.0

var times: PackedInt32Array = PackedInt32Array()
var status: PackedByteArray = PackedByteArray() ## full status byte (type | channel)
var data1: PackedByteArray = PackedByteArray()
var data2: PackedByteArray = PackedByteArray()
var length_ticks: int = 0
## True when the sequence has a FOR(0)..NEXT pair: it repeats forever by itself, whatever PLAYMIDI's loop flag says
## (all but a handful of the 154 tunes do).
var loops_forever: bool = false
var timbres: Array = [] ## [patch, bank] pairs from TIMB
var errors: PackedStringArray = PackedStringArray()

static func be32(b: PackedByteArray, o: int) -> int:
	return (b[o] << 24) | (b[o + 1] << 16) | (b[o + 2] << 8) | b[o + 3]

## Parse the first sequence of an XMIDI record. `record` starts at "FORM".
static func parse(record: PackedByteArray) -> TinselXmidi:
	var x := TinselXmidi.new()
	# find FORM XMID -> EVNT (and TIMB) without trusting the nesting too much
	var evnt_at := -1
	var evnt_len := 0
	var i := 0
	while i + 8 <= record.size():
		var tag := record.slice(i, i + 4).get_string_from_ascii()
		if tag == "FORM" or tag == "CAT ":
			i += 12 # tag + length + form type
			continue
		var len := be32(record, i + 4)
		if tag == "TIMB":
			var n := record.decode_u16(i + 8)
			for k in n:
				x.timbres.append([record[i + 10 + 2 * k], record[i + 11 + 2 * k]])
		elif tag == "EVNT":
			evnt_at = i + 8
			evnt_len = len
			break
		i += 8 + len + (len & 1)
	if evnt_at < 0:
		x.errors.append("no EVNT chunk")
		return x
	x._read_events(record, evnt_at, mini(evnt_at + evnt_len, record.size()))
	return x

func _read_events(b: PackedByteArray, p: int, end: int) -> void:
	var t := 0
	var raw: Array = [] # [time, order, status, d1, d2]
	var order := 0
	while p < end:
		var c := b[p]
		if c < 0x80:
			t += c
			p += 1
			continue
		p += 1
		if c == 0xFF:
			var mtype := b[p]
			p += 1
			var mlen := 0
			while true:
				var v := b[p]
				p += 1
				mlen = (mlen << 7) | (v & 0x7F)
				if v < 0x80:
					break
			if mtype == 0x2F:
				break
			p += mlen # tempo (0x51) is ignored: XMIDI timing is fixed at 120 Hz
			continue
		var hi := c & 0xF0
		if hi == 0x90:
			var note := b[p]
			var vel := b[p + 1]
			p += 2
			var dur := 0
			while true:
				var v := b[p]
				p += 1
				dur = (dur << 7) | (v & 0x7F)
				if v < 0x80:
					break
			raw.append([t, order, c, note, vel])
			order += 1
			raw.append([t + dur, order, 0x80 | (c & 0x0F), note, 0])
			order += 1
		elif hi == 0xC0 or hi == 0xD0:
			raw.append([t, order, c, b[p], 0])
			order += 1
			p += 1
		else:
			raw.append([t, order, c, b[p], b[p + 1]])
			order += 1
			p += 2
	raw.sort_custom(func(a, b2): return a[0] < b2[0] or (a[0] == b2[0] and a[1] < b2[1]))
	for e in raw:
		times.append(e[0])
		status.append(e[2])
		data1.append(e[3])
		data2.append(e[4])
		length_ticks = maxi(length_ticks, e[0])
		if (e[2] & 0xF0) == 0xB0 and e[3] == 116 and e[4] == 0:
			loops_forever = true

func event_count() -> int:
	return times.size()

func length_seconds() -> float:
	return length_ticks / TICKS_PER_SECOND

## Reads a record from MIDI.DAT by PLAYMIDI handle.
static func load_handle(rm: TinselResourceManager, handle: int) -> TinselXmidi:
	var path := rm.data_dir.resolve("MIDI.DAT")
	if path == "":
		rm.errors.append("MIDI.DAT not found")
		return null
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null or handle < 0 or handle + 8 > f.get_length():
		rm.errors.append("bad MIDI handle %d" % handle)
		return null
	f.seek(handle)
	var size := f.get_32()
	var record := f.get_buffer(size)
	if record.size() < 12 or record.slice(0, 4).get_string_from_ascii() != "FORM":
		rm.errors.append("MIDI handle %d is not an XMIDI record" % handle)
		return null
	return parse(record)
