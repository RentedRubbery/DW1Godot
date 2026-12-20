class_name TinselHandleTable
extends RefCounted

## The INDEX file: Tinsel's table of resource-file handles.
##
## Source: ScummVM engines/tinsel/handle.cpp, Handle::SetupHandleTable().
## Layout and constants below are the Tinsel 1 (Discworld 1) variants.

## Tinsel 1 record: char name[12]; uint32 size_and_flags; uint32 reserved.
## (Tinsel 2 and later use 24-byte records. Not supported here.)
const RECORD_SIZE := 20

## scene.h: SCNHANDLE_SHIFT / OFFSETMASK for Tinsel 0/1.
## A scene handle is (file index << 23) | offset within that file.
const SCNHANDLE_SHIFT := 23
const OFFSET_MASK := 0x007FFFFF

## handle.cpp: the file size lives in the low 24 bits of the size field,
## memory flags live in the top byte.
const FSIZE_MASK := 0x00FFFFFF
const FLAG_PRELOAD := 0x01000000
const FLAG_DISCARD := 0x02000000
const FLAG_SOUND := 0x04000000
const FLAG_GRAPHIC := 0x08000000
const FLAG_COMPRESSED := 0x10000000
const FLAG_LOADED := 0x20000000 ## runtime state in the original, not expected in the file
const FLAG_UNKNOWN := 0x40000000 ## "v3 specific" in ScummVM

class Entry extends RefCounted:
	var index: int = 0
	var name: String = ""
	var file_name: String = "" ## the name on disk when it is not `name` (the .GRA build's NAME.GRA files are presented as NAME.SCN)
	var raw_value: int = 0
	var size: int = 0
	var flags: int = 0
	## The 4 bytes ScummVM skips ("pointer should always be NULL").
	var reserved: int = 0

	func flag_names() -> PackedStringArray:
		var out := PackedStringArray()
		if flags & TinselHandleTable.FLAG_PRELOAD: out.append("PRELOAD")
		if flags & TinselHandleTable.FLAG_DISCARD: out.append("DISCARD")
		if flags & TinselHandleTable.FLAG_SOUND: out.append("SOUND")
		if flags & TinselHandleTable.FLAG_GRAPHIC: out.append("GRAPHIC")
		if flags & TinselHandleTable.FLAG_COMPRESSED: out.append("COMPRESSED")
		if flags & TinselHandleTable.FLAG_LOADED: out.append("LOADED")
		if flags & TinselHandleTable.FLAG_UNKNOWN: out.append("UNKNOWN_0x40")
		return out

var entries: Array[Entry] = []
var errors: Array[String] = []
var warnings: Array[String] = []
var _by_name: Dictionary = {} ## lowercase name -> first index

## Parses INDEX bytes. Returns false (with errors filled in) if corrupt,
## using the same corruption rule as ScummVM: size must be a non-zero
## multiple of the record size.
func parse(bytes: PackedByteArray, label: String = "INDEX") -> bool:
	entries.clear()
	errors.clear()
	warnings.clear()
	_by_name.clear()

	if bytes.size() == 0 or bytes.size() % RECORD_SIZE != 0:
		errors.append("%s is corrupt: %d bytes is not a non-zero multiple of %d" % [label, bytes.size(), RECORD_SIZE])
		return false

	var reader := TinselBinaryReader.new(bytes)
	var count := bytes.size() / RECORD_SIZE
	for i in count:
		var entry := Entry.new()
		entry.index = i
		entry.name = reader.fixed_string(12)
		entry.raw_value = reader.u32()
		entry.size = entry.raw_value & FSIZE_MASK
		entry.flags = entry.raw_value & ~FSIZE_MASK & 0xFFFFFFFF
		entry.reserved = reader.u32()
		if entry.reserved != 0:
			warnings.append("%s record %d (%s): reserved field is 0x%08X, ScummVM expects 0" % [label, i, entry.name, entry.reserved])
		if entry.name.is_empty():
			warnings.append("%s record %d has an empty file name" % [label, i])
		var key := entry.name.to_lower()
		if _by_name.has(key):
			warnings.append("%s record %d duplicates file name '%s' (first at %d)" % [label, i, entry.name, _by_name[key]])
		else:
			_by_name[key] = i
		entries.append(entry)

	if not reader.errors.is_empty():
		errors.append_array(reader.errors)
		return false
	return true

## True when this INDEX lists the earlier CD v1 build: its scene files are NAME.GRA where the CD v2 files have NAME.SCN (DW.GRA is the
## master script). Decided from the names the INDEX holds, since the INDEX file itself is called INDEX in both.
func looks_like_gra() -> bool:
	return _by_name.has("dw.gra") and not _by_name.has("dw.scn")

## The scenes are the same kind of file, so they are presented under the usual NAME.SCN, and everything that looks files up by name
## works unchanged. `file_name` keeps the real name. `gra_named` stays true so the rest of the program can tell the builds apart.
var gra_named := false

func use_gra_names() -> void:
	gra_named = true
	_by_name.clear()
	for e in entries:
		if e.file_name == "":
			e.file_name = e.name
		if e.name.to_lower().ends_with(".gra"):
			e.name = e.name.left(e.name.length() - 4) + ".scn"
		var key := e.name.to_lower()
		if not _by_name.has(key):
			_by_name[key] = e.index

## Adds a record at the end (a file that is not in the INDEX on disk). Returns its index.
func append_entry(file_name: String, size: int, flags: int = FLAG_GRAPHIC) -> int:
	var entry := Entry.new()
	entry.index = entries.size()
	entry.name = file_name
	entry.size = size & FSIZE_MASK
	entry.flags = flags
	entry.raw_value = entry.size | flags
	entries.append(entry)
	var key := file_name.to_lower()
	if not _by_name.has(key):
		_by_name[key] = entry.index
	return entry.index

func get_entry(index: int) -> Entry:
	if index < 0 or index >= entries.size():
		return null
	return entries[index]

## Case-insensitive lookup of the first record with this exact file name.
func find_by_name(file_name: String) -> int:
	return _by_name.get(file_name.to_lower(), -1)

static func handle_index(scn_handle: int) -> int:
	return scn_handle >> SCNHANDLE_SHIFT

static func handle_offset(scn_handle: int) -> int:
	return scn_handle & OFFSET_MASK

## Returns -1 if the offset does not fit in the 23-bit offset field.
static func make_handle(file_index: int, offset: int) -> int:
	if offset < 0 or offset > OFFSET_MASK or file_index < 0:
		return -1
	return (file_index << SCNHANDLE_SHIFT) | offset
