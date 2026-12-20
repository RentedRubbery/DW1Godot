class_name TinselChunkFile
extends RefCounted

## Walks the chunk chain of a Tinsel 1 scene (.SCN) file.
##
## Source: ScummVM engines/tinsel/scn.cpp FindChunk() and scn.h.
## Each chunk starts with two little-endian u32 values:
##     id          chunk identifier (0x3334xxxx)
##     next        absolute file offset of the next chunk header; 0 = last chunk
## followed by the chunk payload. FindChunk returns header + 8.
##
## Only the chain is walked here. Payload contents are NOT decoded.

const HEADER_SIZE := 8

## Tinsel 1 chunk ids. scn.h lists Tinsel 2 numbering; FindChunk subtracts 1
## from every id >= CHUNK_SCENE (except CHUNK_MBSTRING) for Tinsel 1, so the
## values below are scn.h minus 1 from SCENE onwards.
## Names are ScummVM's. Several are marked "not used!" there, meaning
## ScummVM never searches for them with FindChunk; they still occur in files.
const CHUNK_NAMES_V1 := {
	0x33340001: "STRING",
	0x33340002: "BITMAP",
	0x33340003: "CHARPTR",
	0x33340004: "CHARMATRIX",
	0x33340005: "PALETTE",
	0x33340006: "IMAGE",
	0x33340007: "ANI_FRAME",
	0x33340008: "FILM",
	0x33340009: "FONT",
	0x3334000A: "PCODE",
	0x3334000B: "ENTRANCE",
	0x3334000C: "POLYGONS",
	0x3334000D: "ACTORS",
	0x3334000E: "SCENE",
	0x3334000F: "TOTAL_ACTORS",
	0x33340010: "TOTAL_GLOBALS",
	0x33340011: "TOTAL_OBJECTS",
	0x33340012: "OBJECTS",
	0x33340013: "MIDI",
	0x33340014: "SAMPLE",
	0x33340015: "TOTAL_POLY",
	0x33340022: "MBSTRING",
}

class Chunk extends RefCounted:
	var id: int = 0
	var name: String = ""
	var known: bool = false
	var header_offset: int = 0
	var payload_offset: int = 0
	var next_offset: int = 0
	## Bytes up to the next chunk header. -1 for the last chunk, whose
	## length is not recorded (see max_payload_size).
	var payload_size: int = -1
	## Upper bound: bytes from payload start to end of file.
	var max_payload_size: int = 0

	func is_last() -> bool:
		return next_offset == 0

var label: String = ""
var data: PackedByteArray = PackedByteArray()
var chunks: Array[Chunk] = []
var errors: Array[String] = []
var unknown_ids: Array[int] = []

static func name_for_id(chunk_id: int) -> String:
	return CHUNK_NAMES_V1.get(chunk_id, "UNKNOWN_0x%08X" % chunk_id)

func parse(bytes: PackedByteArray, file_label: String = "") -> bool:
	label = file_label
	data = bytes
	chunks.clear()
	errors.clear()
	unknown_ids.clear()

	var file_size := bytes.size()
	if file_size < HEADER_SIZE:
		errors.append("%s: %d bytes is too small for a chunk header" % [label, file_size])
		return false

	var offset := 0
	while true:
		if offset + HEADER_SIZE > file_size:
			errors.append("%s: chunk header at %d runs past end of file (%d)" % [label, offset, file_size])
			return false

		var chunk := Chunk.new()
		chunk.id = bytes.decode_u32(offset)
		chunk.next_offset = bytes.decode_u32(offset + 4)
		chunk.header_offset = offset
		chunk.payload_offset = offset + HEADER_SIZE
		chunk.max_payload_size = file_size - chunk.payload_offset
		chunk.known = CHUNK_NAMES_V1.has(chunk.id)
		chunk.name = name_for_id(chunk.id)
		if not chunk.known and not unknown_ids.has(chunk.id):
			unknown_ids.append(chunk.id)
		chunks.append(chunk)

		if chunk.next_offset == 0:
			return true # last chunk

		# The next header must lie after this header and inside the file.
		if chunk.next_offset < chunk.payload_offset or chunk.next_offset + HEADER_SIZE > file_size:
			errors.append("%s: chunk %s at %d has next=%d, outside valid range %d..%d" % [
				label, chunk.name, offset, chunk.next_offset, chunk.payload_offset, file_size - HEADER_SIZE])
			return false

		chunk.payload_size = chunk.next_offset - chunk.payload_offset
		offset = chunk.next_offset
	return false # unreachable

## First chunk with this id, like ScummVM's FindChunk. Null if absent.
func find_chunk(chunk_id: int) -> Chunk:
	for chunk in chunks:
		if chunk.id == chunk_id:
			return chunk
	return null

## Payload bytes. For the last chunk this runs to end of file because its
## true length is unknown.
func payload(chunk: Chunk) -> PackedByteArray:
	var end := data.size() if chunk.payload_size < 0 else chunk.payload_offset + chunk.payload_size
	return data.slice(chunk.payload_offset, end)
