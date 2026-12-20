class_name TinselAsm
extends RefCounted

## A tiny assembler: builds a p-code script in memory. One method per instruction or per common pattern.
## Operand widths follow the game: 0x40 on the opcode = 8-bit operand; no flag = 32-bit.

var out := PackedByteArray()
var _fix_jumps: Array = [] ## [position of a 32-bit target, label index]
var _labels: Array = []

func _op(opcode: int) -> void:
	out.append(opcode)

func _i32(v: int) -> void:
	var b := PackedByteArray()
	b.resize(4)
	b.encode_s32(0, v)
	out.append_array(b)

func alloc(n: int) -> void:
	out.append(16 | 0x40)
	out.append(n & 0xFF)

func imm(v: int) -> void:
	_op(1)
	_i32(v)

func libcall(n: int) -> void:
	out.append(14 | 0x40)
	out.append(n)

func halt() -> void:
	_op(0)

func one() -> void: _op(3) # ONE
func escon() -> void: _op(40) # ESCON: Escape may skip what follows
func escoff() -> void: _op(41) # ESCOFF
func control(on: bool) -> void:
	# CONTROL(0) takes the player's control away; CONTROL(1) gives it back
	if on:
		one()
	else:
		zero()
	libcall(14)

func zero() -> void:
	_op(2)

## "if EVENT == n { ... }" the way the game's scripts do it: duplicate the event, compare, skip the block when it differs.
func when(n: int) -> void:
	_op(39) # DUP
	imm(n)
	_op(20) # EQUAL
	_op(18) # JMPFALSE
	_labels.append(out.size())
	_i32(0) # target patched in end_when()

func end_when() -> void:
	_op(17) # JUMP to the end of the whole chain (patched in bytes())
	_fix_jumps.append(out.size())
	_i32(0)
	var skip_from: int = _labels.pop_back()
	out.encode_s32(skip_from, out.size())

func walk_to_tag() -> void:
	imm(-2) # the lead actor
	zero()
	zero()
	libcall(91) # WALKTAG

func say_lead(text_id: int) -> void:
	zero() # film 0 = the lead actor
	imm(text_id)
	libcall(77) # TALK

func say_actor(actor: int, x: int, y: int, text_id: int) -> void:
	imm(actor)
	imm(x)
	imm(y)
	imm(text_id)
	libcall(98) # TALKAT

## The script's ending: every finished block jumps here. Then "ALLOC -1; HALT", as in the game's own scripts.
func finish() -> void:
	for pos in _fix_jumps:
		out.encode_s32(pos, out.size())
	alloc(-1)
	halt()

func bytes() -> PackedByteArray:
	return out
