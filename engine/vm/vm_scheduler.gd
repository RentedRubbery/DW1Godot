class_name TinselVmScheduler
extends RefCounted

## Runs several contexts cooperatively, one game tick at a time (24/s).
## A context runs until it halts or a library call blocks; blocked contexts
## are polled once per tick. Mirrors how ScummVM resumes a sleeping
## Interpret() at the same LIBCALL each tick.

var host: TinselVmHost
var contexts: Array[TinselVmContext] = []
var tick_count: int = 0
var steps_per_run: int = 200000 ## guard against busy loops that never block
var step_limit_hits: int = 0

func _init(p_host: TinselVmHost) -> void:
	host = p_host

func add(ctx: TinselVmContext) -> void:
	contexts.append(ctx)

func tick() -> void:
	tick_count += 1
	host.tick_now = tick_count
	for ctx in contexts.duplicate():
		if ctx.is_finished():
			continue
		if ctx.state == TinselVmContext.State.SLEEPING:
			var p: Dictionary = ctx.pending
			var done := false
			if p["sleep_left"] > 0:
				p["sleep_left"] -= 1
				done = p["sleep_left"] <= 0 and not p["wait"].is_valid()
			if p["wait"].is_valid():
				done = p["wait"].call()
			if not done and ctx.escaped() and TinselFixes.on(TinselFixes.ESCAPE_SKIP):
				var nm := TinselDw1Library.name_of(p["index"])
				if TinselInterpreter.ESC_NAMES.has(nm):
					if host.has_method("escape_skip"):
						host.escape_skip(ctx, nm, p.get("args", PackedInt32Array()))
					done = true
			if not done:
				continue
			TinselInterpreter.finish_pending(ctx)
		var status := TinselInterpreter.run(ctx, host, steps_per_run)
		if status == TinselInterpreter.Status.STEP_LIMIT:
			step_limit_hits += 1

## Resume contexts whose wait condition has just become true, without counting a tick (used right after films end).
func wake() -> void:
	for ctx in contexts.duplicate():
		if ctx.is_finished() or ctx.state != TinselVmContext.State.SLEEPING:
			continue
		var p: Dictionary = ctx.pending
		if not p["wait"].is_valid() or p["sleep_left"] > 0 or not p["wait"].call():
			continue
		TinselInterpreter.finish_pending(ctx)
		var status := TinselInterpreter.run(ctx, host, steps_per_run)
		if status == TinselInterpreter.Status.STEP_LIMIT:
			step_limit_hits += 1

func all_finished() -> bool:
	for ctx in contexts:
		if not ctx.is_finished():
			return false
	return true
