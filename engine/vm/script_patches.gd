class_name TinselScriptPatches
extends RefCounted

## Edits to the p-code of single scripts, applied when the script is loaded (TinselVmCode.at_handle). Each one belongs to
## a named fix in TinselFixes, so it can be switched off to get the data's own behaviour. The game data is never changed
## on disk; the edited copy lives in memory only.
##
## A script is addressed by its handle (the "@0x..." in a disassembly header) and an instruction by its ip (the offset
## printed in the disassembly). Every edit names what it expects to find ("old"); if the data does not match (another
## version of the game) the whole patch is skipped and a note is kept in `skipped`.
##
## Edit kinds:
##   {"k": "operand", "ip": N, "old": V, "new": W}   change the operand of the instruction at N (IMM, FILM, ...)
##   {"k": "opcode",  "ip": N, "old": "ZERO", "new": "MINUSONE"}   swap one operand-less instruction for another
##   {"k": "insert",  "ip": N, "asm": [...]}          code run just before the instruction at N (jumps to N run it too)
##   {"k": "delete",  "ip": N, "count": K}            remove K instructions starting at N
## Inserted code is a list of "IMM", v | "FILM", h | "LIBCALL", n | "ZERO" | "ONE" | "MINUSONE" | "JMPFALSE", "label" |
## "JUMP", "label" | "label:name" (a jump target inside the inserted block).
##
## Jump and call targets are rewritten to follow the edit; jumps and calls in an edited script are all stored with
## 32-bit operands so that a longer script never overflows an 8-bit or 16-bit target.

const OP_IMM := 1
const OP_FILM := 6
const OP_LIBCALL := 14
const OP_CALL := 13
const OP_JUMP := 17
const OP_JMPFALSE := 18
const OP_JMPTRUE := 19
const OP_HALT := 0
const OP_BY_NAME := {"ZERO": 2, "ONE": 3, "MINUSONE": 4, "IMM": 1, "FILM": 6, "LIBCALL": 14, "JUMP": 17, "JMPFALSE": 18, "JMPTRUE": 19, "HALT": 0}

static var skipped: Array[String] = []
static var _cache: Dictionary = {} ## "handle|fixes" -> PackedByteArray

const LIB_KILLACTOR := 38
const LIB_SETACTOR := 62
const LIB_PLAY := 49
const LIB_CONTROL := 14
const LIB_SAMPLEPLAYING := 111
const LIB_WAITTIME := 86

## The patch table. `fix` is the TinselFixes name that switches the patch on.
static func table() -> Array:
	return [
		# S47 (bug 14): RINCEROO's door. 6007 is the long creak (0.75 s) and 6514 the short thud (0.29 s); every other door in the
		# game (ALSHOP, ...) plays 6007 as the door opens and 6514 as it shuts. The exit script has them the other way round
		# (and the entrance script, which opens it, already uses 6007).
		{"handle": 0x90531D6, "fix": TinselFixes.DOOR_SOUNDS, "edits": [
			{"k": "operand", "ip": 105, "old": 6514, "new": 6007},
			{"k": "operand", "ip": 150, "old": 6007, "new": 6514},
		]},
		# S48 (bug 10): HOLRECEP's receptionist, "next": the two films are the wrong ones for this scene.
		{"handle": 0x45816205, "fix": TinselFixes.RECEPTIONIST_FILMS, "edits": [
			{"k": "operand", "ip": 90, "old": 0x45814C38, "new": 0x45814AD8},
			{"k": "operand", "ip": 100, "old": 0x45814CA8, "new": 0x45814A5C},
			# bug 19: the receptionist says "Next" (5881) a second time, with the film after the walk; only the first is kept
			{"k": "delete", "ip": 141, "count": 3},
		]},
		# S49 (bug 11): BAR. While the barkeep's own film shows him taking a bottle down, the bottle on the shelf (actor 102,
		# film 208353D8; the hay, actor 103, film 208353A4) is taken away and it is put back afterwards.
		{"handle": 0x2083C8CD, "fix": TinselFixes.BARKEEP_BOTTLES, "edits": [
			{"k": "insert", "ip": 252, "asm": ["IMM", 102, "LIBCALL", LIB_KILLACTOR]},
			{"k": "insert", "ip": 264, "asm": _put_back(102, 0x208353D8)},
			{"k": "insert", "ip": 1286, "asm": ["IMM", 103, "LIBCALL", LIB_KILLACTOR]},
			{"k": "insert", "ip": 1298, "asm": _put_back(103, 0xA08353A4 if TinselFixes.on(TinselFixes.CACTUS_NO_WORM) else 0x208353A4)},
		]},
		# S50 (bug 3): DRAGCAGE, taking the nail: control is off for the whole of Rincewind's film.
		{"handle": 0x3101B6E0, "fix": TinselFixes.NAIL_CONTROL, "edits": [
			{"k": "insert", "ip": 69, "asm": ["ZERO", "LIBCALL", LIB_CONTROL]},
			{"k": "insert", "ip": 132, "asm": ["ONE", "LIBCALL", LIB_CONTROL]},
		]},
		# S51 (bug 4): MYSTWOOD, entrance 1 puts global 104 (the cobweb has been walked through) back to 0 on every visit, so the
		# trigger comes back while the web (decided before that) stays torn. The reset is dropped.
		{"handle": 0x2D81AA2B, "fix": TinselFixes.COBWEB_ONCE, "edits": [
			{"k": "delete", "ip": 62, "count": 2},
		]},
		# S52 (bug 2, X2, X2A): LIVERY, cleaning the bumper with film 1400C450 / 1400C300: the bubble reel (actor 291) carries its
		# own position (64,124 / 50,133) but is played at x,y = 0,0, which puts it in the top left corner. (Playing the film at
		# -1,-1 moves Rincewind's own reel too, off the bottom of the screen, so the position is fixed per reel in
		# TinselSceneHost.play_film instead.) The bubbles are taken away again when his next film (1400C6A4) is about to start.
		{"handle": 0x1400CA50, "fix": TinselFixes.BUMPER_BUBBLES, "edits": [
			{"k": "insert", "ip": 184, "asm": ["IMM", 291, "LIBCALL", LIB_KILLACTOR]},
		]},
		# S57 (bug 8, X8): SHADES, actor 115 (the wall) shows film 16838924 (the dark silhouette) while the mural can still be peeled.
		# It plays 16836F40 (what the wall looks like before the peel) instead; the peel (poly 40, film 168381DC) replaces it for the actor.
		{"handle": 0x16839DDB, "fix": TinselFixes.SHADES_NO_SILHOUETTE, "edits": [
			{"k": "operand", "ip": 145, "old": 0x16838924, "new": 0x16836F40},
		]},
		# S58 (bug 12): CUTALLEY entrance 2 (Luggage catches the ladder): sample 6445, the "found it" fanfare, is 2.29 s long but the
		# scene is restored 6 ticks (0.25 s) after it starts, and restoring a scene stops every sample. The wait is 58 ticks (2.4 s).
		{"handle": 0xE8068DE, "fix": TinselFixes.LADDER_JINGLE, "edits": [
			{"k": "operand", "ip": 82, "old": 6, "new": 58},
		]},
		# DUNGEON poly 12 (the sword): the pickup fanfare (sample 6445, 2.29 s) is cut off when Rincewind starts "Ah - a sword that
		# goes 'ploink'!" 10 ticks (0.42 s) after it began. He waits for the whole fanfare (55 ticks) first.
		{"handle": 0x31839BBE, "fix": TinselFixes.SWORD_JINGLE, "edits": [
			{"k": "operand", "ip": 105, "old": 10, "new": 55},
		]},
		# DINING poly 11 (Windle's staff): after the staff is swapped for the broom handle (item 200) or the broom handle for the snake
		# (item 296) the script sets the global that says which staff he holds (g369: 547 broom handle, 548 snake) only AFTER
		# SETACTOR 162, which re-runs his actor script and picks the idle film from that global. So the old staff's idle film
		# came back (the snake turned up as the broom handle). SETACTOR now runs after the global is set.
		{"handle": 0x2C871B87, "fix": TinselFixes.WINDLE_STAFF_IDLE, "edits": [
			{"k": "operand", "ip": 252, "old": 162, "new": 162},
			{"k": "delete", "ip": 252, "count": 2},
			{"k": "insert", "ip": 283, "asm": ["IMM", 162, "LIBCALL", LIB_SETACTOR]},
			{"k": "operand", "ip": 348, "old": 162, "new": 162},
			{"k": "delete", "ip": 348, "count": 2},
			{"k": "insert", "ip": 375, "asm": ["IMM", 162, "LIBCALL", LIB_SETACTOR]},
		]},
		# S59 (bug 9): BAR poly 27, a second photo while one is up: Rincewind's film (20838744) ends with the photo held up to the
		# pillar (actor 82's reel, the same 19x19 picture as film 208376A8) and then the reel is gone, so the photo vanishes while
		# the barman shouts 662 and 5414. 208376A8 is played for actor 82 over the talk, and the actor is reset afterwards (its
		# own script puts the photo back only if one is up).
		{"handle": 0x2083C22B, "fix": TinselFixes.BAR_WRONG_PHOTO_FRAME, "edits": [
			{"k": "insert", "ip": 263, "asm": ["FILM", 0x208376A8, "ZERO", "ZERO", "MINUSONE", "ZERO", "ZERO", "LIBCALL", LIB_PLAY]},
			{"k": "insert", "ip": 283, "asm": ["IMM", 82, "LIBCALL", LIB_KILLACTOR, "IMM", 2, "ONE", "LIBCALL", LIB_WAITTIME, "IMM", 82, "LIBCALL", LIB_SETACTOR]},
		]},
	]

static func _put_back(actor: int, film: int) -> Array:
	return ["IMM", actor, "LIBCALL", LIB_SETACTOR, "FILM", film, "ZERO", "ZERO", "MINUSONE", "ZERO", "ZERO", "LIBCALL", LIB_PLAY]

## The code for `handle`, patched if any enabled patch is aimed at it.
static func apply(handle: int, code: PackedByteArray) -> PackedByteArray:
	var wanted: Array = []
	for p in table():
		if int(p["handle"]) == handle and TinselFixes.on(p["fix"]):
			wanted.append(p)
	if wanted.is_empty():
		return code
	var key := "%d|%s" % [handle, ",".join(wanted.map(func(p): return p["fix"]))]
	if _cache.has(key):
		return _cache[key]
	var edits: Array = []
	for p in wanted:
		edits.append_array(p["edits"])
	var out := rewrite(code, edits)
	if out.is_empty():
		skipped.append("0x%X %s" % [handle, key])
		out = code
	_cache[key] = out
	return out

static func _is_jump(op: int) -> bool:
	return op == OP_JUMP or op == OP_JMPFALSE or op == OP_JMPTRUE or op == OP_CALL

## Applies the edits; returns an empty array when one does not match.
static func rewrite(code: PackedByteArray, edits: Array) -> PackedByteArray:
	var ins := TinselPCodeDisassembler.disassemble(code, 0, false)
	# the script ends at the first HALT that no jump reaches beyond
	var max_target := 0
	var end_index := ins.size()
	for i in ins.size():
		var x: TinselPCodeDisassembler.Instruction = ins[i]
		if _is_jump(x.opcode):
			max_target = maxi(max_target, x.operand)
		if x.opcode == OP_HALT and x.ip >= max_target:
			end_index = i + 1
			break
	var by_ip := {}
	for i in end_index:
		by_ip[ins[i].ip] = i
	var inserts := {} # ip -> Array of asm arrays
	var replaced := {} # ip -> {operand} or {opcode}
	var deleted := {} # ip -> true
	for e in edits:
		var ip: int = e["ip"]
		if not by_ip.has(ip):
			return PackedByteArray()
		var x: TinselPCodeDisassembler.Instruction = ins[by_ip[ip]]
		match e["k"]:
			"operand":
				if not x.has_operand or x.operand != int(e["old"]) and (x.operand & 0xFFFFFFFF) != (int(e["old"]) & 0xFFFFFFFF):
					return PackedByteArray()
				replaced[ip] = {"operand": int(e["new"])}
			"opcode":
				if x.name != e["old"]:
					return PackedByteArray()
				replaced[ip] = {"opcode": OP_BY_NAME[e["new"]]}
			"insert":
				if not inserts.has(ip):
					inserts[ip] = []
				inserts[ip].append(e["asm"])
			"delete":
				var idx: int = by_ip[ip]
				for j in int(e["count"]):
					if idx + j >= end_index:
						return PackedByteArray()
					deleted[ins[idx + j].ip] = true
			_:
				return PackedByteArray()
	# layout
	var new_ip := {}
	var off := 0
	for i in end_index:
		var x: TinselPCodeDisassembler.Instruction = ins[i]
		new_ip[x.ip] = off
		if inserts.has(x.ip):
			for blk in inserts[x.ip]:
				off += _asm_size(blk)
		if deleted.has(x.ip):
			continue
		off += _inst_size(x, replaced.get(x.ip, {}))
	var out := PackedByteArray()
	for i in end_index:
		var x: TinselPCodeDisassembler.Instruction = ins[i]
		if inserts.has(x.ip):
			for blk in inserts[x.ip]:
				out.append_array(_asm_emit(blk, out.size()))
		if deleted.has(x.ip):
			continue
		var r: Dictionary = replaced.get(x.ip, {})
		if _is_jump(x.opcode):
			var target: int = x.operand
			if not new_ip.has(target):
				return PackedByteArray()
			out.append(x.opcode)
			out.append_array(_i32(new_ip[target]))
		elif r.has("operand"):
			out.append(x.opcode)
			out.append_array(_i32(r["operand"]))
		elif r.has("opcode"):
			out.append(r["opcode"])
		else:
			out.append_array(code.slice(_orig_pos(ins, i), _orig_pos(ins, i) + x.length))
	return out

static func _orig_pos(ins: Array, i: int) -> int:
	return ins[i].ip # the disassembler was started at 0, so ip is the byte offset

static func _inst_size(x: TinselPCodeDisassembler.Instruction, r: Dictionary) -> int:
	if _is_jump(x.opcode) or r.has("operand"):
		return 5
	return x.length

static func _asm_size(a: Array) -> int:
	var n := 0
	var i := 0
	while i < a.size():
		var t = a[i]
		if typeof(t) == TYPE_STRING and String(t).begins_with("label:"):
			i += 1
			continue
		match String(t):
			"ZERO", "ONE", "MINUSONE":
				n += 1
				i += 1
			"LIBCALL":
				n += 2
				i += 2
			_:
				n += 5 # IMM, FILM, JUMP, JMPFALSE, JMPTRUE
				i += 2
	return n

static func _asm_emit(a: Array, start: int) -> PackedByteArray:
	var labels := {}
	var pos := start
	var i := 0
	while i < a.size():
		var t = a[i]
		if typeof(t) == TYPE_STRING and String(t).begins_with("label:"):
			labels[String(t).substr(6)] = pos
			i += 1
			continue
		match String(t):
			"ZERO", "ONE", "MINUSONE":
				pos += 1
				i += 1
			"LIBCALL":
				pos += 2
				i += 2
			_:
				pos += 5
				i += 2
	var out := PackedByteArray()
	i = 0
	while i < a.size():
		var t = a[i]
		if typeof(t) == TYPE_STRING and String(t).begins_with("label:"):
			i += 1
			continue
		var name := String(t)
		if name == "ZERO" or name == "ONE" or name == "MINUSONE":
			out.append(OP_BY_NAME[name])
			i += 1
		elif name == "LIBCALL":
			out.append(OP_LIBCALL | 0x40)
			out.append(int(a[i + 1]) & 0xFF)
			i += 2
		elif name == "JUMP" or name == "JMPFALSE" or name == "JMPTRUE":
			out.append(OP_BY_NAME[name])
			out.append_array(_i32(labels[a[i + 1]]))
			i += 2
		else: # IMM, FILM
			out.append(OP_BY_NAME[name])
			out.append_array(_i32(int(a[i + 1])))
			i += 2
	return out

static func _i32(v: int) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(4)
	b.encode_s32(0, v if v < 0x80000000 else v - 0x100000000)
	return b
