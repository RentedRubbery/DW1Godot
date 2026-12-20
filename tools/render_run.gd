extends SceneTree
## Runs a scene in the scene runtime and saves screenshots at chosen ticks.
##   godot --headless --path . --script res://tools/render_run.gd -- \
##       --data=<folder> --scene=RINCEROO --entrance=1 --at=1,60,200,400 \
##       --out=run [--scroll=0] [--set=101=1]
## Writes <out>_<tick>.png (320x200 window) and prints the library trace.
func _initialize() -> void:
	var data := ""; var scene_name := ""; var entrance := 1; var out := "run"
	var at: Array = [1]; var scroll := 0; var sets: Array = []; var show_trace := true
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--data="): data = a.substr(7)
		elif a.begins_with("--scene="): scene_name = a.substr(8).to_upper().trim_suffix(".SCN")
		elif a.begins_with("--entrance="): entrance = int(a.substr(11))
		elif a.begins_with("--out="): out = a.substr(6)
		elif a.begins_with("--scroll="): scroll = int(a.substr(9))
		elif a.begins_with("--set="): sets.append(a.substr(6))
		elif a == "--no-trace": show_trace = false
		elif a.begins_with("--at="):
			at = []
			for t in a.substr(5).split(","): at.append(int(t))
	var rm := TinselResourceManager.new()
	if not rm.initialize(data) or scene_name == "":
		print("need --data and --scene"); quit(2); return
	var fi := -1
	for i in rm.handles.entries.size():
		if rm.handles.entries[i].name.to_upper() == scene_name + ".SCN": fi = i
	var rt := TinselSceneRuntime.new()
	if not rt.start(rm, fi, entrance):
		print(rt.errors); quit(1); return
	for s in sets:
		var kv := String(s).split("=")
		rt.host.globals[int(kv[0])] = int(kv[1])
	var last: int = at.max()
	for t in range(1, last + 1):
		rt.tick()
		if at.has(t):
			var img := Image.create(320, 200, false, Image.FORMAT_RGBA8)
			img.fill(Color.BLACK)
			for o in rt.host.draw_list():
				for p in o.player.pieces():
					var src: Image = p.image
					img.blend_rect(src, Rect2i(Vector2i.ZERO, src.get_size()), p.top_left - Vector2i(scroll, 0))
			for p in rt.host.overlay_pieces():
				img.blend_rect(p["image"], Rect2i(Vector2i.ZERO, p["image"].get_size()), p["top_left"] - Vector2i(scroll, 0))
			var path := "%s_%d.png" % [out, t]
			img.save_png(path)
			print("tick %d: %d film objects, wrote %s" % [t, rt.host.objects.size(), path])
	if show_trace:
		print("\n".join(rt.host.trace))
	print("faults: ", rt.faults(), " stubs: ", rt.host.stubs_hit.keys())
	rm.free(); quit()
