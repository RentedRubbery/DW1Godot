class_name TinselVmHost
extends RefCounted

## What the interpreter calls when a program executes LIBCALL. Subclasses
## implement the library; this base class records a trace and gives every
## call a neutral result so scripts can be run before the engine exists.

class Result extends RefCounted:
	var value: int = 0
	## Sleep this many ticks before the call completes (WaitTime etc.)
	var sleep_ticks: int = 0
	## Optional: polled each tick; the call completes when it returns true.
	var wait: Callable = Callable()
	## Optional: when set, called as the call completes to produce the value
	## (for results only known after waiting, e.g. WALKED).
	var value_fn: Callable = Callable()
	func blocks() -> bool:
		return sleep_ticks > 0 or wait.is_valid()

var globals: PackedInt32Array = PackedInt32Array()
var trace: PackedStringArray = PackedStringArray()
var trace_limit: int = 100000
var tick_now: int = 0
var rng := RandomNumberGenerator.new()

## Calls whose behaviour is not implemented yet, with how often they ran.
var stubs_hit: Dictionary = {}

## Every global write, oldest first: {n, tick, scene, script, actor, old, new}. `tick` runs on across scene changes.
## Mirrors the GSTORE traces in the user's workbook so both can be compared. Capped; oldest entries are dropped.
const GLOBAL_LOG_CAP := 20000
var global_log: Array[Dictionary] = []
var log_tick_offset: int = 0
var scene_label: String = ""

func store_global(index: int, value: int, ctx: TinselVmContext) -> void:
	var old := globals[index]
	globals[index] = value
	if global_log.size() >= GLOBAL_LOG_CAP:
		global_log.pop_front()
	global_log.append({"n": index, "tick": tick_now + log_tick_offset, "scene": scene_label,
		"script": ctx.name if ctx != null else "debug", "actor": ctx.actor_id if ctx != null else 0, "old": old, "new": value})

## Same wording as the workbook's captures: "GSTORE global[19] 0 -> 425  (scene=PALENT script=... actor=325)".
static func format_global_entry(e: Dictionary) -> String:
	return "[%d] GSTORE global[%d] %d -> %d  (scene=%s script=%s actor=%d)" % [e["tick"], e["n"], e["old"], e["new"], e["scene"], e["script"], e["actor"]]

func global_log_text(only_changes: bool = false) -> String:
	var lines := PackedStringArray()
	for e in global_log:
		if only_changes and e["old"] == e["new"]:
			continue
		lines.append(format_global_entry(e))
	return "\n".join(lines)

func set_global_count(n: int) -> void:
	globals.resize(n)
	globals.fill(0)

func log_line(text: String) -> void:
	if trace.size() < trace_limit:
		trace.append("[%d] %s" % [tick_now, text])

## Called for every LIBCALL. `args` are in push order (pp[0] first).
func call_library(ctx: TinselVmContext, index: int, args: PackedInt32Array) -> Result:
	var res := Result.new()
	var lib_name := TinselDw1Library.name_of(index)
	match lib_name:
		"WAITTIME":
			# WaitTime(time, frame): time*24 ticks unless frame != 0; it sleeps
			# time+1 ticks because of the do/while (tinlib.cpp).
			var t: int = args[0]
			if args[1] == 0:
				t *= TinselAnimStepper.ONE_SECOND
			res.sleep_ticks = maxi(t, 0) + 1
		"RANDOM":
			# RandomFn(n1, n2, norpt): n1 + rand(0..n2-n1); limits may be reversed.
			var a: int = mini(args[0], args[1])
			var b: int = maxi(args[0], args[1])
			res.value = a + rng.randi_range(0, b - a)
		_:
			stubs_hit[lib_name] = int(stubs_hit.get(lib_name, 0)) + 1
	log_line("%s %s(%s)%s" % [ctx.name, lib_name, ", ".join(Array(args).map(func(v): return str(v))), (" -> %d" % res.value) if TinselDw1Library.returns_value(index) else ""])
	return res
