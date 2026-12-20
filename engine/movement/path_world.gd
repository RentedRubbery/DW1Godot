class_name TinselPathWorld
extends RefCounted

## The walkable geometry of one scene: PATH / NPATH / BLOCK / REFER polygons
## and everything movers ask of them. A port of the movement-related parts of
## ScummVM polygons.cpp (Tinsel 1 branches): InPolygon, IsInPolygon,
## BlockingCorner, FindBestPoint, adjacency, PathOnTheWay, NearestEndNode,
## NearEndNode, NearestNodeWithin, NearestCorner, IsPolyCorner, GetScale,
## getNpathNode, numNodes, GetPolyZfactor, PseudoCenter, InitExtraBlock.
##
## Polygon handles are indices into the scene's polygon table (as in the
## original, where a polygon's slot equals its table index). NOPOLY is -1.

const NOPOLY := -1
const EXTRA_BLOCK := 100000 ## handle of the dynamic "moving actor" block

## Query groups for in_polygon().
enum Group { PATH, BLOCK, REFER }

## REFER subtypes (polygons.h)
const REF_DEFAULT := 0
const REF_UP := 1
const REF_DOWN := 2
const REF_LEFT := 3
const REF_RIGHT := 4
const REF_POINT := 5

## Path "reel type" (polygons.h REEL): which directions an actor may face.
const REEL_DEFAULT := 0
const REEL_ALL := 1
const REEL_HORIZ := 2
const REEL_VERT := 3

const SCALE_LARGE := 1 ## movers.h SCALE_LARGE
const MAXONROUTE := 40
const MAXADJ := 6

var polygons: Array[TinselSceneTables.Polygon] = []
var disabled: Dictionary = {} ## polygon index -> true (HIDEPATH / HIDEBLOCK / ...)
var default_refer: int = 0
var bg_width: int = 320
var bg_height: int = 200

# Derived per polygon (SetPathAdjacencies / PseudoCenter)
var _adj: Dictionary = {} ## path index -> Array[int]
var _center: Dictionary = {} ## path index -> Vector2i
var _extra: TinselSceneTables.Polygon

# PathOnTheWay's persistent state (the original keeps these in statics)
var route_errors := 0 ## PathOnTheWay failures (for the sweep tool)
var _route: Array[int] = []
var _route_end: int = NOPOLY
var _tried: Dictionary = {}

func setup(p_polygons: Array[TinselSceneTables.Polygon], p_default_refer: int, p_bg_width: int, p_bg_height: int) -> void:
	polygons = p_polygons
	default_refer = p_default_refer
	bg_width = p_bg_width
	bg_height = p_bg_height
	disabled.clear()
	_adj.clear()
	_center.clear()
	_route.clear()
	_route_end = NOPOLY
	for p in polygons:
		if _is_path_type(p.type):
			_center[p.index] = _pseudo_center(p)
	_set_path_adjacencies()

# ---------------------------------------------------------------- queries

static func _is_path_type(t: int) -> bool:
	return t == TinselSceneTables.TYPE_PATH or t == TinselSceneTables.TYPE_NPATH

func _poly(h: int) -> TinselSceneTables.Polygon:
	if h == EXTRA_BLOCK:
		return _extra
	return polygons[h]

func _in_group(p: TinselSceneTables.Polygon, group: int) -> bool:
	match group:
		Group.PATH: return _is_path_type(p.type)
		Group.BLOCK: return p.type == TinselSceneTables.TYPE_BLOCK
		Group.REFER: return p.type == TinselSceneTables.TYPE_REFER
	return false

func path_count() -> int:
	var n := 0
	for p in polygons:
		if _is_path_type(p.type) and not disabled.has(p.index):
			n += 1
	return n

## polygons.cpp IsInPolygon()
func is_in_polygon(x: int, y: int, h: int) -> bool:
	return _poly(h).contains_point(x, y)

## polygons.cpp InPolygon(): first enabled polygon of the group containing the
## point, or NOPOLY.
func in_polygon(x: int, y: int, group: int) -> int:
	for p in polygons:
		if disabled.has(p.index):
			continue
		if _in_group(p, group) and p.contains_point(x, y):
			return p.index
	return NOPOLY

func is_node_path(h: int) -> bool:
	return h != NOPOLY and polygons[h].type == TinselSceneTables.TYPE_NPATH

func poly_center(h: int) -> Vector2i:
	return _center[h]

## A scene with no path polygon at all (ACT3 is one) has nothing to take the z factor from;
## the original would read garbage there, so use 0 (unverified).
func z_factor(h: int) -> int:
	if h < 0 or h >= polygons.size():
		return 0
	return polygons[h].z_factor

func reel_type(h: int) -> int:
	return polygons[h].reel

func num_nodes(h: int) -> int:
	return polygons[h].nodes.size()

## getNpathNode()
func npath_node(h: int, node: int) -> Vector2i:
	var p := polygons[h]
	if node == p.nodes.size():
		node -= 1 # "might have just walked to the node from above"
	return Vector2i(int(p.nodes[node].x), int(p.nodes[node].y))

func first_path_poly() -> int:
	for p in polygons:
		if _is_path_type(p.type):
			return p.index
	return NOPOLY

## GetPolyNode: the node a TAG/EXIT/REFER polygon points at.
func poly_node(h: int) -> Vector2i:
	var p := polygons[h]
	return Vector2i(p.node_x, p.node_y)

## GetScale()
@warning_ignore("integer_division")
func get_scale(h: int, y: int) -> int:
	if h == NOPOLY:
		return SCALE_LARGE
	var p := polygons[h]
	if p.scale2 == 0:
		return p.scale1
	var zones := p.scale1 - p.scale2 + 1
	var zlen := (p._bottom - p._top) / zones
	var scale := p.scale1
	var top := p._top
	while true:
		top += zlen
		if y < top:
			return scale
		scale -= 1
		if scale == 0:
			break
	return p.scale2

# ------------------------------------------------------------ adjacency

@warning_ignore("integer_division")
func _pseudo_center(p: TinselSceneTables.Polygon) -> Vector2i:
	var cxv := (p.cx[0] + p.cx[1] + p.cx[2] + p.cx[3]) / 4
	var cyv := (p.cy[0] + p.cy[1] + p.cy[2] + p.cy[3]) / 4
	if not p.contains_point(cxv, cyv):
		var top := 0
		var bot := 0
		for i in range(p._top, p._bottom + 1):
			if p.contains_point(cxv, i):
				top = i
				break
		for i in range(p._bottom, p._top - 1, -1):
			if p.contains_point(cxv, i):
				bot = i
				break
		# The original assigns this to pcenterx (not pcentery): reproduced.
		cxv = (top + bot) / 2
	return Vector2i(cxv, cyv)

func _distinct_corners(a: TinselSceneTables.Polygon, b: TinselSceneTables.Polygon) -> int:
	var n := 0
	for i in 4:
		if b.contains_point(a.cx[i], a.cy[i]):
			n += 1
		if a.contains_point(b.cx[i], b.cy[i]):
			n += 1
	for i in 4:
		for j in 4:
			if a.cx[i] == b.cx[j] and a.cy[i] == b.cy[j]:
				n -= 1
	return n

func _set_path_adjacencies() -> void:
	for p in polygons:
		if _is_path_type(p.type):
			_adj[p.index] = [] as Array[int]
	for i1 in polygons.size():
		var p1 := polygons[i1]
		if not _is_path_type(p1.type):
			continue
		for i2 in range(i1 + 1, polygons.size()):
			var p2 := polygons[i2]
			if not _is_path_type(p2.type):
				continue
			if _distinct_corners(p1, p2) >= 2:
				_adj[i1].append(i2)
				_adj[i2].append(i1)

func adjacency_overflow() -> int:
	var worst := 0
	for k in _adj:
		worst = maxi(worst, _adj[k].size())
	return worst

## IsAdjacentPath()
func is_adjacent_path(a: int, b: int) -> bool:
	if a == b:
		return true
	return _adj.has(a) and (_adj[a] as Array).has(b)

func _try_path(last: int, whereto: int, current: int) -> int:
	for x in _adj[current]:
		if x == whereto:
			_route.append(x)
			return x
		if _tried.get(x, false):
			continue
		if x == last:
			continue
		_tried[x] = true
		if _try_path(current, whereto, x) != NOPOLY:
			_route.append(x)
			return x
		_tried[x] = false
	return NOPOLY

func _path_on_the_way(from: int, to: int) -> int:
	if is_adjacent_path(from, to):
		return to
	_tried.clear()
	_tried[from] = true
	_route.clear()
	var p := _try_path(from, to, from)
	if p == NOPOLY:
		route_errors += 1
		push_error("PathOnTheWay: no route between unconnected paths %d and %d" % [from, to])
		return NOPOLY
	for r in _route:
		if is_adjacent_path(from, r):
			return r
	return p

## GetPathOnTheWay(): first path to head for on the way from `from` to `to`.
## The route found by the previous call is reused (as the original does).
func get_path_on_the_way(from: int, to: int) -> int:
	# A mover standing off every path (from == NOPOLY) or a target off every path has no route. The original
	# indexes its adjacency table with -1 here (garbage); we report "no route" and let the caller fall back.
	if from == NOPOLY or to == NOPOLY or not _adj.has(from) or not _adj.has(to):
		return NOPOLY
	if _route_end == to:
		for r in _route:
			if is_adjacent_path(from, r):
				return r
	_route_end = to
	return _path_on_the_way(from, to)

# ----------------------------------------------------------- node paths

## NearestEndNode(): which end node (0 or last) is nearest the point.
func nearest_end_node(h: int, x: int, y: int) -> int:
	var p := polygons[h]
	var last := p.nodes.size() - 1
	var d1 := absi(x - int(p.nodes[0].x)) + absi(y - int(p.nodes[0].y))
	var d2 := absi(x - int(p.nodes[last].x)) + absi(y - int(p.nodes[last].y))
	return 0 if d2 > d1 else last

## NearEndNode(): the end node of `s` closest to an end node of `d`.
func near_end_node(s: int, d: int) -> int:
	var ps := polygons[s]
	var pd := polygons[d]
	var ns := ps.nodes.size() - 1
	var nd := pd.nodes.size() - 1
	var s0 := Vector2i(int(ps.nodes[0].x), int(ps.nodes[0].y))
	var st := Vector2i(int(ps.nodes[ns].x), int(ps.nodes[ns].y))
	var d0 := Vector2i(int(pd.nodes[0].x), int(pd.nodes[0].y))
	var dt := Vector2i(int(pd.nodes[nd].x), int(pd.nodes[nd].y))
	var near_dist := _manhattan(s0, d0)
	var near_node := 0
	var dist := _manhattan(s0, dt)
	if dist < near_dist:
		near_dist = dist
	dist = _manhattan(st, d0)
	if dist < near_dist:
		near_dist = dist
		near_node = ns
	dist = _manhattan(st, dt)
	if dist < near_dist:
		near_node = ns
	return near_node

static func _manhattan(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)

## NearestNodeWithin()
func nearest_node_within(h: int, x: int, y: int) -> int:
	var p := polygons[h]
	var smallest := 1000
	var nearest := 0
	for i in p.nodes.size():
		var d := absi(x - int(p.nodes[i].x)) + absi(y - int(p.nodes[i].y))
		if d < smallest:
			nearest = i
			smallest = d
	return nearest

## FindBestPoint(): nearest point of a node path to (x, y). Returns
## {x, y, line}.
@warning_ignore("integer_division")
func find_best_point(h: int, x: int, y: int) -> Dictionary:
	var p := polygons[h]
	var shortest := 10000
	var nearest_l := -1
	for i in p.nodes.size() - 1:
		var a: int = p.lines[i * 3]
		var b: int = p.lines[i * 3 + 1]
		var c: int = p.lines[i * 3 + 2]
		if a == 0 and b == 0:
			continue
		var drop_x := ((b * b * x) - (a * b * y) - a * c) / (a * a + b * b)
		var d1 := drop_x - int(p.nodes[i].x)
		var d2 := drop_x - int(p.nodes[i + 1].x)
		if (d1 < 0 and d2 < 0) or (d1 > 0 and d2 > 0):
			continue
		var drop_y := ((a * a * y) - (a * b * x) - b * c) / (a * a + b * b)
		d1 = drop_y - int(p.nodes[i].y)
		d2 = drop_y - int(p.nodes[i + 1].y)
		if (d1 < 0 and d2 < 0) or (d1 > 0 and d2 > 0):
			continue
		var drop_d := ((a * x) + (b * y) + c) / int(sqrt(float(a * a + b * b)))
		drop_d = absi(drop_d)
		if drop_d < shortest:
			shortest = drop_d
			nearest_l = i
	var nearest_n := nearest_node_within(h, x, y)
	var drop_n := absi(x - int(p.nodes[nearest_n].x)) + absi(y - int(p.nodes[nearest_n].y))
	if drop_n < shortest or nearest_l == -1:
		return {"x": int(p.nodes[nearest_n].x), "y": int(p.nodes[nearest_n].y), "line": nearest_n}
	var a2: int = p.lines[nearest_l * 3]
	var b2: int = p.lines[nearest_l * 3 + 1]
	var c2: int = p.lines[nearest_l * 3 + 2]
	return {
		"x": ((b2 * b2 * x) - (a2 * b2 * y) - a2 * c2) / (a2 * a2 + b2 * b2),
		"y": ((a2 * a2 * y) - (a2 * b2 * x) - b2 * c2) / (a2 * a2 + b2 * b2),
		"line": nearest_l,
	}

# --------------------------------------------------------------- corners

## NearestCorner(): returns the corner to head for, as Vector2i.
func nearest_corner(x: int, y: int, h_start: int, h_dest: int) -> Vector2i:
	var psp := polygons[h_start]
	var pdp := polygons[h_dest]
	var ncorn := 0
	var hn := NOPOLY
	var smallest := 1000
	for j in 4:
		if is_in_polygon(psp.cx[j], psp.cy[j], h_dest):
			var d := absi(x - psp.cx[j]) + absi(y - psp.cy[j])
			if d < smallest:
				hn = h_start
				ncorn = j
				if d > 4:
					smallest = d
	if smallest == 1000:
		for j in 4:
			if is_in_polygon(pdp.cx[j], pdp.cy[j], h_start):
				var d := absi(x - pdp.cx[j]) + absi(y - pdp.cy[j])
				if d < smallest:
					hn = h_dest
					ncorn = j
					if d > 4:
						smallest = d
	if hn == NOPOLY:
		push_error("NearestCorner() failure")
		return Vector2i(x, y)
	return Vector2i(polygons[hn].cx[ncorn], polygons[hn].cy[ncorn])

func is_poly_corner(h: int, x: int, y: int) -> bool:
	var p := polygons[h]
	for i in 4:
		if p.cx[i] == x and p.cy[i] == y:
			return true
	return false

## BlockingCorner(): where to head to get round a blocking polygon.
func blocking_corner(h: int, x: int, y: int, tarx: int, tary: int) -> Vector2i:
	var pp := _poly(h)
	var bcx: Array[int] = [0, 0, 0, 0]
	var bcy: Array[int] = [0, 0, 0, 0]
	for i in 4:
		var nxt := pp.cx[i] - pp.cx[(i + 1) % 4]
		var prv := pp.cx[i] - pp.cx[(i + 3) % 4]
		if nxt <= 0 and prv <= 0:
			bcx[i] = pp.cx[i] - 4
		elif nxt >= 0 and prv >= 0:
			bcx[i] = pp.cx[i] + 4
		else:
			bcx[i] = pp.cx[i]
		nxt = pp.cy[i] - pp.cy[(i + 1) % 4]
		prv = pp.cy[i] - pp.cy[(i + 3) % 4]
		if nxt <= 0 and prv <= 0:
			bcy[i] = pp.cy[i] - 4
		elif nxt >= 0 and prv >= 0:
			bcy[i] = pp.cy[i] + 4
		else:
			bcy[i] = pp.cy[i]

	var smallest := 1000
	var nearest_here := 1000
	var at := 10
	for i in 4:
		var this_d := absi(x - bcx[i]) + absi(y - bcy[i])
		if this_d < smallest:
			if in_polygon(pp.cx[i], pp.cy[i], Group.PATH) == NOPOLY or in_polygon(bcx[i], bcy[i], Group.PATH) == NOPOLY:
				continue
			if this_d > 4:
				nearest_here = i
				smallest = this_d
			else:
				at = i

	if at == 10:
		if nearest_here == 1000:
			return Vector2i(x, y) # give up: stay where we are
		return Vector2i(bcx[nearest_here], bcy[nearest_here])

	var d1 := absi(tarx - pp.cx[(at + 1) % 4]) + absi(tary - pp.cy[(at + 1) % 4])
	var d2 := absi(tarx - pp.cx[(at + 3) % 4]) + absi(tary - pp.cy[(at + 3) % 4])
	var nearest_target := (at + 1) % 4 if d2 > d1 else (at + 3) % 4
	if nearest_here == 1000:
		# Every other corner was unusable (outside the paths); the original indexes with 1000 here (garbage).
		# Use the corner towards the target if it is usable, otherwise stay put. Unverified.
		if in_polygon(pp.cx[nearest_target], pp.cy[nearest_target], Group.PATH) != NOPOLY \
				and in_polygon(bcx[nearest_target], bcy[nearest_target], Group.PATH) != NOPOLY:
			return Vector2i(bcx[nearest_target], bcy[nearest_target])
		return Vector2i(x, y)
	if nearest_target == nearest_here:
		return Vector2i(bcx[nearest_here], bcy[nearest_here])
	# Going via the corner nearest here, or the one nearest the target?
	d1 = absi(pp.cx[at] - pp.cx[nearest_here]) + absi(pp.cx[nearest_here] - tarx)
	d1 += absi(pp.cy[at] - pp.cy[nearest_here]) + absi(pp.cy[nearest_here] - tary)
	d2 = absi(pp.cx[at] - pp.cx[nearest_target]) + absi(pp.cx[nearest_target] - tarx)
	d2 += absi(pp.cy[at] - pp.cy[nearest_target]) + absi(pp.cy[nearest_target] - tary)
	if d2 > d1:
		return Vector2i(bcx[nearest_here], bcy[nearest_here])
	return Vector2i(bcx[nearest_target], bcy[nearest_target])

## InitExtraBlock(): a temporary blocking polygon around another mover.
func init_extra_block(ca_x: int, ca_left: int, ca_right: int, ta_y: int, ta_left: int, ta_right: int) -> int:
	var left := ta_left - (ca_right - ca_x)
	var right := ta_right + (ca_x - ca_left)
	var p := TinselSceneTables.Polygon.new()
	p.type = 99 # TEST: matches no group
	p.cx = PackedInt32Array([left - 2, right + 2, right + 2, left - 2])
	p.cy = PackedInt32Array([ta_y - 3, ta_y - 3, ta_y + 3, ta_y + 3])
	p.compute_derived()
	_extra = p
	return EXTRA_BLOCK

# ---------------------------------------------------- click destinations

## move.cpp ClickedOnPath(): returns Vector2i or null (ALL_SORTED).
func _clicked_on_path(cx: int, cy: int) -> Variant:
	if in_polygon(cx, cy, Group.BLOCK) == NOPOLY:
		return Vector2i(cx, cy)
	var i := cy + 1
	var found := false
	var gave_up := false
	while i < 200: # SCREEN_HEIGHT + Toffset (no scrolling yet)
		if in_polygon(cx, i, Group.PATH) == NOPOLY:
			gave_up = true
			break
		if in_polygon(cx, i, Group.BLOCK) == NOPOLY:
			found = true
			break
		i += 1
	if found:
		return Vector2i(cx, i)
	if i == 200 or gave_up:
		i = cy - 1
		while i >= 0:
			if in_polygon(cx, i, Group.PATH) == NOPOLY:
				return null
			if in_polygon(cx, i, Group.BLOCK) == NOPOLY:
				return Vector2i(cx, i)
			i -= 1
	return null

func _clicked_on_refer(h: int, cx: int, cy: int) -> Variant:
	var p := polygons[h]
	match p.ref_type:
		REF_POINT:
			var n := poly_node(h)
			return n
		REF_DOWN:
			for i in range(cy + 1, bg_height):
				if in_polygon(cx, i, Group.PATH) != NOPOLY and in_polygon(cx, i, Group.BLOCK) == NOPOLY:
					return Vector2i(cx, i)
		REF_UP:
			for i in range(cy - 1, -1, -1):
				if in_polygon(cx, i, Group.PATH) != NOPOLY and in_polygon(cx, i, Group.BLOCK) == NOPOLY:
					return Vector2i(cx, i)
		REF_RIGHT:
			for i in range(cx + 1, bg_width):
				if in_polygon(i, cy, Group.PATH) != NOPOLY and in_polygon(i, cy, Group.BLOCK) == NOPOLY:
					return Vector2i(i, cy)
		REF_LEFT:
			for i in range(cx - 1, -1, -1):
				if in_polygon(i, cy, Group.PATH) != NOPOLY and in_polygon(i, cy, Group.BLOCK) == NOPOLY:
					return Vector2i(i, cy)
	return null

func _clicked_on_nothing(cx: int, cy: int) -> Variant:
	match default_refer:
		REF_DEFAULT:
			for i in range(cy + 1, 200):
				if in_polygon(cx, i, Group.PATH) != NOPOLY:
					return _clicked_on_path(cx, i)
			for i in range(cy - 1, -1, -1):
				if in_polygon(cx, i, Group.PATH) != NOPOLY:
					return _clicked_on_path(cx, i)
			for i in range(cy + 1, bg_height):
				if in_polygon(cx, i, Group.PATH) != NOPOLY:
					return _clicked_on_path(cx, i)
			for i in range(cy - 1, -1, -1):
				if in_polygon(cx, i, Group.PATH) != NOPOLY:
					return _clicked_on_path(cx, i)
		REF_UP:
			for i in range(cy - 1, -1, -1):
				if in_polygon(cx, i, Group.PATH) != NOPOLY:
					return _clicked_on_path(cx, i)
		REF_DOWN:
			for i in range(cy + 1, bg_height):
				if in_polygon(cx, i, Group.PATH) != NOPOLY:
					return _clicked_on_path(cx, i)
		REF_LEFT:
			for i in range(cx - 1, -1, -1):
				if in_polygon(i, cy, Group.PATH) != NOPOLY:
					return _clicked_on_path(i, cy)
		REF_RIGHT:
			for i in range(cx + 1, bg_width):
				if in_polygon(i, cy, Group.PATH) != NOPOLY:
					return _clicked_on_path(i, cy)
	return null

## WorkOutDestination(): where a walk to (cx, cy) really goes, or null when
## nowhere to go (ALL_SORTED).
func work_out_destination(cx: int, cy: int) -> Variant:
	if in_polygon(cx, cy, Group.PATH) != NOPOLY:
		return _clicked_on_path(cx, cy)
	var r := in_polygon(cx, cy, Group.REFER)
	if r != NOPOLY:
		return _clicked_on_refer(r, cx, cy)
	return _clicked_on_nothing(cx, cy)
