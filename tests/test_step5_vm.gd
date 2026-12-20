extends SceneTree

var fails := 0
var checks := 0

func check(c: bool, msg: String) -> void:
	checks += 1
	if not c:
		fails += 1
		print("FAIL: ", msg)

func _initialize() -> void:
	var data := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--data="):
			data = a.substr(7)
	_synthetic()
	var rm := TinselResourceManager.new()
	if rm.initialize(data):
		_real(rm)
		rm.free()
	else:
		print("no data folder; synthetic tests only")
	print("%d checks, %d failures" % [checks, fails])
	quit(1 if fails else 0)

# ---------- helpers to assemble bytecode ----------
const OP := {"HALT": 0, "IMM": 1, "ZERO": 2, "ONE": 3, "M1": 4, "LOAD": 9, "GLOAD": 10, "STORE": 11,
	"GSTORE": 12, "CALL": 13, "LIBCALL": 14, "RET": 15, "ALLOC": 16, "JUMP": 17, "JMPFALSE": 18,
	"JMPTRUE": 19, "EQ": 20, "LT": 21, "LE": 22, "NE": 23, "GE": 24, "GT": 25, "ADD": 26, "SUB": 27,
	"LOR": 28, "MUL": 29, "DIV": 30, "MOD": 31, "AND": 32, "OR": 33, "XOR": 34, "LAND": 35, "NOT": 36,
	"COMP": 37, "NEG": 38, "DUP": 39}

func asm(items: Array) -> PackedByteArray:
	# items: op name, or [op name, operand] (operand encoded with the smallest fitting width)
	var out := PackedByteArray()
	for it in items:
		if it is String:
			out.append(OP[it])
		else:
			var o: int = OP[it[0]]
			var v: int = it[1]
			if v >= -128 and v <= 127:
				out.append(o | 0x40); out.append(v & 0xFF)
			elif v >= -32768 and v <= 32767:
				out.append(o | 0x80); out.append(v & 0xFF); out.append((v >> 8) & 0xFF)
			else:
				out.append(o)
				for k in 4: out.append((v >> (8 * k)) & 0xFF)
	return out

func run_code(items: Array, globals := 8) -> Dictionary:
	var host := TinselVmHost.new()
	host.set_global_count(globals)
	var ctx := TinselVmContext.new(asm(items), "t")
	var st := TinselInterpreter.run(ctx, host)
	return {"ctx": ctx, "host": host, "status": st}

func _synthetic() -> void:
	var r := run_code([["IMM", 7], ["IMM", 5], "SUB", ["GSTORE", 0], ["IMM", -9], ["IMM", 4], "DIV", ["GSTORE", 1],
		["IMM", -9], ["IMM", 4], "MOD", ["GSTORE", 2], ["IMM", 100000], ["IMM", 100000], "MUL", ["GSTORE", 3], "HALT"])
	check(r.status == TinselInterpreter.Status.HALTED, "arithmetic program halts")
	var g: PackedInt32Array = r.host.globals
	check(g[0] == 2, "7-5 = 2")
	check(g[1] == -2, "-9/4 truncates toward zero (-2), got %d" % g[1])
	check(g[2] == -1, "-9%%4 = -1 (C sign), got %d" % g[2])
	check(g[3] == 1410065408, "100000*100000 wraps to int32 (%d)" % g[3])

	# comparisons / logic / unary
	r = run_code([["IMM", 3], ["IMM", 3], "EQ", ["GSTORE", 0], ["IMM", 2], ["IMM", 5], "GE", ["GSTORE", 1],
		"ONE", "ZERO", "LOR", ["GSTORE", 2], "ONE", "ZERO", "LAND", ["GSTORE", 3], ["IMM", 5], "NEG", ["GSTORE", 4],
		["IMM", 0], "NOT", ["GSTORE", 5], ["IMM", 0], "COMP", ["GSTORE", 6], "M1", "DUP", "ADD", ["GSTORE", 7], "HALT"])
	g = r.host.globals
	check(g[0] == 1 and g[1] == 0 and g[2] == 1 and g[3] == 0, "comparisons and logical ops")
	check(g[4] == -5 and g[5] == 1 and g[6] == -1 and g[7] == -2, "NEG NOT COMP DUP")

	# conditional jump: JMPFALSE jumps when the popped value is 0 and the target is an ABSOLUTE offset.
	# layout: 0: ZERO | 1: JMPFALSE(8bit) -> 7 (3 bytes: 1..2) | 3: IMM 1 (2 bytes) | 5: GSTORE 0 (2 bytes) | 7: HALT
	r = run_code(["ZERO", ["JMPFALSE", 7], ["IMM", 1], ["GSTORE", 0], "HALT"])
	check(r.host.globals[0] == 0, "JMPFALSE on 0 skips the store")
	r = run_code(["ONE", ["JMPFALSE", 7], ["IMM", 1], ["GSTORE", 0], "HALT"])
	check(r.host.globals[0] == 1, "JMPFALSE on 1 falls through")

	# CALL / RET with a local variable. Frame layout per pcode.cpp: CALL stores static link, dynamic link,
	# return address at sp+1..sp+3 and sets bp = sp+1; locals are stack[bp+n].
	# 0: CALL 6 (2b) | 2: GSTORE.. use: main: CALL f ; HALT ; f: ALLOC 3 ; IMM 42 ; STORE local 3 ; LOAD 3 ; GSTORE 0 ; ALLOC -3 ; RET
	var code := asm([["CALL", 4], "HALT"])  # CALL(2 bytes)+HALT(1) = 3 bytes; pad to 4
	code.append(0)
	code.append_array(asm([["ALLOC", 3], ["IMM", 42], ["STORE", 3], ["LOAD", 3], ["GSTORE", 0], ["ALLOC", -3], "RET"]))
	# fix: CALL target must be 4 where the function begins
	var host := TinselVmHost.new(); host.set_global_count(4)
	var ctx := TinselVmContext.new(code, "call")
	var st := TinselInterpreter.run(ctx, host)
	check(st == TinselInterpreter.Status.HALTED and host.globals[0] == 42 and ctx.sp == 0, "CALL/ALLOC/STORE/LOAD/RET round trip (status %d err %s sp %d)" % [st, ctx.error_text, ctx.sp])

	# library call stack effects + blocking: WAITTIME(1 frame) sleeps 2 ticks, RANDOM leaves one value
	var wt := TinselDw1Library.index_of("WAITTIME")
	var rnd := TinselDw1Library.index_of("RANDOM")
	code = asm([["IMM", 1], ["IMM", 1], ["LIBCALL", wt], ["IMM", 10], ["IMM", 20], "ZERO", ["LIBCALL", rnd], ["GSTORE", 0], "HALT"])
	host = TinselVmHost.new(); host.set_global_count(2)
	ctx = TinselVmContext.new(code, "lib")
	var sched := TinselVmScheduler.new(host)
	sched.add(ctx)
	sched.tick()
	check(ctx.state == TinselVmContext.State.SLEEPING and ctx.sp == 2, "WAITTIME blocks with its 2 args still on the stack")
	sched.tick()
	check(ctx.state == TinselVmContext.State.SLEEPING, "still sleeping after 1 more tick (time+1 = 2 ticks)")
	sched.tick()
	check(ctx.state == TinselVmContext.State.HALTED and host.globals[0] >= 10 and host.globals[0] <= 20, "resumes after time+1 ticks; RANDOM in range (%d)" % host.globals[0])

	# faults
	r = run_code([["IMM", 1], ["IMM", 0], "DIV", "HALT"])
	check(r.status == TinselInterpreter.Status.FAULTED, "division by zero faults, not crashes")
	r = run_code([["GLOAD", 99], "HALT"])
	check(r.status == TinselInterpreter.Status.FAULTED, "global out of range faults")
	r = run_code(["ONE", "HALT"])
	check(r.status == TinselInterpreter.Status.FAULTED, "HALT with unbalanced stack faults")
	r = run_code([["JUMP", 0]])
	var host2 := TinselVmHost.new()
	var ctx2 := TinselVmContext.new(asm([["JUMP", 0]]), "spin")
	check(TinselInterpreter.run(ctx2, host2, 1000) == TinselInterpreter.Status.STEP_LIMIT, "busy loop hits the step limit")
	check(TinselDw1Library.args_of(rnd) == 3 and TinselDw1Library.effect_of(rnd) == -2 and TinselDw1Library.returns_value(rnd), "RANDOM table: 3 args, effect -2, returns")

class NoBlockHost extends TinselVmHost:
	func call_library(ctx: TinselVmContext, index: int, args: PackedInt32Array) -> Result:
		var r := super.call_library(ctx, index, args)
		r.sleep_ticks = 0
		r.wait = Callable()
		return r

func _global_count(rm: TinselResourceManager) -> int:
	var idx := -1
	for fi in rm.handles.entries.size():
		if rm.handles.entries[fi].name.to_upper() == "DW.SCN":
			idx = fi
	var cf := rm.get_chunk_file(idx)
	var ch := cf.find_chunk(0x33340010)
	if ch == null:
		return -1
	return cf.payload(ch).decode_u32(0)

func _real(rm: TinselResourceManager) -> void:
	var nglob := _global_count(rm)
	print("TOTAL_GLOBALS = ", nglob)
	check(nglob > 384 and nglob < 2000, "global count plausible (%d)" % nglob)

	# ---- RINCEROO scene script against the annotated disassembly ----
	var rinceroo := -1
	for fi in rm.handles.entries.size():
		if rm.handles.entries[fi].name.to_upper() == "RINCEROO.SCN":
			rinceroo = fi
	var scene := TinselSceneLoader.load_scene_struc(rm, rinceroo)
	var host := TinselVmHost.new()
	host.set_global_count(nglob)
	var ctx := TinselVmContext.new(TinselVmCode.at_handle(rm, scene.script_handle), "RINCEROO scene")
	var sched := TinselVmScheduler.new(host)
	sched.add(ctx)
	for t in 5:
		sched.tick()
	print("\n".join(host.trace.slice(0, 8)))
	check(host.trace.size() >= 3, "scene script made library calls")
	check(host.trace[0].contains("BACKGROUND(151333560)"), "first call: BACKGROUND with film 0x09052AB8")
	check(host.trace[1].contains("PLAYMIDI(635944, 1, 0)"), "second call: PLAYMIDI(635944, 1, 0) in push order")
	check(ctx.state == TinselVmContext.State.SLEEPING, "then it waits on a frame (global 383 loop)")
	check(host.globals[101] == 0, "global 101 stored 0")
	# The script idles in a WAITTIME loop while global 101 == 0; when it becomes non-zero it
	# runs Rincewind's ambient walk/stand loop (RANDOM, WALKED, STAND ...).
	host.globals[101] = 1
	for t in 700: # it first waits RANDOM(10..20) seconds = up to 480 ticks
		sched.tick()
	var names := PackedStringArray()
	for line in host.trace.slice(host.trace.size() - 12):
		names.append(line.get_slice(" ", 3).get_slice("(", 0))
	print("after global 101 = 1: ", names)
	check(ctx.state != TinselVmContext.State.FAULTED, "no fault after the gate opens (%s)" % ctx.error_text)
	check(host.stubs_hit.has("STAND") or host.stubs_hit.has("WALK") or host.stubs_hit.has("WALKED"), "ambient loop reaches actor calls")

	# ---- every handler script in every scene must run without a VM fault ----
	var total := 0
	var halted := 0
	var limited := 0
	var faulted: Array[String] = []
	var seen := {}
	var stub_counts := {}
	for fi in rm.handles.entries.size():
		if not rm.handles.entries[fi].name.to_upper().ends_with(".SCN"):
			continue
		var info := TinselSceneLoader.load_scene_info(rm, fi)
		if info == null:
			continue
		var handles: Array = [["scene", info.scene.script_handle]]
		for e in info.entrances:
			handles.append(["entrance %d" % e.number, e.script_handle])
		for p in info.polygons:
			handles.append(["poly %d" % p.index, p.script_handle])
		for a in info.tagged_actors:
			handles.append(["actor %d" % a.actor_id, a.code_handle])
		for h in handles:
			if h[1] == 0 or seen.has(h[1]):
				continue
			seen[h[1]] = true
			var code := TinselVmCode.at_handle(rm, h[1])
			if code.is_empty():
				faulted.append("%s %s: code not found 0x%08X" % [info.name, h[0], h[1]])
				continue
			var nb := NoBlockHost.new()
			nb.set_global_count(nglob)
			nb.trace_limit = 0
			var c := TinselVmContext.new(code, "%s %s" % [info.name, h[0]])
			var st := TinselInterpreter.run(c, nb, 20000)
			total += 1
			match st:
				TinselInterpreter.Status.HALTED: halted += 1
				TinselInterpreter.Status.STEP_LIMIT: limited += 1
				_: faulted.append(c.error_text)
			for k in nb.stubs_hit:
				stub_counts[k] = int(stub_counts.get(k, 0)) + int(nb.stubs_hit[k])
	print("handler scripts: %d  halted cleanly=%d  step-limit=%d  faulted=%d" % [total, halted, limited, faulted.size()])
	for f in faulted.slice(0, 12):
		print("  fault: ", f)
	check(total > 1500, "swept %d handler scripts" % total)
	check(faulted.is_empty(), "no VM faults across all handler scripts (%d)" % faulted.size())
	var keys := stub_counts.keys()
	keys.sort()
	print("library calls reached (unimplemented): ", keys.size(), " distinct")
