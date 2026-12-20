class_name TinselSceneLoader
extends RefCounted

## Static (non-executing) scene inspection: finds a scene's background by
## scanning its scene script, then decodes it.
##
## IMPORTANT: this does not run the script. ScummVM learns the background
## when the p-code VM executes the BACKGROUND library call (tinlib.cpp
## startBackground -> bg.cpp StartupBackground). Here we read the script's
## bytes and take the FILM operand pushed immediately before the first
## BACKGROUND call. That matches RINCEROO and is a stand-in until the real
## VM exists (a script that computes the film or branches before choosing it
## would be missed; those cases are reported as "not found", not guessed).

class Background extends RefCounted:
	var scene_name: String = ""
	var film_handle: int = 0
	var frame_rate: int = 0
	var reel_count: int = 0
	var image_count: int = 0 ## images in reel 0's first frame list
	var multi_init: TinselStructs.MultiInit
	var image_header: TinselStructs.ImageHeader
	var palette: TinselStructs.Palette
	var decoded: TinselImageDecoder.Result
	## Top-left of the image in world coordinates: multi-object position minus
	## the image's animation offset (object.cpp InitObject).
	var position: Vector2i = Vector2i.ZERO

static func load_scene_struc(rm: TinselResourceManager, file_index: int) -> TinselStructs.SceneStruc:
	var chunk_file := rm.get_chunk_file(file_index)
	if chunk_file == null:
		return null
	var chunk := chunk_file.find_chunk(0x3334000E) # SCENE (Tinsel 1 numbering)
	if chunk == null:
		return null
	return TinselStructs.read_scene_struc(chunk_file.payload(chunk))

## Code bytes from the scene script's start to the end of the chunk that
## contains it. Empty if the script handle does not point into its own file.
static func scene_script_bytes(rm: TinselResourceManager, file_index: int, scene: TinselStructs.SceneStruc) -> PackedByteArray:
	if scene.script_handle == 0:
		return PackedByteArray()
	if TinselHandleTable.handle_index(scene.script_handle) != file_index:
		rm.errors.append("scene script handle 0x%08X is not in file %d" % [scene.script_handle, file_index])
		return PackedByteArray()
	var chunk_file := rm.get_chunk_file(file_index)
	var offset := TinselHandleTable.handle_offset(scene.script_handle)
	for chunk in chunk_file.chunks:
		var end: int = chunk.payload_offset + (chunk.max_payload_size if chunk.payload_size < 0 else chunk.payload_size)
		if offset >= chunk.payload_offset and offset < end:
			return chunk_file.data.slice(offset, end)
	rm.errors.append("scene script offset %d is not inside any chunk of file %d" % [offset, file_index])
	return PackedByteArray()

## Film handle pushed just before the first BACKGROUND library call, or -1.
static func find_background_film(instructions: Array[TinselPCodeDisassembler.Instruction]) -> int:
	var background := TinselDw1Library.index_of("BACKGROUND")
	for i in range(1, instructions.size()):
		var ins := instructions[i]
		if ins.opcode == TinselPCodeDisassembler.OP_LIBCALL and ins.operand == background:
			var prev := instructions[i - 1]
			if prev.opcode == TinselPCodeDisassembler.OP_FILM or prev.opcode == TinselPCodeDisassembler.OP_CDFILM:
				return prev.operand & 0xFFFFFFFF
			return -1
	return -1

## Loads and decodes the background of a scene file. Returns null if it has no
## statically findable background or anything fails (see rm.errors).
static func load_background(rm: TinselResourceManager, file_index: int) -> Background:
	var entry := rm.handles.get_entry(file_index)
	var scene := load_scene_struc(rm, file_index)
	if scene == null:
		return null
	var code := scene_script_bytes(rm, file_index, scene)
	if code.is_empty():
		return null
	var disasm_errors: Array[String] = []
	var instructions := TinselPCodeDisassembler.disassemble(code, 0, false, disasm_errors)
	var film_handle := find_background_film(instructions)
	if film_handle < 0:
		return null

	var bg := Background.new()
	bg.scene_name = entry.name
	bg.film_handle = film_handle

	var film := TinselStructs.read_film(rm, film_handle)
	if film == null or film.reels.is_empty():
		return null
	bg.frame_rate = film.frame_rate
	bg.reel_count = film.reels.size()

	# Reel 0 only: ScummVM's Tinsel 1 path creates the background from reel 0
	# (bg.cpp BGmainProcess, TinselVersion <= 1).
	bg.multi_init = TinselStructs.read_multi_init(rm, film.reels[0].mobj_handle)
	if bg.multi_init == null:
		return null
	var frame := TinselStructs.read_frame(rm, bg.multi_init.frame_handle)
	if frame.is_empty():
		return null
	bg.image_count = frame.size()

	bg.image_header = TinselStructs.read_image(rm, frame[0])
	if bg.image_header == null:
		return null
	bg.palette = TinselStructs.read_palette(rm, bg.image_header.palette_handle)
	if bg.palette == null:
		return null
	bg.decoded = TinselImageDecoder.decode(rm, bg.image_header, bg.palette)
	if bg.decoded == null:
		return null
	bg.position = Vector2i(bg.multi_init.x - bg.image_header.ani_x, bg.multi_init.y - bg.image_header.ani_y)
	return bg

## Loads the SCENE struct, its tables and the background. Returns null if the
## file has no SCENE chunk or a table is unreadable (see rm.errors). A missing
## background is not a failure: `background` is simply null.
static func load_scene_info(rm: TinselResourceManager, file_index: int) -> TinselSceneInfo:
	var entry := rm.handles.get_entry(file_index)
	var scene := load_scene_struc(rm, file_index)
	if scene == null:
		return null
	var errors_before := rm.errors.size()
	var info := TinselSceneInfo.new()
	info.file_index = file_index
	info.name = entry.name
	info.scene = scene
	info.polygons = TinselSceneTables.read_polygons(rm, scene.poly_handle, scene.num_poly)
	info.entrances = TinselSceneTables.read_entrances(rm, scene.entrance_handle, scene.num_entrance)
	info.tagged_actors = TinselSceneTables.read_tagged_actors(rm, scene.tagged_actor_handle, scene.num_tagged_actor)
	if rm.errors.size() > errors_before:
		return null
	var errors_mid := rm.errors.size()
	info.background = load_background(rm, file_index)
	if info.background == null:
		# A missing background is not a failed scene load, so move the errors
		# it produced (if any) onto the info instead of leaving them in rm.errors.
		while rm.errors.size() > errors_mid:
			info.background_errors.append(rm.errors.pop_at(errors_mid))
	return info
