class_name TinselSceneTables
extends RefCounted

## Readers for the per-scene tables that the SCENE chunk points at:
## polygons, entrances and tagged actors (Tinsel 1 layouts).
##
## Sources: ScummVM polygons.cpp (class Poly::nextPoly, CommonInits, FiddlyBit,
## POLYGON::containsPoint, InitPolygons), scene.cpp (ENTRANCE_STRUC and the
## entrance walk in LoadScene), handle.cpp GetActorData (Tinsel 1 branch).
##
## Readers record problems in rm.errors and return an empty array; callers
## compare rm.errors.size() before and after to tell failure from "none".

const POLYGON_RECORD_SIZE := 104 ## 26 little-endian 32-bit words
const ENTRANCE_RECORD_SIZE := 8
const TAGGED_ACTOR_RECORD_SIZE := 12
const MAX_POLYGONS := 1024 ## sanity cap, not from the original
const MAX_NODES := 4096 ## sanity cap, not from the original

## polygons.cpp POLY_TYPE order.
const TYPE_PATH := 0
const TYPE_NPATH := 1
const TYPE_BLOCK := 2
const TYPE_REFER := 3
const TYPE_EFFECT := 4
const TYPE_EXIT := 5
const TYPE_TAG := 6
const TYPE_SCALE := 7
const TYPE_NAMES := ["PATH", "NPATH", "BLOCK", "REFER", "EFFECT", "EXIT", "TAG", "SCALE"]

class Polygon extends RefCounted:
	var index: int = 0
	var type: int = 0
	## Corners as stored by the engine: truncated to 16 bits (CommonInits),
	## "clockwise". Index 0..3.
	var cx: PackedInt32Array = PackedInt32Array([0, 0, 0, 0])
	var cy: PackedInt32Array = PackedInt32Array([0, 0, 0, 0])
	var tag_x: int = 0
	var tag_y: int = 0
	## Raw word. Values like 0xFA1 are small numbers, so this looks like a
	## string id rather than a handle. Not decoded yet.
	var tag_text: int = 0
	var node_x: int = 0
	var node_y: int = 0
	## Raw word; ScummVM calls it a film handle but RINCEROO holds 1, 3, 4,
	## so it is not always a handle. Not decoded yet.
	var film: int = 0
	var ref_type: int = 0
	var id: int = 0
	var scale1: int = 0
	var scale2: int = 0
	var reel: int = 0
	var z_factor: int = 0
	var script_handle: int = 0
	## Path nodes (PATH/NPATH), read from the node lists after the records.
	var nodes: PackedVector2Array = PackedVector2Array()
	## Inter-node line data (LINEINFO a, b, c per line; nodes - 1 lines), used
	## by FindBestPoint. Empty when the polygon has no lines.
	var lines: PackedInt32Array = PackedInt32Array()

	# Derived by FiddlyBit()
	var _left: int = 0
	var _right: int = 0
	var _top: int = 0
	var _bottom: int = 0
	var _lleft := PackedInt32Array([0, 0, 0, 0])
	var _lright := PackedInt32Array([0, 0, 0, 0])
	var _ltop := PackedInt32Array([0, 0, 0, 0])
	var _lbottom := PackedInt32Array([0, 0, 0, 0])
	var _a := PackedInt32Array([0, 0, 0, 0])
	var _b := PackedInt32Array([0, 0, 0, 0])
	var _c := PackedInt64Array([0, 0, 0, 0])

	func type_name() -> String:
		if type >= 0 and type < TinselSceneTables.TYPE_NAMES.size():
			return TinselSceneTables.TYPE_NAMES[type]
		return "UNKNOWN_%d" % type

	func corners() -> PackedVector2Array:
		var out := PackedVector2Array()
		for i in 4:
			out.append(Vector2(cx[i], cy[i]))
		return out

	## polygons.cpp FiddlyBit()
	func compute_derived() -> void:
		_right = maxi(maxi(cx[0], cx[1]), maxi(cx[2], cx[3]))
		_left = mini(mini(cx[0], cx[1]), mini(cx[2], cx[3]))
		_bottom = maxi(maxi(cy[0], cy[1]), maxi(cy[2], cy[3]))
		_top = mini(mini(cy[0], cy[1]), mini(cy[2], cy[3]))
		for i in 4:
			var n := (i + 1) % 4
			_lright[i] = maxi(cx[i], cx[n])
			_lleft[i] = mini(cx[i], cx[n])
			_ltop[i] = mini(cy[i], cy[n])
			_lbottom[i] = maxi(cy[i], cy[n])
			_a[i] = cy[i] - cy[n]
			_b[i] = cx[n] - cx[i]
			_c[i] = cy[i] * cx[n] - cx[i] * cy[n]

	## polygons.cpp POLYGON::containsPoint(), including the original's
	## quirks (e.g. BLOCK polygons exclude their own corner points).
	func contains_point(xt: int, yt: int) -> bool:
		if xt < _left or xt > _right or yt < _top or yt > _bottom:
			return false
		var been_tested := false
		for i in 4:
			var n := (i + 1) % 4
			if (xt >= _lleft[i] and xt <= _lright[i] and ((yt > cy[i]) == (cy[n] > cy[i]))) \
					or (yt >= _ltop[i] and yt <= _lbottom[i] and ((xt > cx[i]) == (cx[n] > cx[i]))):
				if xt * _a[i] + yt * _b[i] < _c[i]:
					return false
				else:
					been_tested = true
		if been_tested:
			if type == TinselSceneTables.TYPE_BLOCK:
				for i in 4:
					if xt == cx[i] and yt == cy[i]:
						return false
			return true
		var pl := 0
		var pa := 0
		for i in 4:
			if cx[i] < xt:
				pl += 1
			if cy[i] < yt:
				pa += 1
		return pa == 2 and pl == 2

class Entrance extends RefCounted:
	var number: int = 0
	var script_handle: int = 0

class TaggedActor extends RefCounted:
	var masking: int = 0
	## ScummVM names this hActorId, but the values here (9, 7, 347...) are
	## small numbers, so it is an actor id, not a handle.
	var actor_id: int = 0
	var code_handle: int = 0 ## 0 = no script for this actor in this scene

static func read_polygons(rm: TinselResourceManager, handle: int, count: int) -> Array[Polygon]:
	var out: Array[Polygon] = []
	if count == 0:
		return out
	if count < 0 or count > MAX_POLYGONS:
		rm.errors.append("polygon table at 0x%08X claims %d polygons" % [handle, count])
		return out
	var r := rm.reader_at(handle)
	if r == null:
		return out
	var table_offset := TinselHandleTable.handle_offset(handle)
	for i in count:
		var p := Polygon.new()
		p.index = i
		p.type = r.s32()
		var xs := PackedInt32Array()
		var ys := PackedInt32Array()
		for k in 4:
			xs.append(_short(r.s32()))
		for k in 4:
			ys.append(_short(r.s32()))
		p.cx = xs
		p.cy = ys
		p.tag_x = r.s32()
		p.tag_y = r.s32()
		p.tag_text = r.u32()
		p.node_x = r.s32()
		p.node_y = r.s32()
		p.film = r.u32()
		p.ref_type = r.s32()
		p.id = r.s32()
		p.scale1 = r.s32()
		p.scale2 = r.s32()
		p.reel = r.s32()
		p.z_factor = r.s32()
		var node_count := r.s32()
		var node_list_x := r.s32()
		var node_list_y := r.s32()
		var line_list := r.s32() # plinelist: LINEINFO array (10 int32 each)
		p.script_handle = r.u32()
		if not r.errors.is_empty():
			rm.errors.append("polygon %d at 0x%08X: %s" % [i, handle, "; ".join(r.errors)])
			out.clear()
			return out
		if p.type < 0 or p.type >= TYPE_NAMES.size():
			rm.errors.append("polygon %d at 0x%08X has unknown type %d" % [i, handle, p.type])
		if node_count != 0:
			p.nodes = _read_nodes(rm, handle, table_offset, node_count, node_list_x, node_list_y, i)
			if node_count > 1 and line_list > 0 and not p.nodes.is_empty():
				p.lines = _read_lines(rm, handle, node_count - 1, line_list)
		p.compute_derived()
		out.append(p)
	return out

## Node lists are int32 arrays at offsets measured from the start of the
## polygon table (polygons.cpp: _pStart + pnodelistx / pnodelisty).
static func _read_nodes(rm: TinselResourceManager, table_handle: int, table_offset: int, count: int, list_x: int, list_y: int, poly_index: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	if count < 0 or count > MAX_NODES or list_x < 0 or list_y < 0:
		rm.errors.append("polygon %d: bad node list (count %d, offsets %d/%d)" % [poly_index, count, list_x, list_y])
		return out
	if table_offset + list_x + count * 4 > TinselHandleTable.OFFSET_MASK or table_offset + list_y + count * 4 > TinselHandleTable.OFFSET_MASK:
		rm.errors.append("polygon %d: node list offset leaves the 23-bit handle range" % poly_index)
		return out
	var rx := rm.reader_at(table_handle + list_x)
	var ry := rm.reader_at(table_handle + list_y)
	if rx == null or ry == null:
		return out
	for i in count:
		out.append(Vector2(rx.s32(), ry.s32()))
	if not rx.errors.is_empty() or not ry.errors.is_empty():
		rm.errors.append("polygon %d: node list runs off the end of the file" % poly_index)
		return PackedVector2Array()
	return out

## LINEINFO (polygons.h): a, b, c, a2, b2, a2pb2, ra2pb2, ab, ac, bc as int32.
## Only a, b and c are kept; the rest are derived from them.
static func _read_lines(rm: TinselResourceManager, table_handle: int, count: int, offset: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	var r := rm.reader_at(table_handle + offset)
	if r == null:
		return out
	for i in count:
		out.append(r.s32())
		out.append(r.s32())
		out.append(r.s32())
		for k in 7:
			r.s32()
	if not r.errors.is_empty():
		rm.errors.append("polygon line list at +%d runs off the end of the file" % offset)
		return PackedInt32Array()
	return out

static func read_entrances(rm: TinselResourceManager, handle: int, count: int) -> Array[Entrance]:
	var out: Array[Entrance] = []
	if count == 0:
		return out
	if count < 0 or count > 256:
		rm.errors.append("entrance table at 0x%08X claims %d entrances" % [handle, count])
		return out
	var r := rm.reader_at(handle)
	if r == null:
		return out
	for i in count:
		var e := Entrance.new()
		e.number = r.s32()
		e.script_handle = r.u32()
		out.append(e)
	if not r.errors.is_empty():
		rm.errors.append("entrance table at 0x%08X: %s" % [handle, "; ".join(r.errors)])
		out.clear()
		return out
	return out

static func read_tagged_actors(rm: TinselResourceManager, handle: int, count: int) -> Array[TaggedActor]:
	var out: Array[TaggedActor] = []
	if count == 0:
		return out
	if count < 0 or count > 256:
		rm.errors.append("actor table at 0x%08X claims %d actors" % [handle, count])
		return out
	var r := rm.reader_at(handle)
	if r == null:
		return out
	for i in count:
		var a := TaggedActor.new()
		a.masking = r.s32()
		a.actor_id = r.u32()
		a.code_handle = r.u32()
		out.append(a)
	if not r.errors.is_empty():
		rm.errors.append("actor table at 0x%08X: %s" % [handle, "; ".join(r.errors)])
		out.clear()
		return out
	return out

static func _short(v: int) -> int:
	var s := v & 0xFFFF
	return s - 0x10000 if s >= 0x8000 else s
