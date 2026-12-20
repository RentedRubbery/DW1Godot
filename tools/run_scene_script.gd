extends SceneTree
## Runs a scene's script in the p-code VM with every library call traced.
##   godot --headless --path . --script res://tools/run_scene_script.gd -- \
##       --data=<folder> --scene=RINCEROO [--ticks=600] [--set=101=1] [--set=383=133]
## Library calls other than WAITTIME/RANDOM are NOT implemented yet: they are
## logged and return 0, so what you see is what the script asks for, not what
## the game would do.
func _initialize() -> void:
	var data := ""; var scene_name := ""; var ticks := 600
	var sets: Array = []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--data="): data = a.substr(7)
		elif a.begins_with("--scene="): scene_name = a.substr(8).to_upper().trim_suffix(".SCN")
		elif a.begins_with("--ticks="): ticks = int(a.substr(8))
		elif a.begins_with("--set="): sets.append(a.substr(6))
	var rm := TinselResourceManager.new()
	if not rm.initialize(data) or scene_name == "":
		print("need --data=<folder> --scene=<NAME>"); quit(2); return
	var fi := -1
	for i in rm.handles.entries.size():
		if rm.handles.entries[i].name.to_upper() == scene_name + ".SCN": fi = i
	var scene := TinselSceneLoader.load_scene_struc(rm, fi) if fi >= 0 else null
	if scene == null:
		print("no such scene with a SCENE chunk: ", scene_name); quit(1); return
	var dw := -1
	for i in rm.handles.entries.size():
		if rm.handles.entries[i].name.to_upper() == "DW.SCN": dw = i
	var cf := rm.get_chunk_file(dw)
	var host := TinselVmHost.new()
	host.set_global_count(cf.payload(cf.find_chunk(0x33340010)).decode_u32(0))
	for s in sets:
		var kv := String(s).split("=")
		host.globals[int(kv[0])] = int(kv[1])
	var ctx := TinselVmContext.new(TinselVmCode.at_handle(rm, scene.script_handle), scene_name + " scene")
	var sched := TinselVmScheduler.new(host)
	sched.add(ctx)
	for t in ticks:
		sched.tick()
		if ctx.is_finished(): break
	print("\n".join(host.trace))
	print("--- %d ticks, state=%s %s" % [sched.tick_count, TinselVmContext.State.find_key(ctx.state), ctx.error_text])
	rm.free(); quit()
