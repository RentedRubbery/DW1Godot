extends SceneTree

## Step 1 tests: binary reader, INDEX handle table, SCN chunk chains.
##
## Run from the project folder (after a one-time `godot --headless --import`):
##   godot --headless --path . --script res://tests/test_step1_resources.gd -- --data=<game folder>
## Exit code is 0 if every check passes, 1 otherwise.

var failures := 0
var checks := 0

func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ", message)

func _init() -> void:
	_test_binary_reader()
	_test_handle_math()
	_test_index_parsing_synthetic()
	_test_chunk_chain_synthetic()
	_test_real_data()

	print("%d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)

func _test_binary_reader() -> void:
	var r := TinselBinaryReader.new(PackedByteArray([0x78, 0x56, 0x34, 0x12, 0xFF]))
	_check(r.u32() == 0x12345678, "u32 is little-endian")
	_check(r.u8() == 0xFF, "u8 reads next byte")
	_check(r.errors.is_empty(), "no errors after in-range reads")
	_check(r.u32() == 0, "out-of-range u32 returns 0")
	_check(not r.errors.is_empty(), "out-of-range read records an error")

	var s := TinselBinaryReader.new("dw.scn".to_ascii_buffer() + PackedByteArray([0, 0, 0, 0, 0, 0]))
	_check(s.fixed_string(12) == "dw.scn", "fixed_string stops at NUL padding")

func _test_handle_math() -> void:
	var h := TinselHandleTable.make_handle(5, 0x1234)
	_check(TinselHandleTable.handle_index(h) == 5, "handle index round-trips")
	_check(TinselHandleTable.handle_offset(h) == 0x1234, "handle offset round-trips")
	_check(TinselHandleTable.make_handle(1, 0x800000) == -1, "offset above 23 bits is rejected")
	_check(TinselHandleTable.make_handle(1, 0x7FFFFF) == (1 << 23) | 0x7FFFFF, "max offset fits")

func _index_record(name: String, raw_value: int, reserved: int = 0) -> PackedByteArray:
	var rec := PackedByteArray()
	var name_bytes := name.to_ascii_buffer()
	name_bytes.resize(12)
	rec.append_array(name_bytes)
	rec.resize(20)
	rec.encode_u32(12, raw_value)
	rec.encode_u32(16, reserved)
	return rec

func _test_index_parsing_synthetic() -> void:
	var bytes := PackedByteArray()
	bytes.append_array(_index_record("dw.scn", 0x01000100))
	bytes.append_array(_index_record("Room.SCN", 0x02000200))
	var table := TinselHandleTable.new()
	_check(table.parse(bytes), "valid synthetic INDEX parses")
	_check(table.entries.size() == 2, "two synthetic records")
	_check(table.entries[0].size == 0x100, "size is the low 24 bits")
	_check(table.entries[0].flags == TinselHandleTable.FLAG_PRELOAD, "flags are the top byte")
	_check(table.entries[1].flag_names() == PackedStringArray(["DISCARD"]), "flag names")
	_check(table.find_by_name("ROOM.scn") == 1, "name lookup ignores case")
	_check(table.find_by_name("missing.scn") == -1, "missing name returns -1")

	var bad := TinselHandleTable.new()
	_check(not bad.parse(bytes.slice(0, 39)), "INDEX that is not a multiple of 20 bytes is corrupt")
	_check(not bad.parse(PackedByteArray()), "empty INDEX is corrupt")

	var odd := TinselHandleTable.new()
	_check(odd.parse(_index_record("a.scn", 0x02000010, 0xDEAD)), "non-zero reserved field still parses")
	_check(not odd.warnings.is_empty(), "non-zero reserved field is reported as a warning")

func _chunk(id: int, next: int, payload: PackedByteArray = PackedByteArray()) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(8)
	out.encode_u32(0, id)
	out.encode_u32(4, next)
	out.append_array(payload)
	return out

func _test_chunk_chain_synthetic() -> void:
	# Chunk A at 0 (next=16, 8 payload bytes), chunk B at 16 (last, 4 payload bytes).
	var good := _chunk(0x33340002, 16, PackedByteArray([1, 2, 3, 4, 5, 6, 7, 8]))
	good.append_array(_chunk(0x3334000E, 0, PackedByteArray([9, 9, 9, 9])))
	var file := TinselChunkFile.new()
	_check(file.parse(good, "good"), "valid chain parses")
	_check(file.chunks.size() == 2, "two chunks found")
	_check(file.chunks[0].payload_size == 8, "payload size is distance to next header")
	_check(file.chunks[1].payload_size == -1, "last chunk size is unknown")
	_check(file.find_chunk(0x3334000E) != null, "last chunk is findable, as in FindChunk")
	_check(file.find_chunk(0x33340099) == null, "missing chunk returns null")
	_check(file.payload(file.chunks[0]) == PackedByteArray([1, 2, 3, 4, 5, 6, 7, 8]), "payload slice")

	var zero_len := _chunk(0x33340002, 8)
	zero_len.append_array(_chunk(0x33340003, 0))
	_check(TinselChunkFile.new().parse(zero_len), "zero-length payload (next = header + 8) is allowed")

	var backwards := _chunk(0x33340002, 0)
	backwards.encode_u32(4, 4) # next points inside its own header
	_check(not TinselChunkFile.new().parse(backwards), "next pointer inside own header is rejected")

	var past_end := _chunk(0x33340002, 4096)
	_check(not TinselChunkFile.new().parse(past_end), "next pointer past end of file is rejected")

	var strange := _chunk(0x3334ABCD, 0)
	var strange_file := TinselChunkFile.new()
	_check(strange_file.parse(strange), "unknown id still parses")
	_check(strange_file.unknown_ids == [0x3334ABCD], "unknown id is recorded, not guessed")

func _test_real_data() -> void:
	var data_root := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--data="):
			data_root = arg.substr(7)
	var rm := TinselResourceManager.new()
	if not rm.initialize(data_root):
		print("SKIP real-data tests: ", "; ".join(rm.errors))
		rm.free()
		return

	var table := rm.handles
	print("Real data: %s, %d INDEX records" % [rm.data_dir.root, table.entries.size()])
	_check(table.entries.size() > 0, "INDEX has records")
	_check(table.warnings.is_empty(), "INDEX has no warnings: %s" % str(table.warnings))

	var total_bytes := 0
	var scn_files := 0
	var unknown: Array[int] = []
	var with_scene_chunk := 0
	for entry in table.entries:
		var bytes := rm.get_file_bytes(entry.index)
		_check(not bytes.is_empty(), "%s loads with the size INDEX records" % entry.name)
		total_bytes += bytes.size()
		if not entry.name.to_lower().ends_with(".scn"):
			continue
		scn_files += 1
		var chunk_file := rm.get_chunk_file(entry.index)
		_check(chunk_file != null, "%s chunk chain is well formed" % entry.name)
		if chunk_file == null:
			continue
		for id in chunk_file.unknown_ids:
			if not unknown.has(id):
				unknown.append(id)
		if chunk_file.find_chunk(0x3334000E) != null:
			with_scene_chunk += 1

	print("  %d files, %d .scn, %d bytes verified against INDEX sizes" % [table.entries.size(), scn_files, total_bytes])
	print("  %d scene files contain a SCENE chunk" % with_scene_chunk)
	_check(unknown.is_empty(), "all chunk ids are known Tinsel 1 ids (unknown: %s)" % str(unknown))
	_check(table.entries[0].name.to_lower() == "dw.scn", "first handle is the master scene dw.scn")
	_check((table.entries[0].flags & TinselHandleTable.FLAG_PRELOAD) != 0, "master scene is preloaded")

	var rinceroo := table.find_by_name("rinceroo.scn")
	_check(rinceroo >= 0, "rinceroo.scn (primary test room) is in INDEX")
	if rinceroo >= 0:
		var room := rm.get_chunk_file(rinceroo)
		_check(room != null and room.find_chunk(0x3334000E) != null, "rinceroo.scn has a SCENE chunk")

	# Case-insensitive resolve: INDEX says dw.scn, disk says DW.SCN.
	_check(rm.data_dir.resolve("dw.scn") != "", "lowercase INDEX name resolves to the real file")
	rm.free()
