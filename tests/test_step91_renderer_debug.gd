extends SceneTree
## The Sound page's music renderer row (replaces F3) and the developer-tools switch (TinselBuild).
var fails := 0
var checks := 0
func ck(c: bool, m: String) -> void:
	checks += 1
	if not c:
		fails += 1
		print("FAIL ", m)

func _row(m: TinselPauseMenu) -> Dictionary:
	for el in m.elements():
		if el["id"] == "renderer":
			return el
	return {}

func _initialize() -> void:
	var saved_cfg := FileAccess.get_file_as_string(TinselAudioSystem.cfg_path())
	var audio := TinselAudioSystem.new()
	root.add_child(audio)
	var m := TinselPauseMenu.new(audio.settings)
	m.page = TinselPauseMenu.Page.SOUND
	ck(_row(m).is_empty(), "no audio system given: no renderer row")
	m.audio = audio
	var r := _row(m)
	ck(not r.is_empty() and r["kind"] == "choice", "the Sound page has a renderer row")
	ck(r["text"] == "Music: Built-in" and not r["enabled"], "only the built-in synth: the row is greyed: %s" % [r])
	ck(m.window_rect() == Rect2i(20, 16, 279, 179), "Sound window one cell taller: %s" % [m.window_rect()])
	ck(m.elements().size() == 4 and m.elements()[3]["id"] == "renderer", "three sliders then the renderer")
	var wr := m.window_rect()
	ck(Rect2i(wr.position, wr.size).encloses(r["rect"]) and r["rect"].end.y <= wr.end.y - 23, "the row sits inside the window, above the bottom border")
	ck(r["rect"].position.y >= m.elements()[2]["rect"].end.y, "and below the last slider")
	# a second renderer makes the row usable
	audio.sf_synth = TinselSfSynth.new(TinselSoundfont.new())
	r = _row(m)
	ck(r["enabled"] and audio.driver_ids() == ["chiptune", "soundfont"], "with a SoundFont there are two renderers")
	var idx := m.elements().find(r)
	m.activate(idx)
	ck(audio.current_driver_id() == "soundfont" and _row(m)["text"] == "Music: SoundFont", "click: next renderer: %s" % [_row(m)])
	m.adjust(idx, 1)
	ck(audio.current_driver_id() == "chiptune", "next again wraps to the first")
	m.adjust(idx, -1)
	ck(audio.current_driver_id() == "soundfont", "Left goes back")
	m.selected = idx
	ck(m._page_note() == "SoundFont (General MIDI)", "the line under the window gives the full name: " + m._page_note())
	ck(TinselAudioSystem.driver_short("mt32") == "Roland MT-32" and TinselAudioSystem.driver_short("windows_midi") == "Windows GS", "short names")
	# the sliders still work
	m.adjust(0, -1)
	ck(audio.settings.get_percent("music") < 100, "music slider still moves")
	audio.settings.set_percent("music", 100)
	# F3 no longer cycles: the key handler has no F3 branch
	var src := FileAccess.get_file_as_string("res://game/play_scene.gd")
	ck(src.find("KEY_F3") == -1, "play_scene has no F3 handler")
	# --- developer tools switch
	TinselBuild.force = -1
	ck(TinselBuild.debug_tools(), "running from the editor: tools on")
	TinselBuild.force = 0
	ck(not TinselBuild.debug_tools(), "forced off")
	TinselBuild.force = 1
	ck(TinselBuild.debug_tools(), "forced on")
	TinselBuild.force = -1
	ck(TinselBuild.NAME == "DW1Godot" and TinselBuild.VERSION.count(".") == 2, "name and version")
	# every debug key in play_scene is behind the switch
	var guarded := src.find("elif e is InputEventKey and e.pressed and not e.echo and TinselBuild.debug_tools():")
	var plain_m := src.find("e.keycode == KEY_M:")
	ck(guarded > 0 and plain_m > 0 and plain_m < guarded, "M (mute) is before the guarded block; the rest is inside it")
	ck(src.find("var show_info := TinselBuild.debug_tools()") > 0, "the info strip starts off in a release build")
	# restore the user's audio.cfg
	if saved_cfg != "":
		var f := FileAccess.open(TinselAudioSystem.cfg_path(), FileAccess.WRITE)
		f.store_string(saved_cfg)
	else:
		DirAccess.remove_absolute(TinselAudioSystem.cfg_path())
	print("step91: %d checks, %d failed" % [checks, fails])
	quit(1 if fails > 0 else 0)
