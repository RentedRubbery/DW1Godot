extends SceneTree
## Text demo: godot --headless --path . --script res://tools/render_text.gd -- --data=<folder> --out=<prefix>
## RINCEROO entrance 2: hover the wardrobe (tag label), then LOOK at it (Rincewind talks).
func _shot(rt: TinselSceneRuntime, path: String) -> void:
	var img := Image.create(320, 200, false, Image.FORMAT_RGBA8); img.fill(Color.BLACK)
	for o in rt.host.draw_list():
		for p in o.player.pieces():
			img.blend_rect(p.image, Rect2i(Vector2i.ZERO, p.image.get_size()), p.top_left)
	for p in rt.host.overlay_pieces():
		img.blend_rect(p["image"], Rect2i(Vector2i.ZERO, p["image"].get_size()), p["top_left"])
	img.save_png(path); print("saved ", path)

func _initialize() -> void:
	var data := ""; var out := "text"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--data="): data = a.substr(7)
		elif a.begins_with("--out="): out = a.substr(6)
	var rm := TinselResourceManager.new(); rm.initialize(data)
	var fi := -1
	for i in rm.handles.entries.size():
		if rm.handles.entries[i].name.to_upper() == "RINCEROO.SCN": fi = i
	var rt := TinselSceneRuntime.new(); rt.start(rm, fi, 2)
	for i in 70: rt.tick()
	rt.pointer_move(200, 100)
	for i in 3: rt.tick()
	_shot(rt, out + "_tag.png")
	rt.pointer_move(150, 100); rt.pointer_click(TinselInteraction.Click.RIGHT)
	for i in 50: rt.tick()
	_shot(rt, out + "_talk.png")
	for l in rt.host.trace:
		if l.contains("TALK") or l.contains("PRINT"): print(l)
	quit()
