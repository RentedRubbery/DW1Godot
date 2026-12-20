class_name TinselSceneHopper
extends RefCounted

## The "scene hopper": a scene manager an earlier retail build of Discworld left behind (SCENEMEN.GRA). It is an
## ordinary scene file (a map of the game with a clickable box per scene, each running NEWSCENE / SAVESCENE /
## HOOKSCENE), so it runs on the normal scene machinery. The only job here is to make its handles fit THIS
## INDEX: that build's INDEX (INDEX_GRA) numbers the files differently (retail added CUSTARD, DEATHTHI ... and
## the scene manager itself is not in the retail INDEX).
##
## Relocation (all verified against the real bytes):
##   * the file's own handles (index of scenemen.gra in INDEX_GRA, 147) -> the index it gets here;
##   * (XSPOT.GRA and TRAILERS.GRA, if present, are cut scenes of that build; installed the same way as XSPOT.SCN / TRAILERS.SCN)
##   * scene handles in the scripts (IMM operands that are `index << 23` with offset 0) -> the retail index of the
##     file with the same NAME (xxx.gra -> XXX.SCN); a target retail does not have (TRAILERS, XSPOT) is left
##     pointing at nothing and is reported in `missing` (NEWSCENE then fails harmlessly: "script carries on").
## Needs SCENEMEN.GRA and INDEX_GRA next to the game data; neither is shipped with the project.

const FILE_NAME := "SCENEMEN.SCN"
const CHUNK_PCODE := 0x3334000A
## chunks that hold raw pixels / palette / font data: never scanned for handles
const RAW_CHUNKS := [0x33340002, 0x33340003, 0x33340004, 0x33340005, 0x33340009]

## Index written for a target that retail does not have: beyond the table, so NEWSCENE fails and the script carries on.
const NO_SCENE := 511

## Corrected targets, polygon index -> [scene name, entrance]. The map's painted names are right but many of the
## scripts' NEWSCENE/HOOKSCENE targets are stale (checked against 38 answers by hand: 37 agree with the art; see
## docs/SCENE_HOPPER.md). Read from the painted rows + icon colours (yellow = the scene, blue = cut..., green = past...,
## grey = death..., red = hol...; numbered blue = cut scene entrance n). Applied when the hopper's script asks for a
## scene; polygons not listed keep the script's own target.
const FIXES := {
	6: ["street", 1],
	7: ["paststre", 1],
	8: ["toyshop", 1],
	9: ["monkcorn", 1],
	10: ["pastmonk", 1],
	11: ["cutmonkc", 1],
	12: ["fishmong", 1],
	13: ["pastfish", 1],
	14: ["deathfis", 1],
	15: ["toilet", 1],
	16: ["pasttoil", 1],
	17: ["barber", 1],
	19: ["cleavage", 1],
	20: ["overedge", 1],
	21: ["ankhmap", 1],
	22: ["pastankh", 1],
	23: ["cutankhm", 1],
	24: ["livery", 1],
	25: ["spire", 1],
	26: ["throne", 1],
	27: ["cutthron", 1],
	28: ["fool", 1],
	29: ["deathfoo", 1],
	30: ["unseen", 1],
	31: ["rinceroo", 1],
	32: ["arch", 1],
	33: ["dining", 1],
	34: ["closet", 1],
	35: ["library", 1],
	36: ["lspace", 1],
	38: ["rear", 1],
	39: ["square", 1],
	40: ["receptio", 1],
	41: ["retro", 1],
	42: ["dunnyman", 1],
	43: ["deathdun", 1],
	44: ["alley", 1],
	45: ["cutalley", 1],
	46: ["alshop", 1],
	47: ["cutalsho", 1],
	48: ["cutalsho", 2],
	49: ["cutrooft", 1],
	50: ["cutrooft", 2],
	51: ["cutrooft", 3],
	52: ["cutrooft", 4],
	53: ["rooftops", 1],
	54: ["deathroo", 1],
	55: ["discmap", 1],
	56: ["citygate", 1],
	57: ["park", 1],
	58: ["barn", 1],
	59: ["cutbarn", 1],
	60: ["pub", 1],
	61: ["bar", 1],
	62: ["cellar", 1],
	63: ["shades", 1],
	64: ["deathsha", 1],
	65: ["thief", 1],
	66: ["deaththi", 1],
	67: ["cathouse", 1],
	68: ["hideout", 1],
	69: ["hideout", 1],
	70: ["cuthideo", 1],
	71: ["brethren", 1],
	72: ["palent", 1],
	73: ["cutpalen", 1],
	74: ["dungeon", 1],
	75: ["inn", 1],
	76: ["innroom", 1],
	77: ["ensuite", 1],
	78: ["ramkin", 1],
	79: ["dragcage", 1],
	80: ["lwood", 1],
	81: ["mystwood", 1],
	82: ["witch", 1],
	83: ["sheep", 1],
	84: ["atuin", 1],
	85: ["worldedg", 1],
	86: ["gorge", 1],
	87: ["temple", 1],
	88: ["altar", 1],
	90: ["donkcart", 1],
	91: ["mountpas", 1],
	92: ["cuttoile", 1],
	93: ["camera", 1],
	94: ["space", 1],
	95: ["mirror", 1],
	96: ["island", 1],
	97: ["pavement", 1],
	98: ["gods", 1],
	99: ["pastlibr", 1],
	100: ["pastcity", 1],
	101: ["pastpark", 1],
	102: ["pastpub", 1],
	103: ["pastbar", 1],
	104: ["pastshad", 1],
	105: ["pastcath", 1],
	106: ["pasthide", 1],
	107: ["pastinn", 1],
	108: ["pastinnr", 1],
	109: ["title", 1],
	110: ["trailers", 1],
	112: ["xspot", 1],
	113: ["hat", 1],
	114: ["holretro", 1],
	115: ["holrecep", 1],
	116: ["mine", 1],
	117: ["mineent", 1],
	118: ["kitchen", 1],
	119: ["climax", 1],
	120: ["magbook", 1],
	121: ["rockroll", 1],
	122: ["cuttempl", 1],
	124: ["cutpub", 1],
	125: ["closeup", 1],
	130: ["ankhmap", 1],
	131: ["cutpub", 1],
}

static var apply_fixes := true ## F11 in the play scene toggles it

## [scene name, entrance] for a hopper polygon, or [] to keep the script's target.
static func fix_for(poly: int) -> Array:
	return FIXES.get(poly, []) if apply_fixes else []

var ok := false
var file_index := -1
var old_self := -1
var relocated_words := 0
var relocated_scene_args := 0
var missing: PackedStringArray = PackedStringArray() ## old-index names with no retail file
var errors: PackedStringArray = PackedStringArray()

static func parse_index_names(index_bytes: PackedByteArray) -> PackedStringArray:
	var out := PackedStringArray()
	var n := index_bytes.size() / 20
	for i in n:
		var s := ""
		for j in 12:
			var c := index_bytes[i * 20 + j]
			if c == 0:
				break
			s += char(c)
		out.append(s)
	return out

static func _base(file_name: String) -> String:
	return file_name.get_basename().to_upper()

## Looks for SCENEMEN.GRA / INDEX_GRA (and optionally XSPOT.GRA / TRAILERS.GRA) in the data folder.
## Returns {"gra", "index", "extras": {name: path}} or {}.
static func find_files(data_dir: TinselDataDirectory) -> Dictionary:
	var gra := ""
	var idx := ""
	for cand in ["SCENEMEN.GRA", "scenemen.gra"]:
		if gra == "" and FileAccess.file_exists(data_dir.resolve(cand)):
			gra = data_dir.resolve(cand)
	for cand in ["INDEX_GRA", "index_gra", "INDEX.GRA"]:
		if idx == "" and FileAccess.file_exists(data_dir.resolve(cand)):
			idx = data_dir.resolve(cand)
	if gra == "" or idx == "":
		return {}
	var extras := {} # cut scenes of the older build, if present: XSPOT.GRA, TRAILERS.GRA
	for nm in ["XSPOT", "TRAILERS"]:
		for cand in [nm + ".GRA", nm.to_lower() + ".gra"]:
			if not extras.has(nm) and FileAccess.file_exists(data_dir.resolve(cand)):
				extras[nm] = data_dir.resolve(cand)
	return {"gra": gra, "index": idx, "extras": extras}

## Finds the files beside the data and installs everything that is there. Returns null when the scene manager files are
## absent, otherwise the hopper (check `ok` / `errors`).
static func install_from_folder(rm: TinselResourceManager) -> TinselSceneHopper:
	var files := find_files(rm.data_dir)
	if files.is_empty():
		return null
	var extras := {}
	for nm in files["extras"]:
		extras[nm] = FileAccess.get_file_as_bytes(files["extras"][nm])
	return TinselSceneHopper.new().install(rm, FileAccess.get_file_as_bytes(files["gra"]), FileAccess.get_file_as_bytes(files["index"]), extras)

## Relocates `gra` (the scene manager) and registers it with `rm` as SCENEMEN.SCN. Returns self (check `ok`).
## `extras` = more old-build scene files, name (no extension, e.g. "XSPOT") -> bytes: installed too, so the
## hopper's boxes for them work (cut scenes retail does not have).
func install(rm: TinselResourceManager, gra: PackedByteArray, old_index: PackedByteArray, extras: Dictionary = {}) -> TinselSceneHopper:
	var names := parse_index_names(old_index)
	var files := {"SCENEMEN": gra}
	for k in extras:
		files[str(k).to_upper()] = extras[k]
	var base_idx := rm.handles.entries.size()
	var new_of := {} # old file base name -> new index
	var order: Array = files.keys()
	for k in order.size():
		new_of[order[k]] = base_idx + k
	var map := {} # old index -> new index (-1 = none)
	var old_of := {} # base name -> old index
	for i in names.size():
		var nm := _base(names[i])
		old_of[nm] = i
		if new_of.has(nm):
			map[i] = new_of[nm]
			continue
		var j := rm.handles.find_by_name(nm + ".SCN")
		map[i] = j
		if j < 0 and names[i] != "":
			missing.append(names[i])
	if not old_of.has("SCENEMEN"):
		errors.append("INDEX_GRA does not list scenemen.gra")
		return self
	old_self = old_of["SCENEMEN"]
	for nm in order:
		if not old_of.has(nm):
			errors.append("INDEX_GRA does not list %s" % nm)
			return self
		var fixed := _relocate(files[nm], int(old_of[nm]), int(new_of[nm]), map, nm)
		if fixed.is_empty():
			return self
		var got := rm.add_virtual_file(nm + ".SCN", fixed)
		if got != new_of[nm]:
			errors.append("virtual file %s got index %d, expected %d" % [nm, got, new_of[nm]])
			return self
		if nm == "SCENEMEN":
			file_index = got
	ok = true
	return self

func _relocate(gra: PackedByteArray, self_old: int, self_new: int, map: Dictionary, label: String) -> PackedByteArray:
	var chunks := TinselChunkFile.new()
	if not chunks.parse(gra, label + ".GRA"):
		errors.append_array(chunks.errors)
		return PackedByteArray()
	var b := gra.duplicate()
	for c in chunks.chunks:
		if c.payload_size <= 0:
			continue
		var end: int = c.payload_offset + c.payload_size
		if c.id == CHUNK_PCODE:
			var errs: Array[String] = []
			var code := b.slice(c.payload_offset, end)
			for ins in TinselPCodeDisassembler.disassemble(code, 0, false, errs):
				if not ins.has_operand:
					continue
				var byte := code[ins.ip]
				if byte & TinselPCodeDisassembler.OPSIZE8 or byte & TinselPCodeDisassembler.OPSIZE16:
					continue # a handle always has a 32-bit operand
				var v: int = ins.operand & 0xFFFFFFFF
				var idx := v >> 23
				var off := v & 0x7FFFFF
				var is_handle_op: bool = TinselPCodeDisassembler.HANDLE_OPS.has(ins.opcode)
				var is_imm_scene: bool = ins.opcode == 1 and idx >= 1 and off == 0
				if not (is_handle_op or is_imm_scene) or idx < 1 or not map.has(idx):
					continue
				if idx != self_old and is_handle_op:
					continue # film/string handles are always the file's own
				var ni: int = map[idx]
				if ni < 0:
					ni = NO_SCENE
				b.encode_u32(c.payload_offset + ins.ip + 1, (ni << 23) | off)
				if idx == self_old:
					relocated_words += 1
				else:
					relocated_scene_args += 1
		elif not RAW_CHUNKS.has(c.id):
			var o: int = c.payload_offset
			while o + 4 <= end:
				var w := b.decode_u32(o)
				if (w >> 23) == self_old and (w & 0x7FFFFF) < gra.size():
					b.encode_u32(o, (self_new << 23) | (w & 0x7FFFFF))
					relocated_words += 1
				o += 4
	return b
