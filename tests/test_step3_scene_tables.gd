extends SceneTree

## Step 3 tests: polygons, entrances, tagged actors, point-in-polygon.
##
## Run from the project folder:
##   godot --headless --path . --script res://tests/test_step3_scene_tables.gd -- --data=<game folder>
## Exit code is 0 if every check passes, 1 otherwise.

var failures := 0
var checks := 0

func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ", message)

func _init() -> void:
	_test_point_in_polygon()
	_test_synthetic_tables()
	_test_real_data()
	print("%d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)

func _square(type: int, x0: int, y0: int, x1: int, y1: int) -> TinselSceneTables.Polygon:
	var p := TinselSceneTables.Polygon.new()
	p.type = type
	# Clockwise on screen (y down): top-left, top-right, bottom-right, bottom-left.
	p.cx = PackedInt32Array([x0, x1, x1, x0])
	p.cy = PackedInt32Array([y0, y0, y1, y1])
	p.compute_derived()
	return p

func _test_point_in_polygon() -> void:
	var tag := _square(TinselSceneTables.TYPE_TAG, 10, 20, 50, 60)
	_check(tag.contains_point(30, 40), "centre is inside")
	_check(tag.contains_point(11, 21), "near corner is inside")
	_check(not tag.contains_point(9, 40), "left of box is outside")
	_check(not tag.contains_point(30, 61), "below box is outside")
	_check(not tag.contains_point(100, 100), "far away is outside")

	var block := _square(TinselSceneTables.TYPE_BLOCK, 10, 20, 50, 60)
	_check(block.contains_point(30, 40), "block centre is inside")
	_check(not block.contains_point(10, 20), "BLOCK polygons exclude their own corner points (polygons.cpp)")
	_check(tag.contains_point(10, 20), "other polygon types include their corner points")

	# A genuine quadrilateral (RINCEROO polygon 9, the note on the wall).
	var quad := TinselSceneTables.Polygon.new()
	quad.type = TinselSceneTables.TYPE_TAG
	quad.cx = PackedInt32Array([194, 187, 209, 215])
	quad.cy = PackedInt32Array([124, 94, 89, 110])
	quad.compute_derived()
	_check(quad.contains_point(202, 105), "skewed quad: centre inside")
	_check(not quad.contains_point(188, 120), "skewed quad: point left of the slanted edge is outside")
	_check(not quad.contains_point(214, 92), "skewed quad: point right of the slanted edge is outside")

func _record(words: Array) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(words.size() * 4)
	for i in words.size():
		b.encode_s32(i * 4, words[i])
	return b

func _test_synthetic_tables() -> void:
	# File layout: polygon table at 0x20 (two records), node lists after it.
	var file := PackedByteArray()
	file.resize(0x400)
	var table := 0x20
	var node_x := 2 * 104 # offsets are relative to the table start
	var node_y := node_x + 8
	# type TAG(6); corners x(4) y(4); tag x,y,text; node x,y; film; ref; id; scale1,2; reel; z; nodecount; nodex; nodey; lineinfo; script
	var rec0: Array = [6, 1, 9, 9, 1, 2, 2, 8, 8, 5, 6, 77, 7, 8, 3, 0, 33, 1, 1, 0, 0, 0, 0, 0, 0, 0x01234]
	var rec1: Array = [1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 2, node_x, node_y, 0, 0]
	_check(rec0.size() == 26 and rec1.size() == 26, "synthetic records are 26 words")
	file.encode_s32(0, 0) # keep the 0x10/0x14 area irrelevant
	var bytes := _record(rec0) + _record(rec1)
	for i in bytes.size():
		file[table + i] = bytes[i]
	file.encode_s32(table + node_x, 100)
	file.encode_s32(table + node_x + 4, 110)
	file.encode_s32(table + node_y, 200)
	file.encode_s32(table + node_y + 4, 210)

	var rm := FakeResources.new(file)
	var polys := TinselSceneTables.read_polygons(rm, table, 2)
	_check(rm.errors.is_empty(), "synthetic polygons read without errors: %s" % str(rm.errors))
	_check(polys.size() == 2, "two polygons read")
	if polys.size() == 2:
		_check(polys[0].type_name() == "TAG" and polys[0].id == 33 and polys[0].tag_text == 77, "type, id and tag text fields")
		_check(polys[0].cx == PackedInt32Array([1, 9, 9, 1]) and polys[0].cy == PackedInt32Array([2, 2, 8, 8]), "corner order: x[4] then y[4]")
		_check(polys[0].tag_x == 5 and polys[0].tag_y == 6 and polys[0].node_x == 7 and polys[0].node_y == 8, "tag and node points")
		_check(polys[0].script_handle == 0x1234, "script handle is the last word")
		_check(polys[1].type_name() == "NPATH" and polys[1].nodes == PackedVector2Array([Vector2(100, 200), Vector2(110, 210)]), "NPATH node lists are read relative to the table start")

	# Corners are truncated to 16 bits like CommonInits.
	var big: Array = rec0.duplicate()
	big[1] = 0x10005
	var file2 := PackedByteArray()
	file2.resize(0x200)
	var b2 := _record(big)
	for i in b2.size():
		file2[i] = b2[i]
	var rm2 := FakeResources.new(file2)
	var p2 := TinselSceneTables.read_polygons(rm2, 0, 1)
	_check(p2.size() == 1 and p2[0].cx[0] == 5, "corner coordinates are truncated to 16 bits")

	# Failure modes.
	var rm3 := FakeResources.new(PackedByteArray([1, 2, 3, 4]))
	TinselSceneTables.read_polygons(rm3, 0, 1)
	_check(not rm3.errors.is_empty(), "polygon table running off the file is an error")
	var rm4 := FakeResources.new(file)
	var bad_type: Array = rec0.duplicate()
	bad_type[0] = 99
	var file4 := file.duplicate()
	var b4 := _record(bad_type)
	for i in b4.size():
		file4[table + i] = b4[i]
	var rm5 := FakeResources.new(file4)
	TinselSceneTables.read_polygons(rm5, table, 1)
	_check(not rm5.errors.is_empty(), "unknown polygon type is reported, not guessed")

	# Entrances and tagged actors.
	var small := PackedByteArray()
	small.resize(0x100)
	small.encode_s32(0x10, 2)
	small.encode_u32(0x14, 0x0123)
	small.encode_s32(0x40, 3)    # masking
	small.encode_u32(0x44, 347)  # actor id
	small.encode_u32(0x48, 0x77) # code handle
	var rm6 := FakeResources.new(small)
	var ents := TinselSceneTables.read_entrances(rm6, 0x10, 1)
	_check(ents.size() == 1 and ents[0].number == 2 and ents[0].script_handle == 0x123, "entrance record: number then script handle")
	var acts := TinselSceneTables.read_tagged_actors(rm6, 0x40, 1)
	_check(acts.size() == 1 and acts[0].masking == 3 and acts[0].actor_id == 347 and acts[0].code_handle == 0x77, "tagged actor record: masking, id, code handle")
	_check(TinselSceneTables.read_tagged_actors(rm6, 0x40, 0).is_empty() and rm6.errors.is_empty(), "zero entries is not an error")
	for r in [rm, rm2, rm3, rm4, rm5, rm6]:
		r.free()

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

	# RINCEROO, values read by hand from the raw bytes.
	var idx := rm.handles.find_by_name("rinceroo.scn")
	var info := TinselSceneLoader.load_scene_info(rm, idx)
	_check(info != null, "rinceroo scene info loads: %s" % str(rm.errors))
	if info != null:
		_check(info.polygons.size() == 13 and info.entrances.size() == 2 and info.tagged_actors.size() == 10, "13 polygons, 2 entrances, 10 tagged actors")
		var types: Array[String] = []
		for p in info.polygons:
			types.append(p.type_name())
		_check(types == ["PATH", "PATH", "REFER", "REFER", "REFER", "REFER", "EXIT", "TAG", "TAG", "TAG", "TAG", "TAG", "TAG"], "polygon type sequence: %s" % str(types))
		var door := info.polygons[6]
		_check(door.cx == PackedInt32Array([28, 41, 70, 85]) and door.cy == PackedInt32Array([173, 82, 82, 171]), "exit polygon corners")
		_check(door.id == 1 and door.tag_x == 57 and door.tag_y == 115 and door.node_x == 98 and door.node_y == 177, "exit polygon id, tag point, walk-to node")
		_check(door.script_handle == 0x090531D6, "exit polygon script handle")
		_check(info.entrances[0].number == 1 and info.entrances[0].script_handle == 0x09052EF8, "entrance 1")
		_check(info.entrances[1].number == 2 and info.entrances[1].script_handle == 0x09053143, "entrance 2")
		_check(info.tagged_actors[0].actor_id == 9 and info.tagged_actors[0].code_handle == 0x090537A9, "first tagged actor")
		_check(info.tagged_actors[6].actor_id == 263 and info.tagged_actors[6].code_handle == 0 and info.tagged_actors[6].masking == 4, "tagged actor without a script")
		_check(info.background != null, "rinceroo has a background")

		var wardrobe := info.polygons_at(148, 120)
		_check(wardrobe.size() == 1 and wardrobe[0].index == 8, "(148,120) is inside only the wardrobe TAG polygon")
		var door_hits := info.polygons_at(57, 115)
		_check(door_hits.size() == 1 and door_hits[0].type_name() == "EXIT", "(57,115) is inside the exit polygon")
		var edge := info.polygons_at(5, 5)
		_check(edge.size() == 1 and edge[0].index == 2, "(5,5) is inside the left REFER strip")
		var floor_hits := info.polygons_at(150, 185)
		_check(floor_hits.size() == 1 and floor_hits[0].index == 1, "(150,185) is inside the second PATH polygon")
		_check(info.polygons_at(160, 30).is_empty(), "(160,30) is inside no polygon")

	# Sweep: every scene with a SCENE chunk.
	var scenes := 0
	var by_type := {}
	var bad: Array[String] = []
	var with_nodes := 0
	var handle_count := 0
	var handle_bad := 0
	for entry in rm.handles.entries:
		rm.errors.clear()
		var s := TinselSceneLoader.load_scene_info(rm, entry.index)
		if s == null:
			if TinselSceneLoader.load_scene_struc(rm, entry.index) != null:
				bad.append("%s: %s" % [entry.name, "; ".join(rm.errors)])
			continue
		scenes += 1
		var script_handles: Array[int] = []
		for p in s.polygons:
			by_type[p.type_name()] = by_type.get(p.type_name(), 0) + 1
			if p.nodes.size() > 0:
				with_nodes += 1
			if p.script_handle != 0:
				script_handles.append(p.script_handle)
		for e in s.entrances:
			if e.script_handle != 0:
				script_handles.append(e.script_handle)
		for a in s.tagged_actors:
			if a.code_handle != 0:
				script_handles.append(a.code_handle)
		# Plausibility: a real script handle names a file in INDEX and an
		# offset inside that file. A wrong record layout would break this.
		for h in script_handles:
			handle_count += 1
			var fi := TinselHandleTable.handle_index(h)
			var fe := rm.handles.get_entry(fi)
			if fe == null or TinselHandleTable.handle_offset(h) >= fe.size:
				handle_bad += 1
	print("  %d scenes loaded; polygons by type: %s; %d polygons with nodes; %d script handles checked" % [scenes, str(by_type), with_nodes, handle_count])
	_check(with_nodes == by_type.get("NPATH", 0), "path nodes exist for exactly the NPATH polygons (%d nodes lists, %d NPATH)" % [with_nodes, by_type.get("NPATH", 0)])
	_check(scenes == 147, "all 147 scene files load their tables")
	_check(bad.is_empty(), "no scene fails to load its tables: %s" % str(bad))
	_check(handle_count > 500, "many script handles to check (%d)" % handle_count)
	_check(handle_bad == 0, "every polygon, entrance and actor script handle points inside a real file (%d bad)" % handle_bad)
	rm.free()

## In-memory stand-in serving one file as file index 0.
class FakeResources extends TinselResourceManager:
	var _bytes: PackedByteArray
	func _init(bytes: PackedByteArray) -> void:
		_bytes = bytes
	func get_file_bytes(_file_index: int) -> PackedByteArray:
		return _bytes
