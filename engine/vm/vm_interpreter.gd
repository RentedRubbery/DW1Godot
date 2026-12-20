class_name TinselInterpreter
extends RefCounted

## Port of Interpret() from ScummVM engines/tinsel/pcode.cpp (Tinsel 1 / PC).
##
## Differences, on purpose:
##  * Division/modulo by zero and stack over/underflow fault the context
##    instead of crashing the process.
##  * Results are wrapped to int32, as in the original's int32 slots.
##  * ScummVM's script-bug workaround fragments (workaroundList) are NOT
##    applied here; they belong to the patch layer.

const OP_HALT := 0
const OP_IMM := 1
const OP_ZERO := 2
const OP_ONE := 3
const OP_MINUSONE := 4
const OP_STR := 5
const OP_FILM := 6
const OP_FONT := 7
const OP_PAL := 8
const OP_LOAD := 9
const OP_GLOAD := 10
const OP_STORE := 11
const OP_GSTORE := 12
const OP_CALL := 13
const OP_LIBCALL := 14
const OP_RET := 15
const OP_ALLOC := 16
const OP_JUMP := 17
const OP_JMPFALSE := 18
const OP_JMPTRUE := 19
const OP_EQUAL := 20
const OP_LESS := 21
const OP_LEQUAL := 22
const OP_NEQUAL := 23
const OP_GEQUAL := 24
const OP_GREAT := 25
const OP_PLUS := 26
const OP_MINUS := 27
const OP_LOR := 28
const OP_MULT := 29
const OP_DIV := 30
const OP_MOD := 31
const OP_AND := 32
const OP_OR := 33
const OP_EOR := 34
const OP_LAND := 35
const OP_NOT := 36
const OP_COMP := 37
const OP_NEG := 38
const OP_DUP := 39
const OP_ESCON := 40
const OP_ESCOFF := 41
const OP_CIMM := 42
const OP_CDFILM := 43

enum Status { HALTED, SLEEPING, STEP_LIMIT, FAULTED }

static func _i32(v: int) -> int:
	v &= 0xFFFFFFFF
	return v - 0x100000000 if v >= 0x80000000 else v

## Reads an operand of the width the opcode byte asks for, sign-extended.
## Returns the value; advances ctx-local position via the returned array.
static func _fetch(code: PackedByteArray, opcode: int, ip: int) -> Array:
	if opcode & 0x40:
		if ip + 1 > code.size():
			return [0, ip, false]
		var b := code[ip]
		return [b - 256 if b >= 128 else b, ip + 1, true]
	if opcode & 0x80:
		if ip + 2 > code.size():
			return [0, ip, false]
		var w := code[ip] | (code[ip + 1] << 8)
		return [w - 65536 if w >= 32768 else w, ip + 2, true]
	if ip + 4 > code.size():
		return [0, ip, false]
	return [_i32(code.decode_u32(ip)), ip + 4, true]

## Complete a library call that was waiting (or never blocked).
static func _apply_call_result(ctx: TinselVmContext, effect: int, returns: bool, value: int) -> void:
	ctx.sp += effect
	if returns:
		if ctx.sp < 0 or ctx.sp >= TinselVmContext.STACK_SIZE:
			ctx.fault("library result outside stack (sp=%d)" % ctx.sp)
			return
		ctx.stack[ctx.sp] = value

## Called by the scheduler when a sleeping context's call has finished.
## Library calls that end at once when Escape was pressed inside an ESCON..ESCOFF stretch (tinlib.cpp checks). Calls that
## return a value (WALKED) are left alone.
const ESC_NAMES := ["WAITTIME", "TALK", "TALKAT", "TALKATS", "PRINT", "PLAY", "TOPPLAY", "WALK", "WALKTAG", "WALKPOLY", "SWALK", "PLAYSAMPLE", "WAITFRAME"]

static func finish_pending(ctx: TinselVmContext) -> void:
	var p: Dictionary = ctx.pending
	ctx.pending = {}
	var value: int = p["value"]
	if p.get("value_fn", Callable()).is_valid():
		value = p["value_fn"].call()
	_apply_call_result(ctx, p["effect"], p["returns"], value)
	if ctx.state != TinselVmContext.State.FAULTED:
		ctx.state = TinselVmContext.State.READY

static func run(ctx: TinselVmContext, host: TinselVmHost, step_limit: int = 1000000) -> int:
	if ctx.state == TinselVmContext.State.FAULTED:
		return Status.FAULTED
	if ctx.state == TinselVmContext.State.HALTED:
		return Status.HALTED
	if ctx.state == TinselVmContext.State.SLEEPING:
		return Status.SLEEPING
	var code := ctx.code
	var stack := ctx.stack
	var steps := 0
	while true:
		if steps >= step_limit:
			return Status.STEP_LIMIT
		steps += 1
		ctx.steps += 1
		var ip := ctx.ip
		if ip < 0 or ip >= code.size():
			ctx.fault("ip outside code (size %d)" % code.size())
			return Status.FAULTED
		var opcode := code[ip]
		ip += 1
		var op := opcode & 0x3F
		var f: Array
		var tmp: int
		var tmp2: int
		match op:
			OP_HALT:
				ctx.ip = ip
				if ctx.sp != 0:
					ctx.fault("HALT with unbalanced stack (sp=%d)" % ctx.sp)
					return Status.FAULTED
				ctx.state = TinselVmContext.State.HALTED
				return Status.HALTED
			OP_IMM, OP_STR, OP_FILM, OP_CDFILM, OP_FONT, OP_PAL, OP_CIMM:
				f = _fetch(code, opcode, ip)
				if not f[2]:
					ctx.fault("operand runs past end of code")
					return Status.FAULTED
				ip = f[1]
				ctx.sp += 1
				if ctx.sp >= TinselVmContext.STACK_SIZE:
					ctx.fault("stack overflow")
					return Status.FAULTED
				stack[ctx.sp] = f[0]
			OP_ZERO, OP_ONE, OP_MINUSONE:
				ctx.sp += 1
				if ctx.sp >= TinselVmContext.STACK_SIZE:
					ctx.fault("stack overflow")
					return Status.FAULTED
				stack[ctx.sp] = 0 if op == OP_ZERO else (1 if op == OP_ONE else -1)
			OP_LOAD:
				f = _fetch(code, opcode, ip)
				ip = f[1]
				tmp = ctx.bp + f[0]
				ctx.sp += 1
				if tmp < 0 or tmp >= TinselVmContext.STACK_SIZE or ctx.sp >= TinselVmContext.STACK_SIZE:
					ctx.fault("local variable %d outside stack" % f[0])
					return Status.FAULTED
				stack[ctx.sp] = stack[tmp]
			OP_GLOAD:
				f = _fetch(code, opcode, ip)
				ip = f[1]
				if f[0] < 0 or f[0] >= host.globals.size():
					ctx.fault("GLOAD of global %d (have %d)" % [f[0], host.globals.size()])
					return Status.FAULTED
				ctx.sp += 1
				if ctx.sp >= TinselVmContext.STACK_SIZE:
					ctx.fault("stack overflow")
					return Status.FAULTED
				stack[ctx.sp] = host.globals[f[0]]
			OP_STORE:
				f = _fetch(code, opcode, ip)
				ip = f[1]
				tmp = ctx.bp + f[0]
				if tmp < 0 or tmp >= TinselVmContext.STACK_SIZE or ctx.sp < 0:
					ctx.fault("local store %d outside stack" % f[0])
					return Status.FAULTED
				stack[tmp] = stack[ctx.sp]
				ctx.sp -= 1
			OP_GSTORE:
				f = _fetch(code, opcode, ip)
				ip = f[1]
				if f[0] < 0 or f[0] >= host.globals.size() or ctx.sp < 0:
					ctx.fault("GSTORE of global %d (have %d, sp %d)" % [f[0], host.globals.size(), ctx.sp])
					return Status.FAULTED
				host.store_global(f[0], stack[ctx.sp], ctx)
				ctx.sp -= 1
			OP_CALL:
				f = _fetch(code, opcode, ip)
				ip = f[1]
				if ctx.sp + 3 >= TinselVmContext.STACK_SIZE:
					ctx.fault("stack overflow in CALL")
					return Status.FAULTED
				stack[ctx.sp + 1] = 0 # static link
				stack[ctx.sp + 2] = ctx.bp # dynamic link
				stack[ctx.sp + 3] = ip # return address
				ctx.bp = ctx.sp + 1
				ip = f[0]
			OP_LIBCALL:
				f = _fetch(code, opcode, ip)
				ip = f[1]
				ctx.ip = ip
				var index: int = f[0]
				if index < 0 or index >= TinselDw1Library.NAMES.size() or TinselDw1Library.NAMES[index] in TinselDw1Library.UNSUPPORTED:
					ctx.fault("unsupported library call %d (%s)" % [index, TinselDw1Library.name_of(index)])
					return Status.FAULTED
				var n := TinselDw1Library.args_of(index)
				if ctx.sp - n + 1 < 0:
					ctx.fault("%s needs %d arguments, stack has %d" % [TinselDw1Library.name_of(index), n, ctx.sp])
					return Status.FAULTED
				var args := PackedInt32Array()
				for k in n:
					args.append(stack[ctx.sp - n + 1 + k])
				if ctx.escaped() and TinselFixes.on(TinselFixes.ESCAPE_SKIP) and ESC_NAMES.has(TinselDw1Library.name_of(index)):
					if host.has_method("escape_skip"):
						host.escape_skip(ctx, TinselDw1Library.name_of(index), args)
					_apply_call_result(ctx, TinselDw1Library.effect_of(index), TinselDw1Library.returns_value(index), 0)
					continue
				var res := host.call_library(ctx, index, args)
				var effect := TinselDw1Library.effect_of(index)
				var returns := TinselDw1Library.returns_value(index)
				if res.blocks():
					ctx.pending = {"index": index, "effect": effect, "returns": returns,
						"value": res.value, "sleep_left": res.sleep_ticks, "wait": res.wait, "args": args,
						"value_fn": res.value_fn}
					ctx.state = TinselVmContext.State.SLEEPING
					return Status.SLEEPING
				_apply_call_result(ctx, effect, returns, res.value)
				if ctx.state == TinselVmContext.State.FAULTED:
					return Status.FAULTED
			OP_RET:
				if ctx.bp < 1 or ctx.bp + 2 >= TinselVmContext.STACK_SIZE:
					ctx.fault("RET with bad base pointer %d" % ctx.bp)
					return Status.FAULTED
				ctx.sp = ctx.bp - 1
				ip = stack[ctx.sp + 3]
				ctx.bp = stack[ctx.sp + 2]
			OP_ALLOC:
				f = _fetch(code, opcode, ip)
				ip = f[1]
				ctx.sp += f[0]
				if ctx.sp < 0 or ctx.sp >= TinselVmContext.STACK_SIZE:
					ctx.fault("ALLOC %d leaves sp=%d" % [f[0], ctx.sp])
					return Status.FAULTED
			OP_JUMP:
				f = _fetch(code, opcode, ip)
				ip = f[0]
			OP_JMPFALSE, OP_JMPTRUE:
				f = _fetch(code, opcode, ip)
				ip = f[1]
				if ctx.sp < 0:
					ctx.fault("conditional jump on empty stack")
					return Status.FAULTED
				var v := stack[ctx.sp]
				ctx.sp -= 1
				if (op == OP_JMPFALSE and v == 0) or (op == OP_JMPTRUE and v != 0):
					ip = f[0]
			OP_EQUAL, OP_LESS, OP_LEQUAL, OP_NEQUAL, OP_GEQUAL, OP_GREAT, OP_LOR, OP_LAND, \
			OP_PLUS, OP_MINUS, OP_MULT, OP_DIV, OP_MOD, OP_AND, OP_OR, OP_EOR:
				ctx.sp -= 1
				if ctx.sp < 0:
					ctx.fault("binary operator needs two values")
					return Status.FAULTED
				tmp = stack[ctx.sp]
				tmp2 = stack[ctx.sp + 1]
				match op:
					OP_EQUAL: tmp = 1 if tmp == tmp2 else 0
					OP_LESS: tmp = 1 if tmp < tmp2 else 0
					OP_LEQUAL: tmp = 1 if tmp <= tmp2 else 0
					OP_NEQUAL: tmp = 1 if tmp != tmp2 else 0
					OP_GEQUAL: tmp = 1 if tmp >= tmp2 else 0
					OP_GREAT: tmp = 1 if tmp > tmp2 else 0
					OP_LOR: tmp = 1 if (tmp != 0 or tmp2 != 0) else 0
					OP_LAND: tmp = 1 if (tmp != 0 and tmp2 != 0) else 0
					OP_PLUS: tmp = _i32(tmp + tmp2)
					OP_MINUS: tmp = _i32(tmp - tmp2)
					OP_MULT: tmp = _i32(tmp * tmp2)
					OP_DIV, OP_MOD:
						if tmp2 == 0:
							ctx.fault("division by zero")
							return Status.FAULTED
						# GDScript int / and % truncate toward zero like C.
						tmp = _i32(tmp / tmp2) if op == OP_DIV else _i32(tmp % tmp2)
					OP_AND: tmp = tmp & tmp2
					OP_OR: tmp = tmp | tmp2
					OP_EOR: tmp = tmp ^ tmp2
				stack[ctx.sp] = tmp
			OP_NOT:
				stack[ctx.sp] = 1 if stack[ctx.sp] == 0 else 0
			OP_COMP:
				stack[ctx.sp] = _i32(~stack[ctx.sp])
			OP_NEG:
				stack[ctx.sp] = _i32(-stack[ctx.sp])
			OP_DUP:
				if ctx.sp + 1 >= TinselVmContext.STACK_SIZE:
					ctx.fault("stack overflow in DUP")
					return Status.FAULTED
				stack[ctx.sp + 1] = stack[ctx.sp]
				ctx.sp += 1
			OP_ESCON:
				ctx.esc_on = true
				ctx.my_escape = TinselVmContext.esc_events
			OP_ESCOFF:
				ctx.esc_on = false
				ctx.my_escape = 0
			_:
				ctx.fault("unknown opcode %d (byte 0x%02X)" % [op, opcode])
				return Status.FAULTED
		ctx.ip = ip
	return Status.FAULTED
