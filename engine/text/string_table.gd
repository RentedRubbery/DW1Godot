class_name TinselStringTable
extends RefCounted

## Text strings from <LANGUAGE>.TXT (ENGLISH.TXT, ...).
##
## Format, worked out from the real file (the ScummVM strres.cpp is not in the
## source set):
##   - The file is a linked list of chunks. Each starts with u32 0x33340001, then
##     u32 = file offset of the NEXT chunk (0 for the last one). Strings follow.
##   - Strings are length-prefixed: u8 length, then that many bytes (the
##     original 8-bit font code page, not Unicode). 0x0A inside a string is a
##     line break. A chunk holds 64 string slots; some chunks carry a few extra
##     trailing records, which no id reaches.
##   - A text id (the numbers scripts and polygons use, e.g. 3993) lives in
##     chunk id >> 6 at slot id & 63. Checked: RINCEROO's tags/dialogue are ids
##     3968-4031 = chunk 62 and read correctly.
## <LANGUAGE>.IDX is NOT the string index: its entries are 0 for tag labels and
## big handle-like numbers for spoken lines, so it is the voice-sample table
## (used by the sound step).

const CHUNK_MAGIC := 0x33340001
const STRINGS_PER_CHUNK := 64

var language: String = ""
var data: PackedByteArray = PackedByteArray()
var _chunk_offsets: PackedInt32Array = PackedInt32Array()
var _cache: Dictionary = {} ## chunk -> Array of PackedByteArray

static func load_language(rm: TinselResourceManager, p_language: String = "ENGLISH") -> TinselStringTable:
	var path := rm.data_dir.resolve(p_language + ".TXT")
	if path == "":
		rm.errors.append("text file %s.TXT not found" % p_language)
		return null
	var t := TinselStringTable.new()
	t.language = p_language
	t.data = FileAccess.get_file_as_bytes(path)
	if not t._index_chunks():
		rm.errors.append("%s.TXT: bad chunk chain" % p_language)
		return null
	return t

func _index_chunks() -> bool:
	var off := 0
	while true:
		if off + 8 > data.size() or data.decode_u32(off) != CHUNK_MAGIC:
			return false
		_chunk_offsets.append(off)
		var next := data.decode_u32(off + 4)
		if next == 0:
			return true
		if next <= off or _chunk_offsets.size() > 100000:
			return false
		off = next
	return false

func chunk_count() -> int:
	return _chunk_offsets.size()

func _chunk_strings(chunk: int) -> Array:
	if _cache.has(chunk):
		return _cache[chunk]
	var out: Array = []
	var off := _chunk_offsets[chunk]
	var end := data.decode_u32(off + 4)
	if end == 0:
		end = data.size()
	var p := off + 8
	while p < end:
		var n := data[p]
		out.append(data.slice(p + 1, p + 1 + n))
		p += 1 + n
	_cache[chunk] = out
	return out

## Raw bytes of a string id ('' when the id is out of range or empty).
func get_bytes(id: int) -> PackedByteArray:
	var extra: Variant = TinselAdditions.extra_text(id)
	if extra != null:
		return String(extra).to_ascii_buffer()
	var chunk := id >> 6
	if id < 0 or chunk >= _chunk_offsets.size():
		return PackedByteArray()
	var strings := _chunk_strings(chunk)
	var slot := id & (STRINGS_PER_CHUNK - 1)
	if slot >= strings.size():
		return PackedByteArray()
	if id >= TinselFixes.DEATH_CAPS_FIRST and id <= TinselFixes.DEATH_CAPS_LAST and TinselFixes.on(TinselFixes.DEATH_CAPS):
		var up := PackedByteArray()
		for c in strings[slot]:
			up.append(c - 32 if c >= 97 and c <= 122 else c)
		return up
	return strings[slot]

## For logging and tests: the bytes as Latin-1 text.
func get_text(id: int) -> String:
	return get_bytes(id).get_string_from_ascii() if false else _latin1(get_bytes(id))

static func _latin1(b: PackedByteArray) -> String:
	var s := ""
	for c in b:
		s += char(c)
	return s
