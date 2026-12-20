class_name TinselPCodeDisassembler
extends RefCounted

## Static decoder for Tinsel 1 p-code. It does NOT execute anything.
##
## Source: ScummVM engines/tinsel/pcode.cpp (OPCODE enum, Fetch, Interpret).
## An instruction is one byte: the low 6 bits are the opcode, bit 0x40 means
## an 8-bit signed operand, bit 0x80 means a 16-bit signed operand, neither
## means a 32-bit signed operand (little-endian). Jump and call targets are
## offsets from the start of the script.

const OPMASK := 0x3F
const OPSIZE8 := 0x40
const OPSIZE16 := 0x80

const OP_HALT := 0
const OP_FILM := 6
const OP_LIBCALL := 14
const OP_CDFILM := 43

const OP_NAMES := {
	0: "HALT", 1: "IMM", 2: "ZERO", 3: "ONE", 4: "MINUSONE", 5: "STR",
	6: "FILM", 7: "FONT", 8: "PAL", 9: "LOAD", 10: "GLOAD", 11: "STORE",
	12: "GSTORE", 13: "CALL", 14: "LIBCALL", 15: "RET", 16: "ALLOC",
	17: "JUMP", 18: "JMPFALSE", 19: "JMPTRUE", 20: "EQUAL", 21: "LESS",
	22: "LEQUAL", 23: "NEQUAL", 24: "GEQUAL", 25: "GREAT", 26: "PLUS",
	27: "MINUS", 28: "LOR", 29: "MULT", 30: "DIV", 31: "MOD", 32: "AND",
	33: "OR", 34: "EOR", 35: "LAND", 36: "NOT", 37: "COMP", 38: "NEG",
	39: "DUP", 40: "ESCON", 41: "ESCOFF", 42: "CIMM", 43: "CDFILM",
}

## Opcodes with an operand. CIMM is in ScummVM's enum ("loads signed
## immediate, special to case statements") but Interpret() has no case for
## it, so ScummVM can never run it. It is decoded with an operand per its
## comment and flagged `suspect`.
const OPERAND_OPS := [1, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 16, 17, 18, 19, 42, 43]
## Operands that are scene handles (STR, FILM, FONT, PAL, CDFILM).
const HANDLE_OPS := [5, 6, 7, 8, 43]

class Instruction extends RefCounted:
	var ip: int = 0 ## offset from the start of the script
	var opcode: int = 0
	var name: String = ""
	var known: bool = true
	var suspect: bool = false
	var has_operand: bool = false
	var operand: int = 0
	var length: int = 1

	func text() -> String:
		var out := "%5d  %-9s" % [ip, name]
		if has_operand:
			if opcode == TinselPCodeDisassembler.OP_LIBCALL:
				out += " %d (%s)" % [operand, TinselDw1Library.name_of(operand)]
			elif TinselPCodeDisassembler.HANDLE_OPS.has(opcode):
				var handle := operand & 0xFFFFFFFF
				out += " 0x%08X (file %d + 0x%X)" % [handle, TinselHandleTable.handle_index(handle), TinselHandleTable.handle_offset(handle)]
			else:
				out += " %d" % operand
		return out

## Decodes from `start`. Stops at the end of the array, at a truncated
## operand, or (if stop_at_halt) after the first HALT. Problems go into
## `errors`; bad bytes never crash the decoder.
static func disassemble(code: PackedByteArray, start: int = 0, stop_at_halt: bool = false, errors: Array[String] = []) -> Array[Instruction]:
	var out: Array[Instruction] = []
	var pos := start
	while pos < code.size():
		var byte := code[pos]
		var ins := Instruction.new()
		ins.ip = pos - start
		ins.opcode = byte & OPMASK
		ins.known = OP_NAMES.has(ins.opcode)
		ins.name = OP_NAMES.get(ins.opcode, "UNKNOWN_%d" % ins.opcode)
		ins.suspect = ins.opcode == 42
		pos += 1

		if not ins.known:
			errors.append("unknown opcode %d at ip %d" % [ins.opcode, ins.ip])
		elif OPERAND_OPS.has(ins.opcode):
			ins.has_operand = true
			var width := 4
			if byte & OPSIZE8:
				width = 1
			elif byte & OPSIZE16:
				width = 2
			if pos + width > code.size():
				errors.append("truncated operand at ip %d" % ins.ip)
				break
			match width:
				1: ins.operand = code.decode_s8(pos)
				2: ins.operand = code.decode_s16(pos)
				_: ins.operand = code.decode_s32(pos)
			pos += width
			ins.length = 1 + width

		out.append(ins)
		if stop_at_halt and ins.opcode == OP_HALT:
			break
	return out
