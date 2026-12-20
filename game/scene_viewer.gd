extends Node2D

## Debug viewer for decoded scene data (step 3). Shows a scene's background and
## overlays its polygons. Nothing here runs scripts or animates anything.
##
## Run:  godot --path . res://game/SceneViewer.tscn -- [--data=<folder>] [--scene=rinceroo.scn]
##
## Keys:
##   [ / ]  or  PageUp / PageDown   previous / next scene
##   Left / Right                   scroll wide scenes
##   P                              toggle polygon outlines
##   N                              toggle tag points and walk-to nodes
##   Esc                            quit
## Hover the mouse over the picture to list the polygons under it (using the
## original engine's point-in-polygon test).
##
## Testing aids (user args):
##   --screenshot=<png>   save the first fully drawn frame and quit
##   --hover=<x>,<y>      pretend the mouse is at this world position
##   --scroll=<x>         start scrolled to this world x
##   --no-polys           start with polygons hidden
##   --run=<entrance>     start in run mode (R toggles); --run-ticks=N pre-advances N ticks

var sc := 2 ## screen pixels per world pixel (1 for tall scenes such as the scene manager)
var view_h := 200 ## visible world height
const VIEW_WIDTH := 320 ## original screen size in world pixels
const VIEW_HEIGHT := 200
const TYPE_COLORS := {
	0: Color(0.2, 0.9, 0.2),   # PATH
	1: Color(0.0, 0.6, 0.3),   # NPATH
	2: Color(1.0, 0.2, 0.2),   # BLOCK
	3: Color(0.3, 0.5, 1.0),   # REFER
	4: Color(1.0, 0.3, 1.0),   # EFFECT
	5: Color(1.0, 0.9, 0.1),   # EXIT
	6: Color(0.1, 0.9, 1.0),   # TAG
	7: Color(1.0, 0.6, 0.1),   # SCALE
}

var rm: TinselResourceManager
var scene_indices: Array[int] = []
var current: int = 0
var info: TinselSceneInfo
var texture: ImageTexture
var scroll_x: int = 0
var show_polys := true
var show_points := true
var hover_world := Vector2i(-1, -1)
var fixed_hover := false
var screenshot_path := ""
var label: Label
var message := ""
var hopper_note := ""
var targets: Dictionary = {} ## polygon index -> what its script does (NEWSCENE/HOOKSCENE targets, items given)
var show_targets := false

func _ready() -> void:
	var data_root := ""
	var wanted := "rinceroo.scn"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--data="): data_root = arg.substr(7)
		elif arg.begins_with("--scene="): wanted = arg.substr(8)
		elif arg.begins_with("--screenshot="): screenshot_path = arg.substr(13)
		elif arg.begins_with("--hover="):
			var parts := arg.substr(8).split(",")
			if parts.size() == 2:
				hover_world = Vector2i(int(parts[0]), int(parts[1]))
				fixed_hover = true
		elif arg.begins_with("--scroll="): scroll_x = int(arg.substr(9))
		elif arg == "--no-polys": show_polys = false
		elif arg.begins_with("--run="):
			run_entrance = int(arg.substr(6))
			start_running = true
		elif arg.begins_with("--run-ticks="): run_ticks = int(arg.substr(12))

	var layer := CanvasLayer.new()
	add_child(layer)
	label = Label.new()
	label.position = Vector2(6, view_h * sc + 4)
	label.add_theme_font_size_override("font_size", 12)
	layer.add_child(label)

	rm = TinselResourceManager.new()
	if not rm.initialize(data_root):
		label.text = "No game data found.\n" + "\n".join(rm.errors)
		return
	var hopper := TinselSceneHopper.install_from_folder(rm)
	if hopper != null:
		hopper_note = "scene manager + cut scenes installed" if hopper.ok else "scene manager NOT installed: %s" % [hopper.errors]
	else:
		hopper_note = "SCENEMEN.GRA / INDEX_GRA not found beside the data: scene manager not shown"
	for e in rm.handles.entries:
		if TinselSceneLoader.load_scene_struc(rm, e.index) != null:
			scene_indices.append(e.index)
	scene_indices.sort_custom(func(a: int, b: int) -> bool: return rm.handles.entries[a].name.to_upper() < rm.handles.entries[b].name.to_upper())
	var start := rm.handles.find_by_name(wanted)
	current = maxi(0, scene_indices.find(start))
	_load_current()
	if start_running:
		_toggle_run()
		for i in run_ticks:
			if runtime == null:
				break
			runtime.tick()
		queue_redraw()

	if screenshot_path != "":
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var image := get_viewport().get_texture().get_image()
		image.save_png(screenshot_path)
		get_tree().quit()

var bg_player: TinselReelPlayer
## Run mode (R): the scene script, entrance script and actor scripts execute
## in the VM; films are drawn from the runtime's display list.
var runtime: TinselSceneRuntime
var run_entrance: int = 1
var start_running := false
var run_ticks := 0
var piece_textures: Dictionary = {} ## image handle -> ImageTexture
var tick_accum: float = 0.0
var animate: bool = true
var ticks_run: int = 0

func _load_current() -> void:
	rm.errors.clear()
	message = ""
	info = TinselSceneLoader.load_scene_info(rm, scene_indices[current])
	texture = null
	bg_player = null
	runtime = null
	piece_textures.clear()
	ticks_run = 0
	if info == null:
		message = "scene failed to load: " + "; ".join(rm.errors)
	elif info.background != null:
		texture = ImageTexture.create_from_image(info.background.decoded.image)
		var film := TinselStructs.read_film(rm, info.background.film_handle)
		if film != null:
			bg_player = TinselReelPlayer.for_film_reel(rm, film, 0)
			if bg_player != null:
				bg_player.tick() # first tick shows frame 0
	else:
		message = "no background found"
	var tall := info != null and info.background != null and info.background.decoded.image.get_height() > VIEW_HEIGHT
	sc = 1 if tall else 2
	view_h = info.background.decoded.image.get_height() if tall else VIEW_HEIGHT
	if tall:
		label.position = Vector2(VIEW_WIDTH + 10, 4)
		label.size = Vector2(300, 460)
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	else:
		label.position = Vector2(6, view_h * sc + 4)
		label.size = Vector2.ZERO
		label.autowrap_mode = TextServer.AUTOWRAP_OFF
	targets = _poly_targets() if info != null else {}
	show_targets = false
	scroll_x = clampi(scroll_x, 0, _max_scroll())
	queue_redraw()

## What each polygon's script does, read from its p-code: scene changes (NEWSCENE / HOOKSCENE with the scene's
## name and entrance), whether it saves the scene first, and how many items it hands out.
func _poly_targets() -> Dictionary:
	var out := {}
	var fi: int = info.file_index
	var cf := rm.get_chunk_file(fi)
	if cf == null:
		return out
	for p in info.polygons:
		if p.script_handle == 0 or TinselHandleTable.handle_index(p.script_handle) != fi:
			continue
		var off := TinselHandleTable.handle_offset(p.script_handle)
		var code := PackedByteArray()
		for c in cf.chunks:
			var end: int = c.payload_offset + (c.max_payload_size if c.payload_size < 0 else c.payload_size)
			if off >= c.payload_offset and off < end:
				code = cf.data.slice(off, end)
				break
		var prev := []
		var parts: Array[String] = []
		var items := 0
		var saves := false
		for ins in TinselPCodeDisassembler.disassemble(code, 0, true):
			if ins.opcode == TinselPCodeDisassembler.OP_LIBCALL:
				var nm := TinselDw1Library.name_of(ins.operand)
				if (nm == "NEWSCENE" or nm == "HOOKSCENE") and prev.size() >= 3:
					var hd: int = int(prev[prev.size() - 3]) & 0xFFFFFFFF
					var di := hd >> 23
					var sname := rm.handles.entries[di].name if di < rm.handles.entries.size() else "(not in this game)"
					parts.append("%s %s entrance %d" % [nm, sname, int(prev[prev.size() - 2])])
				elif nm == "SAVESCENE":
					saves = true
				elif nm == "ADDINV2" or nm == "ADDINV1":
					items += 1
				prev.clear()
			elif ins.opcode == 2:
				prev.append(0)
			elif ins.opcode == 3:
				prev.append(1)
			elif ins.has_operand:
				prev.append(ins.operand)
		if saves:
			parts.append("(SAVESCENE first)")
		if items > 0:
			parts.append("gives %d items" % items)
		var fix := TinselSceneHopper.fix_for(p.index) if info.name.to_upper() == TinselSceneHopper.FILE_NAME else []
		if not fix.is_empty():
			parts.insert(0, "FIXED: %s entrance %d (script said: %s)" % [String(fix[0]).to_upper(), fix[1], "; ".join(parts) if not parts.is_empty() else "?"])
			parts = parts.slice(0, 1)
		if not parts.is_empty():
			out[p.index] = ", ".join(parts)
	return out

func _toggle_run() -> void:
	if runtime != null:
		runtime = null
		queue_redraw()
		return
	runtime = TinselSceneRuntime.new()
	if not runtime.start(rm, scene_indices[current], run_entrance):
		message = "run failed: " + "; ".join(runtime.errors)
		runtime = null
	queue_redraw()

func _max_scroll() -> int:
	if info == null or info.background == null:
		return 0
	return maxi(0, info.background.decoded.image.get_width() + info.background.position.x - VIEW_WIDTH)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and not fixed_hover:
		var world := _screen_to_world(event.position)
		if world != hover_world:
			hover_world = world
			queue_redraw()
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.shift_pressed and event.keycode >= KEY_A and event.keycode <= KEY_Z:
			_jump_letter(char(event.keycode))
			return
		match event.keycode:
			KEY_HOME: _jump_to(0)
			KEY_END: _jump_to(scene_indices.size() - 1)
			KEY_T: show_targets = not show_targets; queue_redraw()
			KEY_BRACKETRIGHT, KEY_PAGEDOWN: _step(1)
			KEY_BRACKETLEFT, KEY_PAGEUP: _step(-1)
			KEY_R: _toggle_run()
			KEY_LEFT: _scroll(-16)
			KEY_RIGHT: _scroll(16)
			KEY_P: show_polys = not show_polys; queue_redraw()
			KEY_N: show_points = not show_points; queue_redraw()
			KEY_ESCAPE: get_tree().quit()

func _jump_to(i: int) -> void:
	if scene_indices.is_empty():
		return
	current = clampi(i, 0, scene_indices.size() - 1)
	scroll_x = 0
	_load_current()

## Shift+letter: the next scene whose name starts with that letter (wraps).
func _jump_letter(letter: String) -> void:
	var n := scene_indices.size()
	for k in range(1, n + 1):
		var i := (current + k) % n
		if rm.handles.entries[scene_indices[i]].name.to_upper().begins_with(letter):
			_jump_to(i)
			return

func _step(delta: int) -> void:
	if scene_indices.is_empty():
		return
	current = posmod(current + delta, scene_indices.size())
	scroll_x = 0
	_load_current()

func _scroll(delta: int) -> void:
	scroll_x = clampi(scroll_x + delta, 0, _max_scroll())
	queue_redraw()

func _screen_to_world(p: Vector2) -> Vector2i:
	if p.y >= view_h * sc or p.x < 0 or p.y < 0:
		return Vector2i(-1, -1)
	return Vector2i(floori(p.x / sc) + scroll_x, floori(p.y / sc))

func _world_to_screen(p: Vector2) -> Vector2:
	return (p - Vector2(scroll_x, 0)) * sc

func _process(delta: float) -> void:
	if label == null:
		return
	if runtime != null:
		tick_accum += delta
		var rstep := 1.0 / TinselAnimStepper.ONE_SECOND
		while tick_accum >= rstep:
			tick_accum -= rstep
			ticks_run += 1
			runtime.tick()
			queue_redraw()
	elif animate and bg_player != null:
		tick_accum += delta
		var step := 1.0 / TinselAnimStepper.ONE_SECOND
		while tick_accum >= step:
			tick_accum -= step
			ticks_run += 1
			if bg_player.tick():
				queue_redraw()
	label.text = _info_text()

func _draw() -> void:
	draw_rect(Rect2(0, 0, VIEW_WIDTH * sc, view_h * sc), Color.BLACK)
	if runtime != null:
		for o in runtime.host.draw_list():
			for piece in o.player.pieces():
				var rt_tex: ImageTexture = piece_textures.get(piece.image_handle)
				if rt_tex == null:
					rt_tex = ImageTexture.create_from_image(piece.image)
					piece_textures[piece.image_handle] = rt_tex
				draw_texture_rect(rt_tex, Rect2(_world_to_screen(Vector2(piece.top_left)), Vector2(rt_tex.get_size()) * sc), false)
	elif bg_player != null and bg_player.is_visible():
		for piece in bg_player.pieces():
			var tex: ImageTexture = piece_textures.get(piece.image_handle)
			if tex == null:
				tex = ImageTexture.create_from_image(piece.image)
				piece_textures[piece.image_handle] = tex
			draw_texture_rect(tex, Rect2(_world_to_screen(Vector2(piece.top_left)), Vector2(tex.get_size()) * sc), false)
	elif texture != null:
		var pos := Vector2(info.background.position)
		var size := Vector2(texture.get_size())
		draw_texture_rect(texture, Rect2(_world_to_screen(pos), size * sc), false)
	if info == null or not show_polys:
		return
	var hits: Array = info.polygons_at(hover_world.x, hover_world.y) if hover_world.x >= 0 else []
	for p in info.polygons:
		var color: Color = TYPE_COLORS.get(p.type, Color.WHITE)
		var points := PackedVector2Array()
		for c in p.corners():
			points.append(_world_to_screen(c + Vector2(0.5, 0.5)))
		var hovered := hits.has(p)
		if hovered and Geometry2D.triangulate_polygon(points).size() > 0:
			draw_colored_polygon(points, Color(color, 0.25))
		points.append(points[0])
		draw_polyline(points, color, 3.0 if hovered else 1.0)
		if show_targets and targets.has(p.index):
			var tl := String(targets[p.index]).get_slice(",", 0)
			tl = tl.replace("NEWSCENE ", "").replace("HOOKSCENE ", "hook ").replace(".scn entrance ", " e")
			draw_string(ThemeDB.fallback_font, _world_to_screen(Vector2(p.corners()[0])) + Vector2(2, -2), "%d:%s" % [p.index, tl], HORIZONTAL_ALIGNMENT_LEFT, -1, 8, color)
		if show_points:
			if p.type == TinselSceneTables.TYPE_TAG or p.type == TinselSceneTables.TYPE_EXIT:
				var t := _world_to_screen(Vector2(p.tag_x, p.tag_y))
				draw_line(t - Vector2(4, 0), t + Vector2(4, 0), color, 1.0)
				draw_line(t - Vector2(0, 4), t + Vector2(0, 4), color, 1.0)
			if p.node_x != 0 or p.node_y != 0:
				draw_circle(_world_to_screen(Vector2(p.node_x, p.node_y)), 3.0, color)
			for n in p.nodes:
				draw_circle(_world_to_screen(n), 2.0, color)

func _info_text() -> String:
	if info == null:
		return message
	var lines: Array[String] = []
	var head := "%s  [%d/%d]  polygons %d  entrances %d  tagged actors %d" % [
		info.name, current + 1, scene_indices.size(), info.polygons.size(), info.entrances.size(), info.tagged_actors.size()]
	lines.append(head)
	if info.background != null:
		var bg := info.background
		lines.append("background %dx%d at (%d,%d)  scroll %d/%d" % [bg.decoded.image.get_width(), bg.decoded.image.get_height(), bg.position.x, bg.position.y, scroll_x, _max_scroll()])
	else:
		lines.append(message)
	if runtime != null:
		var last := runtime.host.trace[runtime.host.trace.size() - 1] if not runtime.host.trace.is_empty() else ""
		lines.append("RUN entrance %d  tick %d  film objects %d  last call: %s" % [run_entrance, runtime.scheduler.tick_count, runtime.host.objects.size(), last])
	if hover_world.x >= 0:
		var hits := info.polygons_at(hover_world.x, hover_world.y)
		var parts: Array[String] = []
		for p in hits:
			parts.append("#%d %s id=%d%s" % [p.index, p.type_name(), p.id, ("  -> " + targets[p.index]) if targets.has(p.index) else ""])
		lines.append("world (%d,%d): %s" % [hover_world.x, hover_world.y, ", ".join(parts) if not parts.is_empty() else "no polygon"])
	else:
		lines.append("hover the picture to see polygons")
	lines.append("[ ] scene (A-Z order)   Shift+letter jump   Home/End   arrows scroll   P polygons   N points   T targets   Esc quit")
	if hopper_note != "":
		lines.append(hopper_note)
	return "\n".join(lines)
