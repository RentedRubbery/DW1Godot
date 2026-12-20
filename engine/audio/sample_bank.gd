class_name TinselSampleBank
extends RefCounted

## Digital samples (sound effects and speech) from <LANGUAGE>.SMP.
##
## <LANGUAGE>.IDX is a u32 array indexed by sample id: the offset of that sample
## inside <LANGUAGE>.SMP (0 = none; tag labels have none; effects start at 6001;
## spoken lines use their text id). Verified on the real file: each record is
##   u32 LE byte count, then that many unsigned 8-bit PCM bytes (silence = 0x80)
## and consecutive offsets differ by count + 4. The sample rate is not stored;
## 22050 Hz fits every line (a 41-character line is 2.1 s) - unverified.

const RATE := 22050

var index: PackedInt32Array = PackedInt32Array()
var smp_path: String = ""
var language: String = "ENGLISH"
var _cache: Dictionary = {} ## id -> AudioStreamWAV

func _init(rm: TinselResourceManager, p_language: String = "ENGLISH") -> void:
	language = p_language
	var idx_path := rm.data_dir.resolve(language + ".IDX")
	if idx_path != "":
		var b := FileAccess.get_file_as_bytes(idx_path)
		index.resize(b.size() / 4)
		for i in index.size():
			index[i] = b.decode_u32(i * 4)
	smp_path = rm.data_dir.resolve(language + ".SMP")

## S60 (bugs 15 and 18): a clip the original recorded wrongly can be replaced by <id>.wav (8-bit mono PCM, 22050 Hz) in an
## "alternate_voice_clips" folder next to the .SMP file. Nothing is changed in the game's own files, and nothing is shipped.
func _alt(id: int) -> Variant:
	var new_line := id >= TinselAdditions.FIRST_NEW_TEXT_ID and TinselAdditions.on(TinselAdditions.DUNGEON_CELL_LABEL)
	if not (TinselFixes.on(TinselFixes.ALT_VOICE_CLIPS) or new_line) or smp_path == "":
		return null
	if _alt_cache.has(id):
		return _alt_cache[id]
	var found: Variant = null
	var dir := smp_path.get_base_dir()
	for d in DirAccess.get_directories_at(dir):
		if d.to_lower() == "alternate_voice_clips":
			for f in DirAccess.get_files_at(dir.path_join(d)):
				if f.to_lower() == "%d.wav" % id:
					found = _read_wav(dir.path_join(d).path_join(f))
	_alt_cache[id] = found
	return found

## Unsigned 8-bit mono PCM at RATE, or null.
static func _read_wav(path: String) -> Variant:
	var b := FileAccess.get_file_as_bytes(path)
	if b.size() < 44 or b.slice(0, 4).get_string_from_ascii() != "RIFF":
		return null
	var pos := 12
	var ok := false
	while pos + 8 <= b.size():
		var tag := b.slice(pos, pos + 4).get_string_from_ascii()
		var n := b.decode_u32(pos + 4)
		if tag == "fmt ":
			ok = b.decode_u16(pos + 8) == 1 and b.decode_u16(pos + 10) == 1 and b.decode_u32(pos + 12) == RATE and b.decode_u16(pos + 22) == 8
		elif tag == "data":
			if not ok:
				return null
			return b.slice(pos + 8, mini(pos + 8 + n, b.size()))
		pos += 8 + n + (n & 1)
	return null

var _alt_cache: Dictionary = {}

func has_data_file() -> bool:
	return smp_path != ""

func offset_of(id: int) -> int:
	return index[id] if id >= 0 and id < index.size() else 0

func exists(id: int) -> bool:
	return has_data_file() and (offset_of(id) != 0 or _alt(id) != null)

## Raw unsigned 8-bit samples of an id (empty if missing or the record is bad).
func read_pcm(id: int) -> PackedByteArray:
	if not exists(id):
		return PackedByteArray()
	var alt: Variant = _alt(id)
	if alt != null:
		return alt
	var f := FileAccess.open(smp_path, FileAccess.READ)
	if f == null:
		return PackedByteArray()
	var off := offset_of(id)
	if off + 4 > f.get_length():
		return PackedByteArray()
	f.seek(off)
	var n := f.get_32()
	if n <= 0 or off + 4 + n > f.get_length():
		return PackedByteArray()
	return f.get_buffer(n)

func length_frames(id: int) -> int:
	if not exists(id):
		return 0
	var alt: Variant = _alt(id)
	if alt != null:
		return alt.size()
	var f := FileAccess.open(smp_path, FileAccess.READ)
	if f == null or offset_of(id) + 4 > f.get_length():
		return 0
	f.seek(offset_of(id))
	return f.get_32()

func length_seconds(id: int) -> float:
	return length_frames(id) / float(RATE)

## Godot stream (cached). Godot's 8-bit PCM is signed, so every byte is re-centred.
func stream(id: int) -> AudioStreamWAV:
	if _cache.has(id):
		return _cache[id]
	var pcm := read_pcm(id)
	if pcm.is_empty():
		return null
	for i in pcm.size():
		pcm[i] = (pcm[i] - 128) & 0xFF
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_8_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = pcm
	if _cache.size() > 64:
		_cache.clear()
	_cache[id] = w
	return w
