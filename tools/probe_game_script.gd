extends SceneTree
## Runs DW.SCN's own script and prints which library calls it makes.
func _initialize() -> void:
	var data := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--data="): data = a.substr(7)
	var rm := TinselResourceManager.new()
	if not rm.initialize(data): print("open failed"); quit(1); return
	var fi := rm.handles.find_by_name("DW.SCN")
	var cf := rm.get_chunk_file(fi)
	var handle := -1
	for chunk in cf.chunks:
		if chunk.name == "PCODE":
			handle = (fi << 23) | chunk.payload_offset
			break
	var code := TinselVmCode.at_handle(rm, handle)
	print("code bytes: ", code.size())
	var host := TinselSceneHost.new()
	var info := TinselSceneLoader.load_scene_info(rm, rm.handles.find_by_name("RINCEROO.SCN"))
	host.setup(rm, info)
	host.set_global_count(388)
	var ctx := TinselVmContext.new(code, "game")
	var sched := TinselVmScheduler.new(host)
	sched.add(ctx)
	for i in 300:
		sched.tick()
		if ctx.is_finished(): break
	print("state ", ctx.state, " ", ctx.error_text, " ip ", ctx.ip)
	var counts := {}
	for t in host.trace:
		var name: String = t.split(" ")[2].split("(")[0] if t.split(" ").size() > 2 else t
		counts[name] = int(counts.get(name, 0)) + 1
	print(counts)
	print(host.trace.slice(0, 12))
	print("lead id ", host.movers.lead_id)
	quit(0)
