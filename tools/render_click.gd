extends SceneTree
## Scripted-input screenshot: godot --headless --path . --script res://tools/render_click.gd -- --data=<folder> --out=shot.png
## Enters RINCEROO (entrance 2), clicks the ground, and saves the frame ~3 s later.
func _initialize() -> void:
	var data := ""; var out := "click.png"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--data="): data = a.substr(7)
		elif a.begins_with("--out="): out = a.substr(6)
	var rm := TinselResourceManager.new(); rm.initialize(data)
	var fi := -1
	for i in rm.handles.entries.size():
		if rm.handles.entries[i].name.to_upper() == "RINCEROO.SCN": fi = i
	var rt := TinselSceneRuntime.new(); rt.start(rm, fi, 2)
	for i in 70: rt.tick()
	rt.pointer_move(250, 185); rt.pointer_click(TinselInteraction.Click.LEFT)
	for i in 80: rt.tick()
	var img := Image.create(320, 200, false, Image.FORMAT_RGBA8); img.fill(Color.BLACK)
	for o in rt.host.draw_list():
		for p in o.player.pieces():
			img.blend_rect(p.image, Rect2i(Vector2i.ZERO, p.image.get_size()), p.top_left)
	for p in rt.host.overlay_pieces():
		img.blend_rect(p["image"], Rect2i(Vector2i.ZERO, p["image"].get_size()), p["top_left"])
	img.save_png(out); print("saved ", out); quit()
