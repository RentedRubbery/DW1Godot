class_name TinselDosSave
extends RefCounted
## Also reads ScummVM Tinsel saves (gzip, header id 0x44575399): same SAVED_DATA order, but fields are
## serialised (actors 18 B, interpreter contexts 556 B, count from the header, SAVED_DATA at byte 67).
## Reader for the ORIGINAL DOS Discworld 1 save file (SG.<n>), a raw dump of the engine's
## SAVED_DATA struct plus the global tables. Layout recovered from the user's real save and
## cross-checked against ScummVM's field order (savescn.h / saveload.cpp). Everything marked
## "decoded" below was checked against the data; "unknown" sections are skipped, not guessed.
##
##   0      char desc[40]
##   40     SavedSceneHandle, 44 SavedBgroundHandle
##   48     SavedMoverInfo[6]  (500 bytes each; see _mover)
##   3048   SavedActorInfo[32] (20 bytes each) ; 3688 NumSavedActors
##   3692   SavedLoffset, 3696 SavedToffset
##   3700   SavedICInfo[44]    (568 bytes each, raw interpreter contexts: NOT decoded)
##   28692  SavedDeadPolys[256] (u32 each)
##   29716  SavedControl, SavedMidi, SavedLoop, SavedNoBlocking, no-scroll tables (66 words in all)
##   29980  globals (388 x int32)
##   31532  inventory block (structure NOT decoded)
##   end-4  0xFEEDFACE
const DESC_LEN := 40
const MOVER_BASE := 48
const MOVER_SIZE := 500
const MAX_MOVERS := 6
const ACTOR_BASE := 3048
const ACTOR_SIZE := 20
const MAX_SAVED_ACTORS := 32
const NUM_ACTORS_AT := 3688
const IC_BASE := 3700
const IC_SIZE := 568
const NUM_IC := 44
const DEADPOLY_BASE := 28692
const MAX_POLY := 256
const FLAGS_BASE := 29716
const GLOBALS_BASE := 29980
const NUM_GLOBALS := 388
const INVENTORY_BASE := 31532
const END_MARK := 0xFEEDFACE
const TOTAL_SIZE := 65328

var ok := false
var format := ""         # "dos" or "scummvm"
var play_time_ms := 0     # scummvm only
var version := 0
var error := ""
var description := ""
var scene_handle := 0
var background_handle := 0
var movers: Array[Dictionary] = []   # {slot, active, actor, x, y, last_film}
var actors: Array[Dictionary] = []   # {actor, z, alive, hidden, film, reel, x, y}
var scroll_left := 0
var scroll_top := 0
var dead_polys := PackedInt32Array()
var control := true
var midi_handle := 0
var midi_loop := false
var no_blocking := false
var globals := PackedInt32Array()
## Inventory contents by the host's box numbers: 1 = INV_1 (Luggage), 2 = INV_2 (Rincewind's pouch),
## 3 = the "open"/conversation list. Box identities follow where scripts call ADDINV1/ADDINV2/ADDOPENINV for
## known items (Ladder/Sheet -> 1, Pickpocket -> 2). Held item, FirstDisp and the other per-box fields are not decoded.
var inventories := {1: [], 2: [], 3: []}
var inventory_offset := 0  # where the undecoded inventory block starts (file offset in the decompressed data)
var unknown_sections := ["interpreter contexts (SavedICInfo)", "inventory/held item/timers", "hook/delayed scene", "saved-scene stack"]

static func load_file(path: String) -> TinselDosSave:
	var s := TinselDosSave.new()
	var b := FileAccess.get_file_as_bytes(path)
	if b.is_empty():
		s.error = "cannot read %s" % path
		return s
	s.parse(b)
	return s

func parse(b: PackedByteArray) -> bool:
	if b.size() > 2 and b[0] == 0x1f and b[1] == 0x8b:
		var raw := b.decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP)
		if raw.is_empty():
			error = "gzip data could not be decompressed"
			return false
		return _parse_scummvm(raw)
	return _parse_dos(b)

func _parse_dos(b: PackedByteArray) -> bool:
	if b.size() != TOTAL_SIZE:
		error = "unexpected size %d (expected %d for the DOS save layout)" % [b.size(), TOTAL_SIZE]
		return false
	if b.decode_u32(b.size() - 4) != END_MARK:
		error = "missing 0xFEEDFACE end marker"
		return false
	format = "dos"
	description = _cstr(b, 0)
	return _saved_data(b, 40, 20, NUM_IC, IC_SIZE)

func _parse_scummvm(b: PackedByteArray) -> bool:
	if b.size() < 80 or b.decode_u32(0) != 0x44575399:
		error = "not a ScummVM Discworld 1 save (id %08X)" % (b.decode_u32(0) if b.size() >= 4 else 0)
		return false
	if b.decode_u32(b.size() - 4) != END_MARK:
		error = "missing 0xFEEDFACE end marker"
		return false
	format = "scummvm"
	var hdr := b.decode_u32(4)
	version = b.decode_u32(8)
	description = _cstr(b, 12)
	play_time_ms = b.decode_u32(12 + DESC_LEN + 7)
	var nint := b.decode_u16(hdr - 2)
	# IC size is 556 in the files seen so far (version 4); it is derived, not read.
	return _saved_data(b, hdr, 18, nint, 556)

func _cstr(b: PackedByteArray, o: int) -> String:
	var n := 0
	while n < DESC_LEN and b[o + n] != 0:
		n += 1
	return b.slice(o, o + n).get_string_from_ascii()

## Shared SAVED_DATA walk. base = offset of SavedSceneHandle.
func _saved_data(b: PackedByteArray, base: int, actor_size: int, n_ic: int, ic_size: int) -> bool:
	scene_handle = b.decode_u32(base)
	background_handle = b.decode_u32(base + 4)
	var mb := base + 8
	movers.clear()
	for k in MAX_MOVERS:
		var o := mb + MOVER_SIZE * k
		movers.append({"slot": k, "active": b.decode_u32(o) != 0, "actor": b.decode_s32(o + 4),
			"x": b.decode_s32(o + 8), "y": b.decode_s32(o + 12), "last_film": b.decode_u32(o + 16)})
	var ab := mb + MOVER_SIZE * MAX_MOVERS
	var tail := ab + actor_size * MAX_SAVED_ACTORS
	var na := b.decode_s32(tail)
	if na < 0 or na > MAX_SAVED_ACTORS:
		error = "bad NumSavedActors %d" % na
		return false
	actors.clear()
	for i in na:
		var o := ab + actor_size * i
		actors.append({"actor": b.decode_u16(o), "z": b.decode_u16(o + 2), "alive": b.decode_u16(o + 4) != 0,
			"hidden": b.decode_u16(o + 6) != 0, "film": b.decode_u32(o + 8), "reel": b.decode_u16(o + 12),
			"x": b.decode_u16(o + 14), "y": b.decode_u16(o + 16)})
	scroll_left = b.decode_s32(tail + 4)
	scroll_top = b.decode_s32(tail + 8)
	var dp := tail + 12 + n_ic * ic_size
	var fl := dp + 4 * MAX_POLY
	var gl := fl + 264
	if gl + 4 * NUM_GLOBALS > b.size():
		error = "save too short for the globals table"
		return false
	dead_polys.resize(MAX_POLY)
	for i in MAX_POLY:
		dead_polys[i] = b.decode_u32(dp + 4 * i)
	control = b.decode_u32(fl) != 0
	midi_handle = b.decode_u32(fl + 4)
	midi_loop = b.decode_u32(fl + 8) != 0
	no_blocking = b.decode_u32(fl + 12) != 0
	globals.resize(NUM_GLOBALS)
	for i in NUM_GLOBALS:
		globals[i] = b.decode_s32(gl + 4 * i)
	inventory_offset = gl + 4 * NUM_GLOBALS
	# Each box is 169 words: header[6], contents[150], other[13] in the DOS dump; the ScummVM stream is the
	# same words shifted by 13 (other[13] first) and starts with INV_1, INV_2, then the open list.
	var words: Array = [6, 169 + 6, 338 + 6] if format == "dos" else [143 + 19, 143 + 169 + 19, 143 + 338 + 19]
	var boxes: Array = [3, 1, 2] if format == "dos" else [1, 2, 3]
	for k in 3:
		var list: Array = []
		for i in 150:
			var o: int = inventory_offset + 4 * (int(words[k]) + i)
			if o + 4 > b.size():
				break
			var v := b.decode_s32(o)
			if v != 0:
				list.append(v)
		inventories[boxes[k]] = list
	ok = true
	return true
