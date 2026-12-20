class_name TinselBinaryReader
extends RefCounted

## Bounds-checked little-endian reader over a byte array.
##
## All Tinsel resource data read so far is little-endian (handle.cpp uses
## readUint32 and scn.cpp uses READ_32 on little-endian data).
##
## Out-of-range reads never crash. They record an error, return 0 and move
## the cursor to the end, so callers can detect the failure afterwards.

var data: PackedByteArray
var position: int = 0
var errors: Array[String] = []

func _init(bytes: PackedByteArray = PackedByteArray()) -> void:
	data = bytes

static func from_file(path: String) -> TinselBinaryReader:
	if not FileAccess.file_exists(path):
		return null
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.is_empty() and FileAccess.get_open_error() != OK:
		return null
	return TinselBinaryReader.new(bytes)

func size() -> int:
	return data.size()

func remaining() -> int:
	return data.size() - position

func at_end() -> bool:
	return position >= data.size()

func seek(offset: int) -> bool:
	if offset < 0 or offset > data.size():
		errors.append("seek to %d outside 0..%d" % [offset, data.size()])
		return false
	position = offset
	return true

func skip(count: int) -> bool:
	return seek(position + count)

func u8() -> int:
	if not _can_read(1):
		return 0
	var value: int = data[position]
	position += 1
	return value

func u16() -> int:
	if not _can_read(2):
		return 0
	var value := data.decode_u16(position)
	position += 2
	return value

func u32() -> int:
	if not _can_read(4):
		return 0
	var value := data.decode_u32(position)
	position += 4
	return value

func s16() -> int:
	var v := u16()
	return v - 0x10000 if v >= 0x8000 else v

func s32() -> int:
	var v := u32()
	return v - 0x100000000 if v >= 0x80000000 else v

## Reads a u32 at an absolute offset without moving the cursor.
func u32_at(offset: int) -> int:
	if offset < 0 or offset + 4 > data.size():
		errors.append("u32 at %d outside file of %d bytes" % [offset, data.size()])
		return 0
	return data.decode_u32(offset)

func bytes(count: int) -> PackedByteArray:
	if not _can_read(count):
		return PackedByteArray()
	var out := data.slice(position, position + count)
	position += count
	return out

## Reads a fixed-width, NUL-padded ASCII field (for example INDEX file names).
func fixed_string(count: int) -> String:
	var raw := bytes(count)
	var end := raw.find(0)
	if end >= 0:
		raw = raw.slice(0, end)
	return raw.get_string_from_ascii()

func _can_read(count: int) -> bool:
	if count < 0 or position + count > data.size():
		errors.append("read of %d bytes at %d exceeds file of %d bytes" % [count, position, data.size()])
		position = data.size()
		return false
	return true
