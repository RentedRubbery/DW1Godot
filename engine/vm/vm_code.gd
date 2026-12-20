class_name TinselVmCode
extends RefCounted

## Fetches the byte range a p-code handle refers to: from the handle's offset
## to the end of the PCODE chunk that contains it (ScummVM LockMem gives a
## pointer; jumps are offsets from it, so only the start matters, but we
## need a bounded array).

static func at_handle(rm: TinselResourceManager, handle: int) -> PackedByteArray:
	if handle >= TinselAdditions.VIRTUAL_SCRIPT_BASE:
		return TinselAdditions.virtual_script(handle)
	var file_index := TinselHandleTable.handle_index(handle)
	var offset := TinselHandleTable.handle_offset(handle)
	var cf := rm.get_chunk_file(file_index)
	if cf == null:
		return PackedByteArray()
	for chunk in cf.chunks:
		if chunk.name != "PCODE":
			continue
		var end: int = chunk.payload_offset + chunk.max_payload_size
		if chunk.payload_size >= 0:
			end = chunk.payload_offset + chunk.payload_size
		if offset >= chunk.payload_offset and offset < end:
			return TinselScriptPatches.apply(handle, cf.data.slice(offset, end))
	rm.errors.append("handle 0x%08X is not inside a PCODE chunk" % handle)
	return PackedByteArray()

## Bytes from a handle to the end of whichever chunk contains it (FONT records,
## string tables... anything that is not p-code).
static func chunk_bytes_at(rm: TinselResourceManager, handle: int) -> PackedByteArray:
	var cf := rm.get_chunk_file(TinselHandleTable.handle_index(handle))
	if cf == null:
		return PackedByteArray()
	var offset := TinselHandleTable.handle_offset(handle)
	for chunk in cf.chunks:
		var end: int = chunk.payload_offset + (chunk.max_payload_size if chunk.payload_size < 0 else chunk.payload_size)
		if offset >= chunk.payload_offset and offset < end:
			return cf.data.slice(offset, end)
	return PackedByteArray()
