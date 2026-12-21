extends Node2D
## Plays one scene live with mouse input (step 8 test harness, not the final UI).
##   godot --path . res://game/PlayScene.tscn -- [--data=<folder>] [--scene=RINCEROO|START] [--entrance=2]
##   (no --scene: the game from the very start, like the original)
## Mouse: left = walk / WALKTO, right = LOOK, double left = ACTION.
## Esc opens the original options menu (Sound Control: music / sound effects / voice sliders; Subtitles; Restart; Quit).
## Keys: 1-9 restart at that entrance, Space pause, Period = single tick while paused,
##       F1 toggle info overlay, F2 show polygons, F3 SoundFont/chiptune, M mute music.
## Music plays through the built-in synth (M mutes). No sound effects/speech (needs ENGLISH.SMP), no inventory yet.

const SCALE := 2.0 ## 320x200 -> 640x400 inside the 640x480 window
const TICK := 1.0 / 24.0
const TEXT_SPEED := 23 ## percent; ScummVM's default talkspeed (see TinselSceneHost.text_speed)
const CUT_LATENCY := 7 ## ticks the old picture stays up at a scene change without a fade; measured from intro videos, see TinselSession.cut_latency

var rm: TinselResourceManager
var rt: TinselSceneRuntime
var session: TinselSession
var hopper_index := -1 ## scene hopper (F10), -1 when SCENEMEN.GRA / INDEX_GRA are not beside the game data
var hopper_note := ""
var start_game := true ## a normal launch plays the game from the start: DW.SCN -> PSYGNOSI -> TWG -> PERFECT1 -> TITLE (--scene=NAME starts in that scene instead)
var scene_file := -1
var scene_name := "START"
var entrance := 2
var img: Image
var tex: ImageTexture
var accum := 0.0
var paused := false
var _goodbye_ctx: TinselVmContext = null ## addition 13: the goodbye line that is playing before we quit
var _goodbye_left := 0.0
var show_info := TinselBuild.debug_tools() ## the debug strip under the picture; off in a release build
var show_polys := false
var show_egg_hint := false ## H: the swear easter egg's five click spots, numbered (FINALE only)
var label: Label
var fade_mode: int = TinselSession.FadeMode.FAST ## F8 cycles off / fast / medium
var fade_hold: int = 3 ## Shift+F8 cycles the black pause between the halves
var globals_panel: TinselGlobalsPanel
var give_typing := false ## F12: typing an item id to put into the Luggage
var give_text := ""
var show_globals := false
var global_notes: TinselGlobalNotes
var _panel_note := ""
var audio: TinselAudioSystem
var menu: TinselPauseMenu ## Esc: pause menu / options (step 16)
var display := TinselDisplaySettings.new() ## the Display page's choices (window size, full screen, scaling, side bars)
var game := TinselGameSettings.new() ## play choices (autosave on/off)
var autosave := TinselAutosave.new() ## addition 23
var achievements := TinselAchievements.new() ## RecompLauncher achievements: events only, nothing visible
var icon := TinselSaveIcon.new() ## the white Luggage shown while the game saves
var _splash_active := false
var _splash_t := 0.0
var _splash_skip := false
var _splash_out_at := -1.0 ## when the splash starts to fade out (-1 = at the normal time)
var _splash_base: Dictionary = {}
var pad := TinselGamepad.new() ## the Game Controls page's choices (and the controller's button table)
var backdrop: Backdrop ## the blurred scene behind the picture when the side bars show art
var _origin := Vector2.ZERO ## where the picture's top-left sits in the window (window pixels)
var _scale_px := 1.0 ## window pixels per picture pixel (across)
var _scale_y := 1.0 ## window pixels per picture pixel (down): the same, or 1.2 times it in the original 4:3 shape
var _pad_pos := Vector2.ZERO ## the controller cursor's own position (window pixels)
var _pad_active := false ## the controller is steering the pointer (the OS mouse is not moved at all: the game keeps its own position)
var _mouse_seen := Vector2(-100, -100) ## where the real mouse was when the controller took over: if it moves, the mouse takes over again
var _backdrop_n := 0
var _pad_nav := false ## the D-pad has moved the menu highlight since the stick last moved the cursor

## A blurred, dimmed copy of the scene, drawn behind the picture over the whole visible area (the "side bars" art).
class Backdrop extends Node2D:
	var tex: ImageTexture
	var area := Rect2()
	var tint := Color.WHITE
	func _draw() -> void:
		if tex != null and area.size.x > 0.0:
			draw_texture_rect(tex, area, false, tint)

## Start-up: a notice box says "Checking for Discworld game files...", then either "Discworld files found!" (a second later the game goes on
## from PSYGNOSI) or what is wrong. Nothing from the game is used for it (see TinselStartupNotice). Starting in a single scene with
## --scene=NAME skips the notice when all is well.
enum Boot { CHECKING, FOUND, STOPPED, SPLASH, DONE }
const BOOT_CHECKING_S := 0.7 ## how long "Checking..." stays up at least, so it can be read
const BOOT_FOUND_S := 1.0
const QUIT_HINT := "\nPress any button to quit."
const QUIT_GRACE_S := 0.4 ## a key already held down when the problem screen appears must not close it
const NO_FILES_TEXT := "No Discworld game files found. This recompilation does not supply copyrighted game assets. Please place the Discworld game files in the data folder." + QUIT_HINT
var _boot := Boot.DONE
var _boot_t := 0.0
var _stop_t := 0.0 ## how long the problem screen has been up
var _boot_frames := 0
var _data_arg := ""
var _notice_rect: TextureRect
var _notice_layer: CanvasLayer

## One-time copy of the earlier settings and saves (Godot's user:// folder) into data/user and data/save.
func _migrate_old_settings() -> void:
	var line := TinselPaths.migrate_old()
	if line != "":
		print("[paths] ", line)
	if TinselPaths.fallback_note != "":
		push_warning(TinselPaths.fallback_note)

func _ready() -> void:
	RenderingServer.set_default_clear_color(Color.BLACK) # (the engine's own grey would show before anything is drawn)
	var quick := false
	for a in OS.get_cmdline_args(): # a launcher passes --data=<folder> without the "--" that separates a user's own arguments
		if a.begins_with("--data="): _data_arg = a.substr(7)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--data="): _data_arg = a.substr(7)
		elif a.begins_with("--scene="):
			scene_name = a.substr(8).to_upper().trim_suffix(".SCN")
			start_game = scene_name == "START"
			quick = not start_game
		elif a.begins_with("--entrance="): entrance = int(a.substr(11))
		elif a.begins_with("--save="): dos_save_path = a.substr(7)
	_notice_layer = CanvasLayer.new()
	_notice_layer.layer = 50
	add_child(_notice_layer)
	_notice_rect = TextureRect.new()
	_notice_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_notice_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_notice_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_notice_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_notice_layer.add_child(_notice_rect)
	_migrate_old_settings()
	display.load_saved()
	display.screen = DisplayServer.screen_get_usable_rect().size
	_apply_display() # the window the player chose (and full screen) from the first moment
	if quick:
		if _boot_check():
			_boot_game()
		return
	_boot = Boot.CHECKING
	_boot_t = 0.0
	_show_notice("Checking for Discworld game files...")

func _show_notice(text: String, heading: bool = false) -> void:
	_show_image(TinselStartupNotice.render(text, heading))

func _show_image(im: Image) -> void:
	if _notice_rect.texture == null:
		_notice_rect.texture = ImageTexture.create_from_image(im)
	else:
		(_notice_rect.texture as ImageTexture).update(im)
	_notice_layer.visible = true

## Open and check the game folder. True = fine to start. Otherwise the reason is on screen.
func _boot_check() -> bool:
	rm = TinselResourceManager.new()
	data_dir = _data_arg if _data_arg != "" else ProjectSettings.globalize_path("res://data/DISCWLD")
	if not rm.initialize(_data_arg):
		push_error("Data folder not found. Put DISCWLD in the data folder next to the program, or pass --data=")
		_boot = Boot.STOPPED
		_show_notice(NO_FILES_TEXT, true)
		return false
	files_report = TinselGameCheck.inspect(rm) # complete? the release the fixes were written for?
	if files_report.unsupported(): # the CD v1 (.GRA) files: found, but not what this was made for
		push_warning("Discworld CD v1 (.GRA) files found: not supported")
		_boot = Boot.STOPPED
		_show_notice(files_report.text() + QUIT_HINT, true)
		return false
	if not files_report.ok():
		push_error(files_report.text())
		_boot = Boot.STOPPED
		_show_notice(files_report.text() + "\nPlease place the Discworld game files in the data folder." + QUIT_HINT, true)
		return false
	if not files_report.verified():
		if not TinselGameCheck.RUN_FIXES_ON_UNKNOWN:
			TinselFixes.enabled = false # they name handles and ids of the verified release; on another one they could misfire
			TinselAdditions.enabled = false
		push_warning(files_report.text())
	return true

var files_report: TinselGameCheck.Report

func _boot_tick(delta: float) -> void:
	_boot_frames += 1
	_boot_t += delta
	match _boot:
		Boot.CHECKING:
			if _boot_frames < 3 or _boot_t < BOOT_CHECKING_S:
				return # let "Checking..." be drawn and read first
			if _boot_check():
				_boot = Boot.FOUND
				_boot_t = 0.0
				_show_notice("Discworld files found!" + ("" if files_report.verified() else ("\nA different release: the fixes and additions are on but untested." if TinselGameCheck.RUN_FIXES_ON_UNKNOWN else "\nA different release: the fixes and additions are off.")))
		Boot.FOUND:
			if _boot_t >= BOOT_FOUND_S:
				_boot = Boot.DONE
				_notice_layer.visible = false
				_boot_game()

## The game itself, once the files are known to be good.
func _boot_game() -> void:
	_boot = Boot.DONE
	_notice_layer.visible = false
	for i in rm.handles.entries.size():
		if rm.handles.entries[i].name.to_upper() == scene_name + ".SCN":
			scene_file = i
	_install_hopper()
	icon.load_frames(rm)
	img = Image.create(320, 200, false, Image.FORMAT_RGBA8)
	tex = ImageTexture.create_from_image(img)
	label = Label.new()
	label.position = Vector2(8, 340)
	label.size = Vector2(624, 135)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", 12)
	var layer := CanvasLayer.new()
	add_child(layer)
	layer.add_child(label)
	if files_report != null and not files_report.verified():
		_save_note = "Unrecognised game files: fixes and additions are " + ("on but untested" if TinselGameCheck.RUN_FIXES_ON_UNKNOWN else "off") + " (see the log)"
		_save_note_left = 12.0
	global_notes = TinselGlobalNotes.find([data_dir, data_dir.get_base_dir(), OS.get_executable_path().get_base_dir(), ProjectSettings.globalize_path("res://data")])
	audio = TinselAudioSystem.new()
	add_child(audio)
	for sf_path in _soundfont_candidates():
		if FileAccess.file_exists(sf_path) and audio.load_soundfont(sf_path):
			break
	audio.setup_mt32(_rom_dirs())
	audio.setup_windows_midi()
	audio.restore_driver()
	pad.load_saved()
	game.load_saved()
	autosave.settings = game
	achievements.start()
	TinselSplash.front_end = true
	menu = TinselPauseMenu.new(audio.settings, display, pad)
	menu.audio = audio
	menu.game = game
	backdrop = Backdrop.new()
	backdrop.show_behind_parent = true
	backdrop.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	backdrop.visible = false
	add_child(backdrop)
	display.changed.connect(_apply_display)
	_apply_display()
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN # hidden (the game draws its own pointer); NOT confined: confining stopped the mouse short of the window edges
	if start_game and TinselSplash.wanted(): # a normal run: the saving-icon notice comes first, then PSYGNOSI
		_splash_begin()
		_boot = Boot.SPLASH
		return
	_restart()

var dos_save_path := ""
var _save_note := ""
var _toast_tex: ImageTexture ## "Save Successful" in the game's own font, top left, for a couple of seconds (manual saves only)
var _toast_left := 0.0
var _save_note_left := 0.0

func _quick_load(slot: Variant) -> void:
	var d := TinselQuickSave.read(slot)
	if d.is_empty():
		_save_note = "no save found (%s)" % ProjectSettings.globalize_path(TinselQuickSave.slot_path(slot))
		_save_note_left = 4.0
		return
	var fresh := TinselSession.new()
	fresh.scene_changed.connect(_on_scene_changed)
	_configure_fades(fresh)
	var why := TinselQuickSave.restore(fresh, rm, d)
	if why != "":
		_save_note = "load failed: " + why
		_save_note_left = 6.0
		return
	audio.synth.stop()
	audio.attach(fresh.runtime.host)
	fresh.begin_fade_in()
	session = fresh
	_save_note = "loaded \"%s\" (%s)" % [d.get("desc", "") if d.get("desc", "") != "" else "Quick save", d.get("saved_at", "")]
	_save_note_left = 3.0
	_toast("Game Loaded")

func _load_dos_save(path: String) -> void:
	var fresh := TinselSession.new()
	fresh.scene_changed.connect(_on_scene_changed)
	_configure_fades(fresh)
	var ok := fresh.load_dos_save(rm, TinselDosSave.load_file(path))
	if not ok:
		push_warning("save load failed: %s" % [fresh.errors])
		return
	fresh.begin_fade_in()
	session = fresh

func _configure_fades(sess: TinselSession) -> void:
	sess.hopper_index = hopper_index
	sess.fade_mode = fade_mode
	sess.hold_ticks = fade_hold
	sess.cut_latency = CUT_LATENCY
	TinselSceneHost.text_speed = TEXT_SPEED

func _install_hopper() -> void:
	if not TinselBuild.debug_tools():
		return # the scene hopper is a developer tool
	if rm.handles.gra_named:
		hopper_note = "OFF - the .GRA build has no hopper files of its own"
		return
	var files := TinselSceneHopper.find_files(rm.data_dir)
	if files.is_empty():
		hopper_note = "OFF - put SCENEMEN.GRA and INDEX_GRA next to INDEX in " + rm.data_dir.resolve("INDEX").get_base_dir()
		return
	var extras := {}
	for nm in files["extras"]:
		extras[nm] = FileAccess.get_file_as_bytes(files["extras"][nm])
	var h := TinselSceneHopper.new().install(rm, FileAccess.get_file_as_bytes(files["gra"]), FileAccess.get_file_as_bytes(files["index"]), extras)
	if h.ok:
		hopper_index = h.file_index
		hopper_note = "scene hopper ready (F10)"
		if not h.missing.is_empty():
			hopper_note += "; not in this game: " + ", ".join(h.missing)
	else:
		hopper_note = "FAILED to install: %s" % [h.errors]
		push_warning("scene hopper not installed: %s" % [h.errors])

func _restart() -> void:
	if dos_save_path != "":
		var p := dos_save_path
		dos_save_path = ""
		_load_dos_save(p)
		return
	var fresh := TinselSession.new()
	fresh.scene_changed.connect(_on_scene_changed)
	_configure_fades(fresh)
	var ok := fresh.start_game(rm) if start_game else fresh.start(rm, scene_file, entrance)
	if not ok:
		# keep whatever was running; a bad entrance must not kill the current scene
		push_warning("scene failed: %s" % [fresh.errors])
		return
	audio.synth.stop() # R25: a new game (or a restarted scene) must not carry the old music on; the new scene starts its own
	fresh.begin_fade_in()
	session = fresh

func _on_scene_changed(new_rt: TinselSceneRuntime) -> void:
	rt = new_rt
	scene_name = new_rt.info.name
	audio.attach(rt.host)

var cursor: TinselCursor = null
var cursor_film_seen := 0
var cursor_accum := 0.0

func _cursor_visible() -> bool:
	return rt != null and (rt.host.control_on or menu.is_open())

func _step_cursor(delta: float, mouse: Vector2i) -> void:
	if not TinselFixes.on(TinselFixes.ORIGINAL_CURSOR):
		cursor = null
		return
	if cursor == null or cursor_film_seen != rt.host.cursor_film:
		cursor_film_seen = rt.host.cursor_film
		cursor = TinselCursor.create(rt.rm, cursor_film_seen)
	if cursor == null:
		return
	cursor_accum += delta
	while cursor_accum >= TICK:
		cursor_accum -= TICK
		cursor.tick(mouse, _cursor_visible())

## The picture's own size: 640x400 (the art, 16:10), plus the 80 px strip under it while the F1 info text is showing.
func base_size() -> Vector2i:
	return Vector2i(640, 480 if show_info else 400)

func _apply_display() -> void:
	display.base = base_size()
	display.apply(get_window())
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR if display.filter == "smooth" else CanvasItem.TEXTURE_FILTER_NEAREST

## The mouse in picture pixels (base size), and in the 320x200 scene's pixels kept inside the picture.
func _mouse_px() -> Vector2:
	return (_ptr() - _origin) / Vector2(_scale_px, _scale_y)

## The pointer in window pixels: the controller's own position while it is steering, otherwise the real mouse.
func _ptr() -> Vector2:
	var m := get_viewport().get_mouse_position()
	if _pad_active:
		if m.distance_to(_mouse_seen) > 2.0:
			_pad_active = false # the mouse was moved: it is in charge again
		else:
			return _pad_pos
	return m

func _mouse_in_picture() -> bool:
	return Rect2(Vector2.ZERO, Vector2(base_size())).has_point(_mouse_px())

func _scene_mouse() -> Vector2:
	var m := _mouse_px()
	var b := Vector2(base_size())
	return Vector2(clampf(m.x, 0.0, b.x - 1.0), clampf(m.y, 0.0, b.y - 1.0)) / SCALE

## Scale the picture to the window, centre it, and paint the space round it (black, or the blurred scene). The engine's content
## scaling is off, so the viewport is the window in real pixels and the node's own scale and position do the rest: the mouse in
## local coordinates is then exactly the picture's pixels.
func _layout_picture() -> void:
	var ws := get_viewport().get_visible_rect().size
	if ws.x <= 0.0:
		return
	var lay := TinselDisplaySettings.layout(ws, base_size(), display.filter == "whole", display.stretch())
	_scale_px = lay["scale"]
	_scale_y = lay["scale_y"]
	_origin = lay["origin"]
	position = _origin
	scale = Vector2(_scale_px, _scale_y)
	label.position = _origin + Vector2(8, 340) * Vector2(_scale_px, _scale_y)
	label.scale = Vector2(_scale_px, _scale_y)
	var art := display.bars != "black" and rt != null
	backdrop.visible = art
	if art:
		backdrop.area = Rect2(-_origin / Vector2(_scale_px, _scale_y), ws / Vector2(_scale_px, _scale_y))
		var d := display.bars_dim() * (session.brightness if session != null else 1.0)
		backdrop.tint = Color(d, d, d, 1.0)
		backdrop.queue_redraw()

func _update_backdrop() -> void:
	if display.bars == "black" or img == null:
		return
	_backdrop_n += 1
	if _backdrop_n % 3 != 1 and backdrop.tex != null:
		return
	var t := img.duplicate() as Image
	t.resize(32, 20, Image.INTERPOLATE_LANCZOS) # a tiny copy, stretched with smoothing: that is the blur
	if backdrop.tex == null:
		backdrop.tex = ImageTexture.create_from_image(t)
	else:
		backdrop.tex.update(t)

## A short message in the game's own (tag) font in the picture's top-left corner.
func _toast(text: String) -> void:
	if rt == null:
		return
	var tt := rt.host._make_text(text.to_ascii_buffer(), rt.host.font_for(rt.host.tag_font_handle), Color.WHITE, 0, 0, "tag")
	if tt == null or tt.image == null:
		return
	_toast_tex = ImageTexture.create_from_image(tt.image)
	_toast_left = 2.5
	_save_note_left = 0.0 # the plain bar is for problems only

func _process(delta: float) -> void:
	_toast_left = maxf(0.0, _toast_left - delta)
	_save_note_left = maxf(0.0, _save_note_left - delta)
	if _boot != Boot.DONE:
		if _boot == Boot.SPLASH:
			_splash_update(delta)
		elif _boot != Boot.STOPPED:
			_boot_tick(delta)
		else:
			_stop_t += delta
		return
	icon.tick(delta)
	_splash_update(delta)
	if rt == null:
		return
	audio.samples_paused = paused or menu.is_open() # voices and sound effects stop with the game (the music plays on)
	_layout_picture()
	_pad_poll(delta)
	_step_cursor(delta, Vector2i(_scene_mouse().floor()))
	if rt.host.cursor_warp != null: # MOVECURSOR
		var w: Vector2i = rt.host.cursor_warp - rt.host.scroll
		rt.host.cursor_warp = null
		var wpos := Vector2(w) * SCALE * Vector2(_scale_px, _scale_y) + _origin
		if _pad_active:
			_pad_pos = wpos
		else:
			get_viewport().warp_mouse(wpos)
	var mp := _scene_mouse()
	if not menu.is_open():
		rt.pointer_move(int(mp.x), int(mp.y))
	if rt.inventory_ui.is_dragging():
		rt.inventory_ui.drag_to(Vector2i(int(mp.x), int(mp.y)))
	if menu.is_open():
		menu.point(Vector2i(int(mp.x), int(mp.y)))
	elif not paused:
		accum += delta
		while accum >= TICK:
			accum -= TICK
			session.tick()
			if autosave.update(session):
				icon.show()
			achievements.update(session)
	if _goodbye_ctx != null:
		_goodbye_left -= delta
		if _goodbye_ctx.is_finished() or _goodbye_left <= 0.0:
			get_tree().quit()
	_compose()
	queue_redraw()

## Addition 23: the splash screen before the title. The session holds the hand-over to TITLE.SCN (splash_wanted) until this is done.
func _splash_begin() -> void:
	_splash_active = true
	_splash_skip = false
	_splash_out_at = TinselSplash.SECONDS - TinselSplash.FADE_SECONDS
	_splash_t = 0.0
	_splash_base = TinselSplash.build(icon)

func _splash_update(delta: float) -> void:
	if _boot != Boot.SPLASH:
		if session == null:
			return
		if session.splash_wanted and not _splash_active: # (the game was started in another scene and has now reached the title)
			_splash_begin()
	if not _splash_active:
		return
	_splash_t += delta
	if _splash_skip and _splash_t >= TinselSplash.SKIPPABLE_AFTER:
		_splash_out_at = minf(_splash_out_at, _splash_t) # skipped: start leaving now
	if _splash_t >= _splash_out_at + TinselSplash.FADE_SECONDS:
		_splash_active = false
		_notice_layer.visible = false
		_notice_rect.modulate = Color.WHITE
		TinselSplash.done = true
		if _boot == Boot.SPLASH: # the splash came first: now the game itself
			_boot = Boot.DONE
			_restart()
		else:
			session.splash_wanted = false
		return
	var b := TinselSplash.brightness(_splash_t, _splash_out_at)
	_notice_rect.modulate = Color(b, b, b, 1.0)
	_show_image(TinselSplash.frame(_splash_base, icon, _splash_t))

func _panel() -> TinselGlobalsPanel:
	if globals_panel == null or globals_panel.host != rt.host:
		var keep_filter := globals_panel.filter if globals_panel != null else ""
		globals_panel = TinselGlobalsPanel.new(rt.host, global_notes)
		globals_panel.filter = keep_filter
	return globals_panel

func _unhandled_input(e: InputEvent) -> void:
	if _boot == Boot.STOPPED: # no usable game files: any key, click or pad button closes the program
		if _stop_t > QUIT_GRACE_S and ((e is InputEventKey and e.pressed and not e.echo) or (e is InputEventMouseButton and e.pressed) or (e is InputEventJoypadButton and e.pressed)):
			get_tree().quit()
		get_viewport().set_input_as_handled()
		return
	if _splash_active: # the splash before the title: any key, click or button skips it once it has been up a moment
		if (e is InputEventKey and e.pressed and not e.echo) or (e is InputEventMouseButton and e.pressed) or (e is InputEventJoypadButton and e.pressed):
			_splash_skip = true
		get_viewport().set_input_as_handled()
		return
	var title := _on_title() # the title's WAITKEY must not see the player's keys and clicks (they open the menu)
	if rt != null and not title and (e is InputEventMouseMotion or e is InputEventKey or e is InputEventMouseButton or e is InputEventJoypadButton):
		rt.host.user_events += 1 # IDLETIME
	if rt != null and not title and ((e is InputEventKey and e.pressed and not e.echo) or (e is InputEventMouseButton and e.pressed)):
		rt.host.key_events += 1 # WAITKEY
	if rt == null:
		return
	if _goodbye_ctx != null: # saying goodbye: Esc skips it, everything else is ignored
		if (e is InputEventKey and e.pressed and e.keycode == KEY_ESCAPE) or (e is InputEventJoypadButton and e.pressed and ["skip", "pause"].has(TinselGamepad.action_for_button(e.button_index))):
			get_tree().quit()
		return
	if e is InputEventJoypadButton:
		_pad_button(e)
		get_viewport().set_input_as_handled()
		return
	if e is InputEventMouseButton and e.pressed and not _mouse_in_picture():
		return # a click out in the side bars does nothing
	if give_typing and e is InputEventKey and e.pressed:
		_give_key(e)
		get_viewport().set_input_as_handled()
		return
	if TinselBuild.debug_tools() and e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_F12 and not show_globals and not menu.is_open():
		give_typing = true
		give_text = ""
		get_viewport().set_input_as_handled()
		return
	if TinselBuild.debug_tools() and e is InputEventKey and e.pressed and e.keycode == KEY_F5:
		show_globals = not show_globals
		return
	if show_globals and e is InputEventKey and e.pressed:
		var pn := _panel()
		if e.keycode == KEY_F6:
			pn.only_nonzero = not pn.only_nonzero
		elif e.keycode == KEY_F7:
			var out := TinselPaths.user_dir().path_join("globals_log.txt")
			var f := FileAccess.open(out, FileAccess.WRITE)
			if f != null:
				f.store_string(rt.host.global_log_text())
				_panel_note = "log saved to " + out
		elif not pn.key(e.keycode, e.unicode, e.shift_pressed):
			show_globals = false # Esc with an empty filter closes the panel
		get_viewport().set_input_as_handled()
		return
	if menu.is_open():
		_menu_input(e)
		return
	if title and ((e is InputEventKey and e.pressed and not e.echo and _opens_title_menu(e)) or (e is InputEventMouseButton and e.pressed and e.button_index <= MOUSE_BUTTON_MIDDLE)):
		_open_menu()
		get_viewport().set_input_as_handled()
		return
	if e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_ESCAPE:
		if rt.host.scene_label.to_upper() == "CLOSEUP.SCN" and TinselFixes.on(TinselFixes.CLOSEUP_ESC):
			get_viewport().set_input_as_handled() # the screensaver: Esc only wakes the game (counted as a key above), no pause menu
			return
		_open_menu()
		get_viewport().set_input_as_handled()
		return
	if e is InputEventMouseButton and e.pressed and session != null and session.is_fading():
		return # no clicking through a transition
	if e is InputEventMouseButton and not e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		rt.inventory_ui.end_drag()
	elif e is InputEventMouseButton and e.pressed and (e.button_index == MOUSE_BUTTON_WHEEL_UP or e.button_index == MOUSE_BUTTON_WHEEL_DOWN):
		rt.inventory_ui.scroll_by(-1 if e.button_index == MOUSE_BUTTON_WHEEL_UP else 1)
	elif e is InputEventMouseButton and e.pressed:
		if e.button_index == MOUSE_BUTTON_LEFT:
			var mp := _scene_mouse()
			if rt.host.input_on() and rt.inventory_ui.begin_drag(Vector2i(int(mp.x), int(mp.y))):
				return # grabbed a window's label
			rt.pointer_click(TinselInteraction.Click.DOUBLE if e.double_click else TinselInteraction.Click.LEFT)
		elif e.button_index == MOUSE_BUTTON_RIGHT:
			rt.pointer_click(TinselInteraction.Click.RIGHT)
	elif e is InputEventKey and e.pressed and not e.echo and (e.ctrl_pressed or e.meta_pressed):
		# quick save / load (the Esc menu's Save and Load are the normal way): Ctrl+S, Ctrl+L
		if e.keycode == KEY_S:
			_save_note = TinselQuickSave.save(session, TinselQuickSave.QUICK)
			_save_note_left = 4.0
			if _save_note.begins_with("saved"):
				icon.show()
				_toast("Save Successful")
		elif e.keycode == KEY_L:
			_quick_load(TinselQuickSave.QUICK)
		get_viewport().set_input_as_handled()
	elif e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_M:
		audio.set_muted(not audio.muted) # the only plain key that is for the player
	elif e is InputEventKey and e.pressed and not e.echo and TinselBuild.debug_tools():
		if e.keycode >= KEY_1 and e.keycode <= KEY_9:
			entrance = e.keycode - KEY_0
			start_game = false
			scene_file = rm.handles.find_by_name(scene_name.to_upper().trim_suffix(".SCN") + ".SCN")
			_restart()
		elif e.keycode == KEY_END:
			# debug: straight to ENDGAME's closing scene (its only entrance is 5), so the credits can be watched without playing the end
			entrance = 5
			start_game = false
			scene_file = rm.handles.find_by_name("ENDGAME.SCN")
			_restart()
		elif e.keycode == KEY_F9:
			var p := data_dir.get_base_dir().path_join("DISCWLD.CD/SAVE/SG.1")
			if FileAccess.file_exists(p):
				_load_dos_save(p)
		elif e.keycode == KEY_SPACE:
			paused = not paused
		elif e.keycode == KEY_PERIOD and paused:
			session.tick()
		elif e.keycode == KEY_F8:
			if e.shift_pressed:
				fade_hold = [0, 3, 6, 12][(([0, 3, 6, 12].find(fade_hold)) + 1) % 4]
			else:
				fade_mode = (fade_mode + 1) % 3
			_configure_fades(session)
		elif e.keycode == KEY_F11:
			TinselSceneHopper.apply_fixes = not TinselSceneHopper.apply_fixes
			hopper_note = "corrected map targets " + ("ON" if TinselSceneHopper.apply_fixes else "OFF (the file's own targets)")
		elif e.keycode == KEY_F10:
			if not session.toggle_hopper() and hopper_index >= 0:
				hopper_note = "could not open: %s" % [session.errors.slice(-1)]
		elif e.keycode == KEY_F4:
			rt.host.debug_give_all(2) # debug: every object into Rincewind's inventory (it then scrolls)
		elif e.keycode == KEY_F1:
			show_info = not show_info
			_apply_display() # the picture is 80 px shorter without the info strip
		elif e.keycode == KEY_F2:
			show_polys = not show_polys
		elif e.keycode == KEY_H:
			show_egg_hint = not show_egg_hint # addition 8: numbered yellow boxes over the swear egg's five spots (FINALE)

## F12 prompt: digits, Backspace, Enter = put that object in the Luggage (box 1, never Rincewind's), Esc = cancel.
func _give_key(e: InputEventKey) -> void:
	if e.echo and e.keycode != KEY_BACKSPACE:
		return
	if e.keycode == KEY_ESCAPE:
		give_typing = false
	elif e.keycode == KEY_BACKSPACE:
		give_text = give_text.left(maxi(0, give_text.length() - 1))
	elif e.keycode == KEY_ENTER or e.keycode == KEY_KP_ENTER:
		give_typing = false
		_save_note = _give_to_luggage(int(give_text)) if give_text != "" else "no item id typed"
		_save_note_left = 4.0
	elif e.unicode >= 48 and e.unicode <= 57 and give_text.length() < 5:
		give_text += char(e.unicode)

func _give_to_luggage(id: int) -> String:
	var h := rt.host
	if h.obj_table == null or not h.obj_table.entries.has(id):
		return "item %d does not exist" % id
	h.add_to_inventory(1, id)
	return "item %d put in the Luggage" % id

## Addition 20: on the title screen nothing a player presses starts the opening; it opens the menu instead.
func _on_title() -> bool:
	return rt != null and TinselAdditions.title_menu_active(rt.host.scene_label)

## The three opening logos (Psygnosis, TWG, Perfect1) have no pause menu: Esc (or the pad's pause) skips them straight to the title.
func _on_logos() -> bool:
	return rt != null and ["PSYGNOSI.SCN", "TWG.SCN", "PERFECT1.SCN"].has(rt.host.scene_label.to_upper())

func _skip_logos() -> void:
	var fi := rm.handles.find_by_name("TITLE.SCN")
	if fi < 0:
		return
	var fresh := TinselSession.new()
	fresh.scene_changed.connect(_on_scene_changed)
	_configure_fades(fresh)
	if not fresh.start(rm, fi, 1):
		return
	audio.synth.stop()
	fresh.begin_fade_in()
	session = fresh

func _open_menu() -> void:
	if _on_logos():
		_skip_logos()
		return
	menu.title_mode = _on_title()
	menu.save_reason = TinselQuickSave.refusal(session)
	menu.open(rt.host)

## --- controller (the Game Controls page: Controller). The right stick moves the real mouse pointer, so everything that follows
## the mouse (hover, the cursor art, the menu) works unchanged; the buttons send the matching mouse clicks.
func _pad_id() -> int:
	var ids := Input.get_connected_joypads()
	for id in ids:
		if Input.is_joy_known(id):
			return id # a phantom device (a headset, a dongle) must not steer the cursor
	return ids[0] if not ids.is_empty() else -1

func _pad_poll(delta: float) -> void:
	if not pad.using_controller() or _goodbye_ctx != null:
		return
	var id := _pad_id()
	if id < 0:
		return
	var tilt := Vector2(Input.get_joy_axis(id, JOY_AXIS_RIGHT_X), Input.get_joy_axis(id, JOY_AXIS_RIGHT_Y))
	var step := TinselGamepad.stick_step(tilt, delta) * Vector2(_scale_px, _scale_y)
	if step == Vector2.ZERO:
		return
	_pad_nav = false
	if not _pad_active:
		_pad_pos = get_viewport().get_mouse_position()
		_mouse_seen = _pad_pos
		_pad_active = true
	var b := Vector2(base_size()) * Vector2(_scale_px, _scale_y)
	_pad_pos += step
	_pad_pos.x = clampf(_pad_pos.x, _origin.x, _origin.x + b.x - 1.0)
	_pad_pos.y = clampf(_pad_pos.y, _origin.y, _origin.y + b.y - 1.0)
	rt.host.user_events += 1

## What the controller reports, for the F1 info text (when the cursor misbehaves this says why).
func _pad_debug() -> String:
	var ids := Input.get_connected_joypads()
	if ids.is_empty():
		return "pad: none connected"
	var id := _pad_id()
	var ax := []
	for a in 6:
		ax.append("%d:%+.2f" % [a, Input.get_joy_axis(id, a)])
	return "pad: %s (%s) using right stick axes 2,3 | %s | cursor %s" % [Input.get_joy_name(id), "known" if Input.is_joy_known(id) else "UNKNOWN mapping", " ".join(ax), "controller" if _pad_active else "mouse"]

func _pad_mouse(button: int, pressed: bool, dbl: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	ev.pressed = pressed
	ev.double_click = dbl and pressed
	ev.position = _ptr()
	ev.global_position = ev.position
	Input.parse_input_event(ev)

func _pad_key(keycode: int) -> void:
	var k := InputEventKey.new()
	k.keycode = keycode
	k.pressed = true
	_menu_input(k)

func _pad_button(e: InputEventJoypadButton) -> void:
	if not pad.using_controller():
		return
	var act := TinselGamepad.action_for_button(e.button_index)
	var in_menu := menu.is_open()
	match act:
		"pause":
			if e.pressed:
				if in_menu:
					menu.close()
				else:
					_open_menu()
		"skip":
			if e.pressed:
				if in_menu:
					_pad_key(KEY_ESCAPE)
				else:
					_pad_skip()
		"up", "down", "left", "right_dpad":
			if e.pressed and in_menu:
				_pad_nav = true
				_pad_key({"up": KEY_UP, "down": KEY_DOWN, "left": KEY_LEFT, "right_dpad": KEY_RIGHT}[act])
		"click":
			if in_menu and _pad_nav:
				if e.pressed:
					_pad_key(KEY_ENTER)
			else:
				_pad_mouse(MOUSE_BUTTON_LEFT, e.pressed, false)
		"double":
			_pad_mouse(MOUSE_BUTTON_LEFT, e.pressed, true)
		"right":
			_pad_mouse(MOUSE_BUTTON_RIGHT, e.pressed, false)

## Any key but a modifier on its own, a function key (debug), End, or a Ctrl / Cmd shortcut.
func _opens_title_menu(e: InputEventKey) -> bool:
	if e.ctrl_pressed or e.meta_pressed or e.keycode == KEY_END:
		return false
	if e.keycode >= KEY_F1 and e.keycode <= KEY_F12:
		return false
	return not [KEY_SHIFT, KEY_CTRL, KEY_ALT, KEY_META, KEY_CAPSLOCK].has(e.keycode)

## B: end the cutscene or conversation that can be skipped, or cut the line being spoken short; otherwise nothing.
func _pad_skip() -> void:
	if _on_title():
		_open_menu() # any button on the title opens the menu
		return
	var h := rt.host
	if h.escapable_running():
		h.press_escape()
	elif not h.input_on():
		rt.pointer_click(TinselInteraction.Click.LEFT)
	h.key_events += 1
	h.user_events += 1

func _menu_input(e: InputEvent) -> void:
	var mp := Vector2i(_scene_mouse().floor())
	if e is InputEventKey and e.pressed:
		menu.key(e.keycode, e.shift_pressed)
		if e.unicode > 0:
			menu.typed(e.unicode)
	elif e is InputEventMouseButton and e.pressed and (e.button_index == MOUSE_BUTTON_WHEEL_UP or e.button_index == MOUSE_BUTTON_WHEEL_DOWN):
		menu.wheel(-1 if e.button_index == MOUSE_BUTTON_WHEEL_UP else 1)
	elif e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			menu.press(mp)
		else:
			menu.release()
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_RIGHT:
		menu.key(KEY_ESCAPE)
	match menu.take_action():
		"quit":
			_begin_quit()
		"restart":
			if _on_title():
				rt.host.key_events += 1 # addition 20: the title was waiting for this; it goes on to the opening
				rt.host.user_events += 1
			else:
				start_game = true # INITGAME: the real start of the game, from DW.SCN
				TinselHints.reset() # addition 4: a new game has asked for no hints yet
				_restart()
		"save":
			_save_note = TinselQuickSave.save(session, menu.action_id, menu.action_desc)
			_save_note_left = 4.0
			if _save_note.begins_with("saved"):
				icon.show()
				_toast("Save Successful")
		"load":
			_quick_load(menu.action_id)
	get_viewport().set_input_as_handled()

## Addition 13: Rincewind says a random goodbye line, then the game quits. Without the addition (or without a lead actor) it quits at once.
func _begin_quit() -> void:
	if rt == null or not TinselAdditions.on(TinselAdditions.GOODBYE_QUIT):
		get_tree().quit()
		return
	TinselAdditions.pick_goodbye()
	paused = false
	_goodbye_ctx = rt.spawn_context(TinselAdditions.GOODBYE_SCRIPT, "goodbye", 0)
	_goodbye_left = 15.0 # never wait more than this
	if _goodbye_ctx == null:
		get_tree().quit()

func _compose() -> void:
	img.fill(Color.BLACK)
	var credits: TinselCredits = session.credits if session != null else null
	if credits != null and credits.active and credits.blank: # addition 14: the lettering on black
		credits.compose(img)
		tex.update(img)
		return
	var sc: Vector2i = rt.host.scroll
	var top_box_done := false
	for o in rt.host.draw_list():
		if o.screen_fixed and rt.host.top_window and not top_box_done:
			top_box_done = true
			rt.inventory_ui.draw_top_window(img)
		for p in o.player.pieces():
			var src: Image = p.image
			img.blend_rect(src, Rect2i(Vector2i.ZERO, src.get_size()), p.top_left - (Vector2i.ZERO if o.screen_fixed else sc))
	# the held item follows the real pointer (not the scene-space cursor, which lags a scroll step behind and made it flicker)
	var cur := Vector2i(_scene_mouse().floor())
	rt.inventory_ui.compose(img, cur if (rt.host.control_on and not (menu.is_open() and TinselFixes.on(TinselFixes.PAUSE_PLAIN_CURSOR))) else Vector2i(-1000, -1000))
	for p in rt.host.overlay_pieces():
		img.blend_rect(p["image"], Rect2i(Vector2i.ZERO, p["image"].get_size()), p["top_left"] - sc)
	menu.compose(img, rt.inventory_ui)
	icon.compose(img)
	if cursor != null and _cursor_visible() and rt.inventory_ui.cursor_reel(cur) < 0:
		cursor.compose(img, cur)
	if credits != null and credits.active:
		credits.compose(img) # addition 14: the credit over the scene
	tex.update(img)
	_update_backdrop()
	var h := rt.host
	var lead := h.movers.get_mover(TinselMoverSystem.LEAD_ACTOR)
	var pt := h.printed_tag
	var tag_txt := "" if pt.is_empty() else "  tag: poly %d text #%d" % [pt.get("poly", -1), h.tag_text_id(pt.get("poly", -1))]
	var fade_text := "fade %s hold %d" % [["off", "fast", "medium"][fade_mode], fade_hold]
	label.text = fade_text + " | " + "%s entrance %d | tick %d%s | scroll %d,%d | control %s | lead %s | held %d%s\n%s" % [
		scene_name, entrance, rt.scheduler.tick_count, " (paused)" if paused else "", sc.x, sc.y,
		"on" if h.control_on else "off",
		"(%d,%d)" % [lead.obj_x, lead.obj_y] if lead != null and lead.active else "-",
		h.held_object, tag_txt,
		"left walk/WALKTO  right LOOK  double-click ACTION  1-9 entrance  Space pause  F2 polygons  H swear-egg spots  F4 debug: all items  F12 item id to Luggage  F5 globals panel  Ctrl+S/L quick save/load (Esc menu has Save/Load)  End jump to ENDGAME (then the credits)  F10 scene hopper (again = back, F11 original/corrected targets)  F8 fades (off/fast/medium, Shift = pause)  Esc menu/options (wheel/arrows scroll, drag the label)\nmusic: %s%s\nmt32: %s" % [audio.drivers()[audio.current_driver()], "" if audio.sf_synth != null else "  (no SoundFont loaded)", audio.mt32_status["message"]]]
	label.text += "\nF10 hopper: " + hopper_note
	label.text += "\nwindow %s  picture x%.3f at %s  mouse (window px) %s -> picture px %s" % [get_viewport().get_visible_rect().size, _scale_px, _origin, _ptr(), _mouse_px().floor()]
	if pad.using_controller():
		label.text += "\n" + _pad_debug()
	if show_egg_hint:
		var pp := _scene_mouse()
		label.text += "\nH egg hint: pointer at scene (%d, %d)" % [int(pp.x) + sc.x, int(pp.y) + sc.y]
	label.visible = show_info

func _draw_globals_panel() -> void:
	var pn := _panel()
	var font := ThemeDB.fallback_font
	var x0 := 330.0
	var w := size_w() - x0
	draw_rect(Rect2(x0, 0, w, 470), Color(0, 0, 0.08, 0.88))
	var rows := pn.rows()
	var sel := pn.selected_global()
	var title := "GLOBALS  [%s]  filter: %s%s   %s%s" % ["values" if pn.view == TinselGlobalsPanel.View.VALUES else "write log", pn.filter, "_", "(non-zero only)  " if pn.only_nonzero else "", "notes: %d" % global_notes.description.size()]
	draw_string(font, Vector2(x0 + 6, 14), title, HORIZONTAL_ALIGNMENT_LEFT, w - 12, 12, Color.WHITE)
	draw_string(font, Vector2(x0 + 6, 28), "type=filter  Up/Down  Left/Right=+-1 (Shift 10)  Enter=set value  Tab=view  F6=non-zero  F7=save log  F5/Esc=close", HORIZONTAL_ALIGNMENT_LEFT, w - 12, 10, Color(0.7, 0.8, 1))
	if pn.editing:
		draw_string(font, Vector2(x0 + 6, 42), "set g%d to: %s_" % [sel, pn.edit_text], HORIZONTAL_ALIGNMENT_LEFT, w - 12, 12, Color.YELLOW)
	elif _panel_note != "":
		draw_string(font, Vector2(x0 + 6, 42), _panel_note, HORIZONTAL_ALIGNMENT_LEFT, w - 12, 10, Color.GREEN)
	var visible := 28
	var first := clampi(pn.selected - visible / 2, 0, maxi(0, rows.size() - visible))
	for i in range(first, mini(rows.size(), first + visible)):
		var r: Dictionary = rows[i]
		var y := 58.0 + (i - first) * 15.0
		if i == pn.selected:
			draw_rect(Rect2(x0 + 2, y - 11, w - 4, 14), Color(0.2, 0.3, 0.6, 0.9))
		var line: String
		if pn.view == TinselGlobalsPanel.View.VALUES:
			line = "g%-3d = %-5d %s" % [r["n"], r["value"], r["text"]]
		else:
			line = r["text"]
		draw_string(font, Vector2(x0 + 6, y), line, HORIZONTAL_ALIGNMENT_LEFT, w - 12, 11, Color.WHITE if r.get("value", 1) != 0 else Color(0.6, 0.6, 0.7))

## Addition 8 helper: yellow numbered boxes around the five swear-egg spots (they are only a couple of pixels wide, so the box is
## drawn larger than the spot); the one to use next is filled in. The spot itself is the small cross in the middle.
func _draw_egg_hint() -> void:
	if rt.info.name.to_upper() != "FINALE.SCN" or not TinselAdditions.on(TinselAdditions.SWEAR_EGG):
		return
	var ids: Array = TinselAdditions.SWEAR_STEPS.duplicate()
	ids.append(TinselAdditions.SWEAR_FINAL)
	var nxt := TinselAdditions.swear_next_step()
	var f := ThemeDB.fallback_font
	for n in ids.size():
		for p in rt.info.polygons:
			if p.type != TinselSceneTables.TYPE_TAG or p.id != ids[n]:
				continue
			var c := (Vector2(p.cx[0] + p.cx[2], p.cy[0] + p.cy[2]) * 0.5 - Vector2(rt.host.scroll)) * SCALE
			var r := Rect2(c - Vector2(9, 9), Vector2(18, 18))
			if n == nxt:
				draw_rect(r, Color(1, 1, 0, 0.35), true)
			draw_rect(r, Color.YELLOW, false, 2.0)
			draw_line(c - Vector2(3, 0), c + Vector2(3, 0), Color.YELLOW, 1.0)
			draw_line(c - Vector2(0, 3), c + Vector2(0, 3), Color.YELLOW, 1.0)
			draw_string(f, r.position + Vector2(1, -3), "%d%s" % [n + 1, " LOOK" if n == ids.size() - 1 else ""], HORIZONTAL_ALIGNMENT_LEFT, 80, 12, Color.YELLOW)

func size_w() -> float:
	return float(base_size().x)

func _draw() -> void:
	if tex == null:
		return
	var b := session.brightness if session != null else 1.0
	draw_texture_rect(tex, Rect2(Vector2.ZERO, Vector2(320, 200) * SCALE), false, Color(b, b, b, 1.0))
	if show_polys and rt != null:
		for p in rt.info.polygons:
			var col := Color.GREEN if p.type == TinselSceneTables.TYPE_PATH or p.type == TinselSceneTables.TYPE_NPATH else (Color.YELLOW if p.type == TinselSceneTables.TYPE_TAG else (Color.RED if p.type == TinselSceneTables.TYPE_EXIT else Color(0.5, 0.5, 1)))
			var pts := PackedVector2Array()
			for i in 4:
				pts.append((Vector2(p.cx[i], p.cy[i]) - Vector2(rt.host.scroll)) * SCALE)
			pts.append(pts[0])
			draw_polyline(pts, col, 1.0)
	if show_egg_hint and rt != null:
		_draw_egg_hint()
	if show_globals and rt != null:
		_draw_globals_panel()
	if give_typing:
		var gf := ThemeDB.fallback_font
		draw_rect(Rect2(0, 0, 640, 18), Color(0, 0, 0, 0.8))
		draw_string(gf, Vector2(6, 13), "Item id for the Luggage: %s_   (Enter = give, Esc = cancel)" % give_text, HORIZONTAL_ALIGNMENT_LEFT, 628, 12, Color.YELLOW)
	elif _toast_left > 0.0 and _toast_tex != null:
		draw_texture(_toast_tex, Vector2(8, 6), Color(1, 1, 1, minf(1.0, _toast_left * 2.0)))
	elif _save_note_left > 0.0:
		var nf := ThemeDB.fallback_font
		draw_rect(Rect2(0, 0, 640, 18), Color(0, 0, 0, 0.7))
		draw_string(nf, Vector2(6, 13), _save_note, HORIZONTAL_ALIGNMENT_LEFT, 628, 12, Color(0.6, 1, 0.6))
	# stand-in cursor, used only when the original one (DECCURSOR) is off or missing
	if cursor != null:
		return
	var m := _mouse_px()
	if rt != null and not rt.host.control_on:
		return # no pointer (and no held item) while a scene plays without the player
	var plain := menu != null and menu.is_open() and TinselFixes.on(TinselFixes.PAUSE_PLAIN_CURSOR)
	if rt != null and rt.host.held_object > 0 and not plain:
		return # the held item is drawn at the cursor instead
	if rt != null and rt.inventory_ui.cursor_reel(Vector2i((m / SCALE).floor())) >= 0:
		return # a resize arrow is drawn into the picture instead
	var c := Color.WHITE if rt == null or rt.interaction.pointed < 0 else Color.YELLOW
	draw_line(m - Vector2(8, 0), m + Vector2(8, 0), c, 2)
	draw_line(m - Vector2(0, 8), m + Vector2(0, 8), c, 2)


## --soundfont=<file>, else the first .sf2 in the data folder, next to the exe, or in a SoundFonts folder.
var sf_dirs: Array = []
var data_dir := ""
## Folders searched for MT32_CONTROL.ROM / MT32_PCM.ROM (the user's own files; never shipped).
func _rom_dirs() -> Array:
	var base := OS.get_executable_path().get_base_dir()
	var res := ProjectSettings.globalize_path("res://")
	var out: Array = []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--mt32-roms="):
			out.append(a.substr(12))
	for d in [data_dir, data_dir.get_base_dir(), data_dir.path_join("ROMs"), base, base.path_join("ROMs"), res.path_join("data"), res.path_join("data/ROMs"), res.path_join("ROMs")]:
		out.append(d)
	for d in _launcher_extra_dirs():
		out.append(d)
	return out

## Under RecompLauncher the player's own extras (MT-32 ROMs, SoundFonts) go in the game's data folder, with the game files elsewhere.
func _launcher_extra_dirs() -> Array:
	var data := TinselPaths.launcher_data()
	if data == "":
		return []
	return [data, data.path_join("ROMs"), data.path_join("SoundFonts")]

func _soundfont_candidates() -> Array:
	var out: Array = []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--soundfont="):
			out.append(a.substr(12))
	var dirs: Array = [data_dir, data_dir.get_base_dir(), data_dir.path_join("SoundFonts"), ProjectSettings.globalize_path("res://data"), OS.get_executable_path().get_base_dir(), OS.get_executable_path().get_base_dir() + "/SoundFonts", ProjectSettings.globalize_path("res://"), ProjectSettings.globalize_path("res://") + "SoundFonts"]
	dirs.append_array(_launcher_extra_dirs())
	sf_dirs = dirs
	for d in dirs:
		if not DirAccess.dir_exists_absolute(d):
			continue # optional folders (SoundFonts, ...) usually don't exist
		for f in DirAccess.get_files_at(d):
			if f.to_lower().ends_with(".sf2"):
				out.append(d.path_join(f))
	return out

func _exit_tree() -> void:
	achievements.shutdown()
