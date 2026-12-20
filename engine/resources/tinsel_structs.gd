class_name TinselStructs
extends RefCounted

## Readers for the small fixed-layout structures that scene handles point at.
## Layouts are the Tinsel 1 variants from ScummVM (handle.cpp, film.h,
## multiobj.h, scene.cpp parseSceneV1). Each reader returns null and records
## an error on the resource manager if the data cannot be read.

class Palette extends RefCounted:
	var num_colors: int = 0
	## colors[j] is the j-th stored entry. On screen it sits at DAC index j+1
	## (palette.cpp AllocPalette starts at FGND_DAC_INDEX = 1).
	var colors: PackedColorArray = PackedColorArray()

class ImageHeader extends RefCounted:
	var width: int = 0
	var height: int = 0
	var height_raw: int = 0 ## raw u16; the original masks flag bits off (C16_FLAG_MASK)
	var ani_x: int = 0
	var ani_y: int = 0
	var bits_handle: int = 0
	var palette_handle: int = 0

class Reel extends RefCounted:
	var mobj_handle: int = 0 ## handle of a MULTI_INIT
	var script_handle: int = 0

class Film extends RefCounted:
	var frame_rate: int = 0
	var reels: Array[Reel] = []

class MultiInit extends RefCounted:
	var frame_handle: int = 0 ## handle of a 0-terminated list of image handles
	var flags: int = 0
	var id: int = 0
	var x: int = 0
	var y: int = 0
	var z: int = 0

class SceneStruc extends RefCounted:
	var num_entrance: int = 0
	var num_poly: int = 0
	var num_tagged_actor: int = 0
	var def_refer: int = 0
	var script_handle: int = 0
	var entrance_handle: int = 0
	var poly_handle: int = 0
	var tagged_actor_handle: int = 0

## ASSUMPTION: ScummVM masks flag bits off the image height (C16_FLAG_MASK,
## not looked up yet). 0x3FFF is a guess at that mask; Tinsel 1 heights are
## small, so it only matters if a real height exceeds 16383.
const ASSUMED_HEIGHT_MASK := 0x3FFF
const MAX_FRAME_IMAGES := 4096
const MAX_REELS := 1024

static func read_palette(rm: TinselResourceManager, handle: int) -> Palette:
	var r := rm.reader_at(handle)
	if r == null:
		return null
	var pal := Palette.new()
	pal.num_colors = r.u32()
	if pal.num_colors > 256:
		rm.errors.append("palette at 0x%08X claims %d colors" % [handle, pal.num_colors])
		return null
	for i in pal.num_colors:
		var c := r.u32()
		pal.colors.append(Color8(c & 0xFF, (c >> 8) & 0xFF, (c >> 16) & 0xFF))
	return _finish(rm, r, pal, "palette", handle)

static func read_image(rm: TinselResourceManager, handle: int) -> ImageHeader:
	var r := rm.reader_at(handle)
	if r == null:
		return null
	var img := ImageHeader.new()
	img.width = r.u16()
	img.height_raw = r.u16()
	img.height = img.height_raw & ASSUMED_HEIGHT_MASK
	img.ani_x = _s16(r.u16())
	img.ani_y = _s16(r.u16())
	img.bits_handle = r.u32()
	img.palette_handle = r.u32()
	return _finish(rm, r, img, "image", handle)

static func read_film(rm: TinselResourceManager, handle: int) -> Film:
	var r := rm.reader_at(handle)
	if r == null:
		return null
	var film := Film.new()
	film.frame_rate = r.u32()
	var num_reels := r.u32()
	if num_reels > MAX_REELS:
		rm.errors.append("film at 0x%08X claims %d reels" % [handle, num_reels])
		return null
	for i in num_reels:
		var reel := Reel.new()
		reel.mobj_handle = r.u32()
		reel.script_handle = r.u32()
		film.reels.append(reel)
	return _finish(rm, r, film, "film", handle)

static func read_multi_init(rm: TinselResourceManager, handle: int) -> MultiInit:
	var r := rm.reader_at(handle)
	if r == null:
		return null
	var mi := MultiInit.new()
	mi.frame_handle = r.u32()
	mi.flags = _s32(r.u32())
	mi.id = _s32(r.u32())
	mi.x = _s32(r.u32())
	mi.y = _s32(r.u32())
	mi.z = _s32(r.u32())
	return _finish(rm, r, mi, "multi-object", handle)

## The image handles of a frame, in order. ScummVM walks until a 0 handle.
## Returns an empty array (and records an error) if the list is bad.
static func read_frame(rm: TinselResourceManager, handle: int) -> PackedInt64Array:
	var out := PackedInt64Array()
	var r := rm.reader_at(handle)
	if r == null:
		return out
	while out.size() < MAX_FRAME_IMAGES:
		var h := r.u32()
		if not r.errors.is_empty():
			rm.errors.append("frame list at 0x%08X runs off the end of its file" % handle)
			return PackedInt64Array()
		if h == 0:
			return out
		out.append(h)
	rm.errors.append("frame list at 0x%08X is not 0-terminated" % handle)
	return PackedInt64Array()

## Tinsel 1 SCENE chunk payload, field order from scene.cpp parseSceneV1().
static func read_scene_struc(payload: PackedByteArray) -> SceneStruc:
	if payload.size() < 32:
		return null
	var r := TinselBinaryReader.new(payload)
	var s := SceneStruc.new()
	s.num_entrance = _s32(r.u32())
	s.num_poly = _s32(r.u32())
	s.num_tagged_actor = _s32(r.u32())
	s.def_refer = _s32(r.u32())
	s.script_handle = r.u32()
	s.entrance_handle = r.u32()
	s.poly_handle = r.u32()
	s.tagged_actor_handle = r.u32()
	return s

static func _finish(rm: TinselResourceManager, r: TinselBinaryReader, value: Variant, what: String, handle: int) -> Variant:
	if not r.errors.is_empty():
		rm.errors.append("%s at 0x%08X: %s" % [what, handle, "; ".join(r.errors)])
		return null
	return value

static func _s16(v: int) -> int:
	return v - 0x10000 if v >= 0x8000 else v

static func _s32(v: int) -> int:
	return v - 0x100000000 if v >= 0x80000000 else v
