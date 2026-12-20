class_name TinselResourceManager
extends Node

## Resource abstraction for original Tinsel data.
##
## Do not invent final binary formats here. Implement parsers from the
## original Tinsel/ScummVM source and reverse-engineering notes.
##
## Implemented so far (see docs/RESOURCE_FORMATS.md):
##   - locating the game data folder
##   - the INDEX handle table (handle.cpp SetupHandleTable)
##   - loading a handle's file with the size check from handle.cpp LoadFile
##   - walking a scene file's chunk chain (scn.cpp FindChunk)
##   - reading through scene handles (reader_at)

var loaded: Dictionary = {}
var data_dir: TinselDataDirectory
var handles: TinselHandleTable
var errors: Array[String] = []
var _chunk_cache: Dictionary = {} ## file index -> TinselChunkFile
var _file_cache: Dictionary = {} ## file index -> PackedByteArray
var _virtual: Dictionary = {} ## file index -> bytes of files added at run time (see add_virtual_file)

## Finds the data folder (or uses data_root if given) and loads INDEX.
## Returns false and fills `errors` on failure.
func initialize(data_root: String = "") -> bool:
	errors.clear()
	_chunk_cache.clear()
	_file_cache.clear()
	_virtual.clear()

	var root := data_root
	if root == "":
		root = TinselDataDirectory.locate()
	if root == "":
		errors.append("No Discworld data folder found. Looked in: " + ", ".join(TinselDataDirectory.candidate_paths()))
		return false

	data_dir = TinselDataDirectory.new()
	if not data_dir.open(root):
		errors.append("'%s' does not exist or has no INDEX file" % root)
		return false

	var index_path := data_dir.resolve("INDEX")
	handles = TinselHandleTable.new()
	if not handles.parse(FileAccess.get_file_as_bytes(index_path), index_path):
		errors.append_array(handles.errors)
		return false
	if handles.looks_like_gra():
		handles.use_gra_names() # (the earlier CD v1 build: NAME.GRA scene files, but the index is INDEX as always)
	return true

## Raw bytes of the file behind a handle table entry. Like handle.cpp
## LoadFile, a file whose size differs from the INDEX record is corrupt.
## Registers a file that is not in the INDEX on disk (the scene manager, relocated in memory).
## Returns its handle-table index, i.e. the number its handles must carry.
func add_virtual_file(file_name: String, bytes: PackedByteArray) -> int:
	var idx := handles.append_entry(file_name, bytes.size())
	_virtual[idx] = bytes
	return idx

func get_file_bytes(file_index: int) -> PackedByteArray:
	if _virtual.has(file_index):
		return _virtual[file_index]
	var entry := handles.get_entry(file_index) if handles else null
	if entry == null:
		errors.append("no handle table entry %d" % file_index)
		return PackedByteArray()
	var path := data_dir.resolve(entry.file_name if entry.file_name != "" else entry.name)
	if path == "":
		errors.append("file not found: %s" % entry.name)
		return PackedByteArray()
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.size() != entry.size:
		errors.append("file is corrupt: %s is %d bytes, INDEX says %d" % [entry.name, bytes.size(), entry.size])
		return PackedByteArray()
	return bytes

## Parsed chunk chain of a scene file, cached. Null on failure.
func get_chunk_file(file_index: int) -> TinselChunkFile:
	if _chunk_cache.has(file_index):
		return _chunk_cache[file_index]
	var bytes := get_file_bytes(file_index)
	if bytes.is_empty():
		return null
	var chunk_file := TinselChunkFile.new()
	var entry := handles.get_entry(file_index)
	if not chunk_file.parse(bytes, entry.name):
		errors.append_array(chunk_file.errors)
		return null
	_chunk_cache[file_index] = chunk_file
	return chunk_file

## A reader over the file a scene handle points into, already positioned at
## the handle's offset. Null (with an error recorded) if the handle's file is
## missing or the offset is outside it. File bytes are cached after the first
## load because handles are dereferenced constantly.
func reader_at(handle: int) -> TinselBinaryReader:
	var file_index := TinselHandleTable.handle_index(handle)
	var offset := TinselHandleTable.handle_offset(handle)
	var bytes := _cached_file_bytes(file_index)
	if bytes.is_empty():
		errors.append("handle 0x%08X: file %d could not be loaded" % [handle, file_index])
		return null
	if offset >= bytes.size():
		errors.append("handle 0x%08X: offset %d is outside file %d (%d bytes)" % [handle, offset, file_index, bytes.size()])
		return null
	var reader := TinselBinaryReader.new(bytes)
	reader.seek(offset)
	return reader

func _cached_file_bytes(file_index: int) -> PackedByteArray:
	if _file_cache.has(file_index):
		return _file_cache[file_index]
	var bytes := get_file_bytes(file_index)
	if not bytes.is_empty():
		_file_cache[file_index] = bytes
	return bytes

func load_resource(resource_id: int, resource_type: String) -> Variant:
	var key := "%s:%d" % [resource_type, resource_id]
	if loaded.has(key):
		return loaded[key]
	return null

func unload_resource(resource_id: int, resource_type: String) -> void:
	loaded.erase("%s:%d" % [resource_type, resource_id])
