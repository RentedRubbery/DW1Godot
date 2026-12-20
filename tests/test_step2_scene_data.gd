extends SceneTree

## Step 2 tests: p-code disassembler, structure readers, image decoder,
## static background loading.
##
## Run from the project folder:
##   godot --headless --path . --script res://tests/test_step2_scene_data.gd -- --data=<game folder>
## Exit code is 0 if every check passes, 1 otherwise.

var failures := 0
var checks := 0

## MD5 of the decoded RINCEROO background (RGBA8, 320x200). Produced by an
## independent Python implementation of graphics.cpp WrtNonZero, and the
## picture was inspected by eye (Rincewind's room) before this was recorded.
const RINCEROO_BACKGROUND_MD5 := "9288f4f55cb8b912f847018ee6c75af4"

func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ", message)

func _init() -> void:
	_test_library_table()
	_test_disassembler()
	_test_struct_readers()
	_test_image_decoder_synthetic()
	_test_real_data()
	print("%d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)

func _test_library_table() -> void:
	_check(TinselDw1Library.NAMES.size() == 125, "DW1 library table has 125 entries")
	_check(TinselDw1Library.index_of("BACKGROUND") == 11, "BACKGROUND is library call 11")
	_check(TinselDw1Library.name_of(14) == "CONTROL", "library call 14 is CONTROL")
	_check(TinselDw1Library.name_of(999).begins_with("UNKNOWN_LIB_"), "out-of-range library call is labelled unknown")

func _test_disassembler() -> void:
	var errors: Array[String] = []
	# ZERO; GSTORE|16bit 101; FILM(32-bit) 0x09052AB8; LIBCALL|8bit 11; HALT
	var code := PackedByteArray([2, 12 | 0x80, 101, 0, 6, 0xB8, 0x2A, 0x05, 0x09, 14 | 0x40, 11, 0])
	var ins := TinselPCodeDisassembler.disassemble(code, 0, false, errors)
	_check(errors.is_empty(), "valid code decodes without errors")
	_check(ins.size() == 5, "five instructions decoded")
	_check(ins[1].name == "GSTORE" and ins[1].operand == 101 and ins[1].ip == 1, "16-bit operand and ip")
	_check(ins[2].name == "FILM" and (ins[2].operand & 0xFFFFFFFF) == 0x09052AB8 and ins[2].ip == 4, "32-bit operand")
	_check(ins[3].name == "LIBCALL" and ins[3].operand == 11 and ins[3].length == 2, "8-bit operand")
	_check(ins[4].name == "HALT" and not ins[4].has_operand, "HALT has no operand")

	var negative := TinselPCodeDisassembler.disassemble(PackedByteArray([1 | 0x40, 0xFF, 17 | 0x80, 0x00, 0x80]), 0, false, errors)
	_check(negative[0].operand == -1, "8-bit operand is sign extended")
	_check(negative[1].operand == -32768, "16-bit operand is sign extended")

	var bad_errors: Array[String] = []
	TinselPCodeDisassembler.disassemble(PackedByteArray([1, 0x01, 0x02]), 0, false, bad_errors)
	_check(not bad_errors.is_empty(), "truncated 32-bit operand is reported")
	var unknown_errors: Array[String] = []
	var unknown := TinselPCodeDisassembler.disassemble(PackedByteArray([50, 2]), 0, false, unknown_errors)
	_check(not unknown_errors.is_empty() and not unknown[0].known, "unknown opcode is flagged, decoding continues")
	_check(unknown.size() == 2, "decoding continues after an unknown opcode")
	var halted := TinselPCodeDisassembler.disassemble(PackedByteArray([2, 0, 2]), 0, true)
	_check(halted.size() == 2, "stop_at_halt stops after the first HALT")
	_check(TinselPCodeDisassembler.disassemble(PackedByteArray([2, 2, 0]), 1)[0].ip == 0, "ip is relative to start")

	var pair: Array[TinselPCodeDisassembler.Instruction] = [ins[2], ins[3]]
	_check(TinselSceneLoader.find_background_film(pair) == 0x09052AB8, "FILM before BACKGROUND is found")
	var no_film: Array[TinselPCodeDisassembler.Instruction] = [ins[0], ins[3]]
	_check(TinselSceneLoader.find_background_film(no_film) == -1, "BACKGROUND without a preceding FILM is not guessed")

func _test_struct_readers() -> void:
	var scene_payload := PackedByteArray()
	scene_payload.resize(32)
	for i in 8:
		scene_payload.encode_u32(i * 4, i + 1)
	var s := TinselStructs.read_scene_struc(scene_payload)
	_check(s != null and s.num_entrance == 1 and s.num_poly == 2 and s.num_tagged_actor == 3 and s.def_refer == 4, "SCENE struct counts in parseSceneV1 order")
	_check(s.script_handle == 5 and s.entrance_handle == 6 and s.poly_handle == 7 and s.tagged_actor_handle == 8, "SCENE struct handles in parseSceneV1 order")
	_check(TinselStructs.read_scene_struc(PackedByteArray([1, 2, 3])) == null, "short SCENE payload is rejected")

func _test_image_decoder_synthetic() -> void:
	# A tiny fake "file 0" so handles are plain offsets. Layout:
	#   0x10: charBase = 0x40, 0x14: transOffset = 4
	#   0x20: block table for an 8x4 image = 2 blocks (int16 each)
	#   0x40: block 0 (opaque): all pixels = 1
	#   0x80: block 4+? transparent block table at charBase + ((4+1)<<4) = 0x40+0x50 = 0x90
	var file := PackedByteArray()
	file.resize(0x200)
	file.encode_u32(0x10, 0x40)
	file.encode_u32(0x14, 4)
	file.encode_s16(0x20, 0)          # block (0,0): opaque block 0
	file.encode_s16(0x22, -32768 + 1) # block (1,0): transparent block 1 (0x8001)
	for k in 16:
		file[0x40 + k] = 1            # opaque block: pixel value 1
	for k in 16:
		file[0x90 + k] = 2 if k % 4 == 0 else 0 # transparent block: first column = 2, rest 0

	var fake := FakeResources.new(file)
	var header := TinselStructs.ImageHeader.new()
	header.width = 8
	header.height = 4
	header.bits_handle = 0x20
	var palette := TinselStructs.Palette.new()
	palette.num_colors = 2
	palette.colors = PackedColorArray([Color8(10, 20, 30), Color8(200, 100, 50)])
	var result := TinselImageDecoder.decode(fake, header, palette)
	_check(result != null, "synthetic image decodes")
	if result == null:
		return
	var img := result.image
	_check(img.get_width() == 8 and img.get_height() == 4, "decoded size")
	_check(img.get_pixel(0, 0) == Color8(10, 20, 30), "pixel 1 maps to palette entry 0 (DAC index = entry + 1)")
	_check(img.get_pixel(3, 3) == Color8(10, 20, 30), "opaque block covers all 4x4 pixels")
	_check(img.get_pixel(4, 0) == Color8(200, 100, 50), "non-zero pixel in transparent block is drawn")
	_check(img.get_pixel(4, 2) == Color8(200, 100, 50), "non-zero pixels run down the block's first column")
	_check(img.get_pixel(5, 2).a == 0, "zero pixel in transparent block is left transparent")
	_check(result.bad_blocks == 0 and result.pixels_past_palette == 0, "no bad blocks or palette overruns")

	header.width = 0
	_check(TinselImageDecoder.decode(fake, header, palette) == null, "empty image is rejected")
	fake.free()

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

	# RINCEROO specifics, each value checked by hand against the raw bytes.
	var idx := rm.handles.find_by_name("rinceroo.scn")
	var scene := TinselSceneLoader.load_scene_struc(rm, idx)
	_check(scene != null, "rinceroo SCENE struct reads")
	_check(scene.num_entrance == 2 and scene.num_poly == 13 and scene.num_tagged_actor == 10, "rinceroo counts: 2 entrances, 13 polygons, 10 tagged actors")
	_check(scene.script_handle == 0x09052E80, "rinceroo scene script handle")

	var bg := TinselSceneLoader.load_background(rm, idx)
	_check(bg != null, "rinceroo background loads: %s" % str(rm.errors))
	if bg != null:
		_check(bg.film_handle == 0x09052AB8, "background film handle comes from the BACKGROUND call")
		_check(bg.frame_rate == 12 and bg.reel_count == 1 and bg.image_count == 1, "film: 12 fps, 1 reel, 1 image")
		_check(bg.image_header.width == 320 and bg.image_header.height == 200, "image is 320x200")
		_check(bg.palette.num_colors == 255, "palette has 255 colours")
		_check(bg.position == Vector2i.ZERO, "background sits at 0,0")
		_check(bg.decoded.bad_blocks == 0 and bg.decoded.pixels_past_palette == 0, "no bad blocks or palette overruns")
		var md5 := _md5(bg.decoded.image.get_data())
		_check(md5 == RINCEROO_BACKGROUND_MD5, "RINCEROO background pixels match the independent decode (got %s)" % md5)

	# Sweep: every scene file that has a SCENE chunk must yield a clean background.
	var scenes := 0
	var decoded := 0
	var dirty: Array[String] = []
	var missing: Array[String] = []
	for entry in rm.handles.entries:
		var s := TinselSceneLoader.load_scene_struc(rm, entry.index)
		if s == null:
			continue
		scenes += 1
		rm.errors.clear()
		var b := TinselSceneLoader.load_background(rm, entry.index)
		if b == null:
			missing.append(entry.name)
			continue
		decoded += 1
		if b.decoded.bad_blocks > 0 or b.decoded.pixels_past_palette > 0:
			dirty.append("%s (bad blocks %d, past palette %d)" % [entry.name, b.decoded.bad_blocks, b.decoded.pixels_past_palette])
	print("  %d scenes with a SCENE chunk, %d static backgrounds decoded" % [scenes, decoded])
	_check(scenes == 147, "147 scene files have a SCENE chunk")
	_check(missing.is_empty(), "every scene has a statically findable background (missing: %s)" % str(missing))
	_check(dirty.is_empty(), "no scene decodes with bad blocks or palette overruns: %s" % str(dirty))
	rm.free()

func _md5(bytes: PackedByteArray) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_MD5)
	ctx.update(bytes)
	return ctx.finish().hex_encode()

## Minimal stand-in for TinselResourceManager serving one in-memory file as
## file index 0, so the decoder can be tested without game data.
class FakeResources extends TinselResourceManager:
	var _bytes: PackedByteArray
	func _init(bytes: PackedByteArray) -> void:
		_bytes = bytes
	func get_file_bytes(_file_index: int) -> PackedByteArray:
		return _bytes
