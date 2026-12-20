extends SceneTree
## Step 16: pause menu, options sliders, audio settings. Needs --data=<folder>.
var fails := 0
var checks := 0
func check(c: bool, msg: String) -> void:
	checks += 1
	if not c:
		fails += 1
		print("FAIL: ", msg)

func _initialize() -> void:
	TinselFixes.off["click_delay"] = true # these tests check the immediate click paths; test_step23 covers the delay
	TinselFixes.off["waitkey_no_move"] = true
	TinselFixes.off["button_pressed"] = true
	var data := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--data="): data = a.substr(7)
	var rm := TinselResourceManager.new()
	if not rm.initialize(data):
		print("no data"); quit(2); return
	var tmp := "user://test_step16.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp))

	# --- settings store
	var st := TinselAudioSettings.new()
	check(st.music == 100 and st.sfx == 100 and st.speech == 100, "defaults are 100 %")
	var fired := [0]
	st.changed.connect(func(): fired[0] += 1)
	st.set_percent("music", 40, false)
	st.set_percent("music", 40, false)
	check(st.get_percent("music") == 40 and fired[0] == 1, "set fires once, no-op on same value")
	st.set_percent("sfx", 250, false)
	st.set_percent("speech", -5, false)
	check(st.sfx == 100 and st.speech == 0, "clamped to 0..100")
	check(is_equal_approx(st.gain("music"), 0.4), "gain is linear")
	var c := ConfigFile.new()
	c.set_value("audio", "driver", "mt32")
	c.save(tmp)
	st.save(tmp)
	var st2 := TinselAudioSettings.new()
	st2.load_saved(tmp)
	check(st2.music == 40 and st2.sfx == 100 and st2.speech == 0, "volumes round-trip through the file")
	var c2 := ConfigFile.new()
	c2.load(tmp)
	check(c2.get_value("audio", "driver", "") == "mt32", "saving volumes keeps the driver choice")

	# --- audio node applies them
	var audio := TinselAudioSystem.new()
	audio.settings = TinselAudioSettings.new()
	audio.settings.changed.connect(audio.apply_volumes)
	audio.settings.set_percent("music", 50, false)
	check(is_equal_approx(audio.synth.volume, TinselAudioSystem.MUSIC_BASE * 0.5), "music slider scales the synth: %f" % audio.synth.volume)
	audio.set_muted(true)
	check(audio.synth.volume == 0.0, "mute still wins")
	audio.set_muted(false)
	check(audio._sample_db(true) == audio._sample_db(false) and audio._sample_db(false) == 0.0, "speech/sfx at 100 % = 0 dB")
	audio.settings.set_percent("speech", 0, false)
	check(audio._sample_db(true) <= -80.0 and audio._sample_db(false) == 0.0, "speech 0 % is silent, sfx unaffected")
	audio.settings.set_percent("sfx", 50, false)
	check(absf(audio._sample_db(false) - (-6.0206)) < 0.01, "sfx 50 % is -6 dB")

	# --- the game's own menu strings (DECCSTRINGS)
	var s := TinselSession.new()
	check(s.start_game(rm), "game starts from DW.SCN")
	for i in 40:
		s.tick()
	var host := s.runtime.host
	check(host.config_strings.size() == 20, "DECCSTRINGS gave 20 ids: %d" % host.config_strings.size())
	var want := {0: "Load a Game", 2: "Start a new Game", 3: "Sound Control", 5: "Subtitles", 6: "Quit Playing", 7: "Resume Playing", 10: "Restart Game", 11: "Music Volume", 12: "Sound Effects Volume", 13: "Voice Volume", 18: "Display Subtitles", 19: "Quit Game"}
	for k in want:
		check(host.strings.get_bytes(host.config_strings[k]).get_string_from_ascii() == want[k], "config string %d is '%s'" % [k, want[k]])

	# --- menu logic
	var set3 := TinselAudioSettings.new()
	var m := TinselPauseMenu.new(set3)
	check(not m.is_open(), "closed at first")
	m.save_reason = "busy" # step 31: Save is greyed while the game cannot be saved, Load is always open
	m.open(host)
	check(m.page == TinselPauseMenu.Page.MAIN and m.elements().size() == 9, "main page has nine boxes (Display is ours)")
	var wr := m.window_rect()
	check(wr == Rect2i(72, 10, 175, 179), "main window geometry %s" % wr)
	check(m.elements()[0]["rect"] == Rect2i(87, 30, 145, 13) and m.elements()[8]["rect"].position.y == 30 + 8 * 15, "box layout")
	check(m.elements()[0]["enabled"] and not m.elements()[1]["enabled"] and m.elements()[3]["id"] == "display" and m.elements()[5]["enabled"], "load open; save greyed; Display is the fourth box; Game Controls is open")
	check(m.selected == 0, "opens on the first usable box: %d" % m.selected)
	m.selected = 3
	m.key(KEY_UP)
	check(m.selected == 2, "up moves to Restart: %d" % m.selected)
	m.key(KEY_UP)
	check(m.selected == 0, "up skips the greyed Save to Load: %d" % m.selected)
	m.key(KEY_UP)
	check(m.selected == 8, "up wraps to Resume: %d" % m.selected)
	m.key(KEY_DOWN)
	check(m.selected == 0, "down wraps to Load: %d" % m.selected)
	m.key(KEY_DOWN)
	check(m.selected == 2, "down skips the greyed Save: %d" % m.selected)
	m.key(KEY_DOWN)
	m.key(KEY_DOWN)
	m.key(KEY_ENTER)
	check(m.page == TinselPauseMenu.Page.SOUND and m.window_rect() == Rect2i(20, 16, 279, 179), "Sound Control window %s" % m.window_rect())
	var g0: Rect2i = m.elements()[0]["rect"]
	check(g0 == Rect2i(162, 41, 115, 25) and m.elements()[2]["rect"].position.y == 16 + 105, "grooves at y 25 / 65 / 105 (window relative): %s" % g0)
	check(m.knob_x(g0, 0) == g0.position.x + 8 and m.knob_x(g0, 100) == g0.position.x + 89, "ball travels 8..89")
	m.key(KEY_LEFT)
	check(set3.music == 95, "left lowers music 5 %")
	m.key(KEY_LEFT, true)
	check(set3.music == 94, "shift = 1 %")
	m.key(KEY_RIGHT)
	m.key(KEY_RIGHT)
	check(set3.music == 100, "right raises, clamps at 100")
	m.key(KEY_DOWN)
	m.key(KEY_DOWN)
	m.key(KEY_LEFT)
	check(set3.speech == 95 and set3.sfx == 100, "third slider is the voice")
	# mouse: click the groove, drag past both ends
	var g1: Rect2i = m.elements()[1]["rect"]
	m.point(g1.get_center())
	check(m.selected == 1, "hover selects the slider")
	m.press(Vector2i(g1.position.x + 9 + 8 + 40, g1.position.y + 10)) # ball centre at 40 px along the 81
	check(set3.sfx == 49 and m.is_dragging(), "click sets from the ball centre: %d" % set3.sfx)
	m.point(Vector2i(g1.position.x + 300, g1.position.y))
	check(set3.sfx == 100, "dragging past the end clamps to 100")
	m.point(Vector2i(g1.position.x - 80, g1.position.y))
	check(set3.sfx == 0, "dragging before the start clamps to 0")
	m.release()
	m.point(Vector2i(g1.position.x + 60, g1.position.y))
	check(set3.sfx == 0 and not m.is_dragging(), "after release the mouse no longer drags")
	m.key(KEY_ESCAPE)
	check(m.page == TinselPauseMenu.Page.MAIN and m.selected == 4, "Esc returns to the main menu on Sound Control")
	# subtitles
	m.selected = 6
	m.key(KEY_ENTER)
	check(m.page == TinselPauseMenu.Page.SUBTITLES and m.window_rect() == Rect2i(20, 16, 279, 101), "Subtitles window %s" % m.window_rect())
	var sub0: bool = host.subtitles
	m.key(KEY_ENTER)
	check(host.subtitles == not sub0, "Enter flips the toggle")
	m.press(m.elements()[0]["rect"].get_center())
	check(host.subtitles == sub0, "clicking the tick/cross flips it back")
	m.press(Vector2i(5, 5))
	check(m.page == TinselPauseMenu.Page.MAIN, "a click outside the window goes back")
	# restart and quit confirmations
	m.selected = 2
	m.key(KEY_ENTER)
	check(m.page == TinselPauseMenu.Page.RESTART and m.window_rect() == Rect2i(98, 53, 123, 75), "Restart window %s" % m.window_rect())
	check(m.elements()[0]["id"] == "cross" and m.selected == 0, "cross (No) is selected first")
	m.key(KEY_ENTER)
	check(m.page == TinselPauseMenu.Page.MAIN and m.take_action() == "", "cross goes back")
	m.selected = 2
	m.key(KEY_ENTER)
	m.key(KEY_RIGHT)
	m.key(KEY_ENTER)
	check(not m.is_open() and m.take_action() == "restart", "tick restarts")
	m.open(host)
	m.selected = 7
	m.key(KEY_ENTER)
	check(m.page == TinselPauseMenu.Page.QUIT, "Quit Playing asks first")
	m.key(KEY_ESCAPE)
	check(m.page == TinselPauseMenu.Page.MAIN and m.take_action() == "", "Esc cancels the quit")
	m.selected = 7
	m.key(KEY_ENTER)
	m.press(m.elements()[1]["rect"].get_center())
	check(not m.is_open() and m.take_action() == "quit", "clicking the tick quits")
	check(m.take_action() == "", "the action is taken once")
	m.open(host)
	m.selected = 8
	m.key(KEY_ENTER)
	check(not m.is_open(), "Resume Playing closes")
	m.open(host)
	m.key(KEY_ESCAPE)
	check(not m.is_open(), "Esc on the main page resumes")
	m.open(host)
	m.press(Vector2i(300, 190))
	check(not m.is_open(), "clicking outside the main menu resumes")

	# --- drawing: every page fits the screen and draws something
	var ui := s.runtime.inventory_ui
	for pg in [TinselPauseMenu.Page.MAIN, TinselPauseMenu.Page.SOUND, TinselPauseMenu.Page.SUBTITLES, TinselPauseMenu.Page.RESTART, TinselPauseMenu.Page.QUIT, TinselPauseMenu.Page.DISPLAY, TinselPauseMenu.Page.CONTROLS]:
		m.open(host)
		m._go(pg, 0)
		var img := Image.create(320, 200, false, Image.FORMAT_RGBA8)
		img.fill(Color.BLACK)
		var before := img.get_data().duplicate()
		set3.set_percent("music", 70, false)
		set3.set_percent("sfx", 35, false)
		set3.set_percent("speech", 100, false)
		m.compose(img, ui)
		check(img.get_data() != before, "page %d draws" % pg)
		check(Rect2i(0, 0, 320, 200).encloses(m.window_rect()), "page %d fits on screen" % pg)
		for el in m.elements():
			check(m.window_rect().encloses(el["rect"]), "page %d: %s inside its window" % [pg, el["id"]])
		img.save_png("/tmp/claude-0/menu_page%d.png" % pg)
	check(m._piece(TinselPauseMenu.REEL_KNOB) != null and m._piece(TinselPauseMenu.REEL_GROOVE) != null, "ball and groove art load from DECINVW")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp))
	print("step16: %d checks, %d failed" % [checks, fails])
	quit(1 if fails > 0 else 0)
