class_name TinselAnimScript
extends RefCounted

## Static decoder for a reel animation script (anim.cpp, anim.h).
##
## A script is a run of int32 words with no stored length. Word values 0..11
## are opcodes (ANI_*), anything else is an animation-frame handle. Scripts
## are decoded by reachability from word 0 (following JUMP), so trailing data
## that belongs to the next structure is never read as script.

enum Op { END = 0, JUMP = 1, HFLIP = 2, VFLIP = 3, HVFLIP = 4, ADJUSTX = 5,
	ADJUSTY = 6, ADJUSTXY = 7, NOSLEEP = 8, CALL = 9, HIDE = 10, STOP = 11,
	FRAME = 100 }

const MAX_WORDS := 100000

class Instr extends RefCounted:
	var index: int = 0     ## word index of the opcode
	var op: int = 0        ## Op value
	var arg_x: int = 0     ## ADJUST dx / JUMP relative operand / CALL operand
	var arg_y: int = 0     ## ADJUST dy
	var frame_handle: int = 0
	var next: int = -1     ## word index of the following instruction (-1 = none)
	func words() -> int:
		match op:
			Op.JUMP, Op.ADJUSTX, Op.ADJUSTY, Op.CALL: return 2
			Op.ADJUSTXY: return 3
			_: return 1

var handle: int = 0

## Does the script ever jump back (a loop with no end)?
func loops() -> bool:
	for i in instrs:
		if instrs[i].op == Op.JUMP:
			return true
	return false

## word index -> Instr, for every reachable instruction
var instrs: Dictionary = {}
var errors: PackedStringArray = PackedStringArray()

static func decode(rm: TinselResourceManager, script_handle: int) -> TinselAnimScript:
	var s := TinselAnimScript.new()
	s.handle = script_handle
	var r := rm.reader_at(script_handle)
	if r == null:
		s.errors.append("script 0x%08X unreadable" % script_handle)
		return s
	var max_words := mini((r.size() - r.position) / 4, MAX_WORDS)
	var base := r.position
	var i := 0
	var guard := 0
	while guard < MAX_WORDS:
		guard += 1
		if s.instrs.has(i):
			break # loop closed
		if i < 0 or i >= max_words:
			s.errors.append("script 0x%08X runs to word %d outside its file" % [script_handle, i])
			break
		var w := r.u32_at(base + i * 4)
		var ins := Instr.new()
		ins.index = i
		if w <= 11:
			ins.op = w
		else:
			ins.op = Op.FRAME
			ins.frame_handle = w
		var n := ins.words()
		if i + n > max_words:
			s.errors.append("script 0x%08X: operand past end" % script_handle)
			break
		if n >= 2:
			ins.arg_x = _s32(r.u32_at(base + (i + 1) * 4))
		if n >= 3:
			ins.arg_y = _s32(r.u32_at(base + (i + 2) * 4))
		s.instrs[i] = ins
		match ins.op:
			Op.END:
				ins.next = -1
				break
			Op.JUMP:
				ins.next = i + 1 + ins.arg_x
				i = ins.next
			_:
				ins.next = i + n
				i = ins.next
	return s

static func _s32(v: int) -> int:
	return v - 0x100000000 if v >= 0x80000000 else v

func frame_handles() -> PackedInt64Array:
	var out := PackedInt64Array()
	for k in instrs:
		if instrs[k].op == Op.FRAME:
			out.append(instrs[k].frame_handle)
	return out

func count_op(op: int) -> int:
	var n := 0
	for k in instrs:
		if instrs[k].op == op:
			n += 1
	return n

## True when the script never reaches END (it loops forever).
func loops_forever() -> bool:
	return count_op(Op.END) == 0

func listing() -> String:
	var keys := instrs.keys()
	keys.sort()
	var lines := PackedStringArray()
	for k in keys:
		var ins: Instr = instrs[k]
		var t := "%4d  " % k
		match ins.op:
			Op.FRAME: t += "FRAME 0x%08X" % ins.frame_handle
			Op.JUMP: t += "JUMP %+d -> %d" % [ins.arg_x, ins.next]
			Op.ADJUSTX: t += "ADJUSTX %d" % ins.arg_x
			Op.ADJUSTY: t += "ADJUSTY %d" % ins.arg_x
			Op.ADJUSTXY: t += "ADJUSTXY %d %d" % [ins.arg_x, ins.arg_y]
			Op.CALL: t += "CALL 0x%08X" % ins.arg_x
			_: t += Op.find_key(ins.op)
		lines.append(t)
	return "\n".join(lines)
