extends SceneTree
## S84: the start-up notice (drawn from scratch, no game files), the start-up flow in PlayScene (checking -> found -> PSYGNOSI, or the
## "no game files" message) and the .GRA build of the game opening through the same engine.
## Optional: --gra=<folder of the .GRA build> to test that too.
var fails := 0
var checks := 0
func check(c: bool, msg: String) -> void:
	checks += 1
	if not c:
		fails += 1
		print("FAIL: ", msg)

func _initialize() -> void:
	var gra := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--gra="): gra = a.substr(6)
	# ---- the notice
	var msgs := ["Checking for Discworld game files...", "Discworld files found!", "No Discworld game files found. This recompilation does not supply copyrighted game assets. Please place the Discworld game files in the data folder.", "A different release: the fixes and additions are off."]
	for m in msgs:
		var missing := ""
		for i in m.length():
			if m[i] != " " and m[i] != "\n" and not TinselStartupNotice.GLYPHS.has(m[i]):
				missing += m[i]
		check(missing == "", "every letter of the message has a glyph (missing: '%s'): %s" % [missing, m.left(30)])
	check(TinselStartupNotice.wrap_text(msgs[0]).size() == 1, "'Checking for Discworld game files...' fits on one line")
	var none := TinselStartupNotice.wrap_text(msgs[2])
	var widest := 0
	for l in none: widest = maxi(widest, TinselStartupNotice.text_width(l))
	check(none.size() >= 3 and widest <= TinselStartupNotice.TEXT_W, "the long message wraps inside the box (%d lines, widest %d)" % [none.size(), widest])
	var im := TinselStartupNotice.render(msgs[0])
	check(im.get_size() == Vector2i(320, 200), "a 320x200 picture like the game's")
	var cy := 100
	var found_gold := false
	var found_text := false
	var panel_dark := false
	for x in range(0, 320):
		var c := im.get_pixel(x, cy)
		if c.is_equal_approx(TinselStartupNotice.GOLD): found_gold = true
	for y in range(80, 120):
		for x in range(40, 280):
			if im.get_pixel(x, y).is_equal_approx(TinselStartupNotice.TEXT): found_text = true
	var pc := im.get_pixel(160, 90)
	panel_dark = pc.b < 0.2 and pc.r < 0.05
	check(found_gold, "the golden frame is drawn")
	check(found_text, "the lettering is drawn in the menu's cyan")
	check(panel_dark, "the panel is dark blue")
	var back := Image.create(320, 200, false, Image.FORMAT_RGBA8)
	TinselStartupNotice.draw_backdrop(back)
	var edge := back.get_pixel(2, 2)
	var mid := back.get_pixel(160, 100)
	check(mid.b > edge.b, "the backdrop glows in the middle")
	check(not TinselStartupNotice.render(msgs[2], true).get_data().is_empty(), "the no-files message renders")

	# ---- the real start-up flow: checking, then found, then PSYGNOSI
	var p = load("res://game/play_scene.gd").new()
	root.add_child(p)
	await process_frame
	check(p._boot == p.Boot.CHECKING and p.rt == null, "first the 'Checking' notice is up and the game has not started")
	var t := 0.0
	var saw_found := false
	var saw_splash := false
	while p.rt == null and t < 12.0:
		await create_timer(0.1).timeout
		t += 0.1
		if p._boot == p.Boot.FOUND: saw_found = true
		if p._boot == p.Boot.SPLASH:
			saw_splash = true
			check(p.rt == null, "the game has not started while the saving-icon splash is up")
			if p._splash_t > TinselSplash.SKIPPABLE_AFTER + 0.1:
				p._splash_skip = true # (a key press)
	check(saw_found, "it showed 'Discworld files found!'")
	check(saw_splash, "then the saving-icon splash, before the game starts")
	check(p.rt != null and p.rt.host.scene_label.to_lower() == "psygnosi.scn", "then the game starts in PSYGNOSI.SCN")
	check(t >= p.BOOT_CHECKING_S + p.BOOT_FOUND_S - 0.3, "after about a second and a half (%.1f s)" % t)
	p.queue_free()
	await process_frame

	# ---- no game files at all
	var nodir := ProjectSettings.globalize_path("user://s84_nothing")
	DirAccess.make_dir_recursive_absolute(nodir)
	var p2 = load("res://game/play_scene.gd").new()
	p2._data_arg = "" # (set below through the command line equivalent)
	root.add_child(p2)
	p2.free() # the flow below is driven by hand so the folder can be chosen
	var p3 = load("res://game/play_scene.gd").new()
	p3._data_arg = nodir
	p3._notice_layer = CanvasLayer.new()
	p3.add_child(p3._notice_layer)
	p3._notice_rect = TextureRect.new()
	p3._notice_layer.add_child(p3._notice_rect)
	check(not p3._boot_check(), "an empty folder: nothing found")
	check(p3._boot == p3.Boot.STOPPED, "and the game does not go on")
	check(p3.rt == null, "no game running")
	check(p3.NO_FILES_TEXT.ends_with("Press any button to quit."), "the problem screen says how to leave")
	p3.free()
	DirAccess.remove_absolute(nodir)

	# ---- the .GRA build
	if gra != "" and DirAccess.dir_exists_absolute(gra):
		# the real CD v1 folder has INDEX like any other; a copy of the files with the index under that name stands in for it
		var real := ProjectSettings.globalize_path("user://s84_gra")
		DirAccess.make_dir_recursive_absolute(real)
		for f in DirAccess.get_files_at(gra):
			if f.to_upper() == "INDEX_GRA" and not FileAccess.file_exists(real.path_join("INDEX")):
				OS.execute("ln", ["-s", gra.path_join(f), real.path_join("INDEX")])
			elif f.to_upper() != "INDEX" and not FileAccess.file_exists(real.path_join(f)):
				OS.execute("ln", ["-s", gra.path_join(f), real.path_join(f)])
		gra = real
		var rm := TinselResourceManager.new()
		check(rm.initialize(gra) and rm.handles.gra_named, "the .GRA build opens, and is told apart by the scene names in its INDEX")
		check(rm.handles.find_by_name("DW.SCN") >= 0 and rm.handles.find_by_name("TITLE.SCN") >= 0, "its NAME.GRA scenes answer to NAME.SCN")
		var rep := TinselGameCheck.inspect(rm)
		check(rep.ok(), "complete: " + "; ".join(rep.fatal))
		check(not rep.verified(), "but not the verified release")
		check(rep.gra and rep.unsupported(), "it is recognised as the CD v1 files and turned away")
		check(rep.text().begins_with("Discworld 1 CD v1 Files Found.") and rep.text().ends_with("data folder."), "with the CD v1 message")
		var pg = load("res://game/play_scene.gd").new()
		pg._data_arg = gra
		pg._notice_layer = CanvasLayer.new()
		pg.add_child(pg._notice_layer)
		pg._notice_rect = TextureRect.new()
		pg._notice_layer.add_child(pg._notice_rect)
		check(not pg._boot_check() and pg._boot == pg.Boot.STOPPED, "the game does not start on the CD v1 files")
		var shown := TinselStartupNotice.wrap_text(rep.text())
		var wide := 0
		for l in shown: wide = maxi(wide, TinselStartupNotice.text_width(l))
		check(wide <= TinselStartupNotice.TEXT_W and shown.size() <= 16, "the message fits the box (%d lines)" % shown.size())
		var missing := ""
		for i in rep.text().length():
			var ch := rep.text()[i]
			if ch != " " and ch != "\n" and not TinselStartupNotice.GLYPHS.has(ch): missing += ch
		check(missing == "", "and every character has a glyph: '%s'" % missing)
		TinselStartupNotice.render(rep.text(), true).save_png("/tmp/claude-0/n_gra.png")
		pg.free()
		var s := TinselSession.new()
		check(s.start_game(rm) and s.runtime.host.scene_label.to_lower() == "psygnosi.scn", "it starts in PSYGNOSI")
		var seen := {}
		for i in 500:
			s.tick()
			seen[s.runtime.host.scene_label.to_lower()] = true
		check(seen.has("twg.scn") and seen.has("perfect1.scn") and seen.has("credits.scn"), "and runs on through the logos: %s" % [seen.keys()])
		check(s.errors.is_empty(), "no errors: %s" % [s.errors])
	OS.execute("rm", ["-rf", ProjectSettings.globalize_path("user://s84_gra")])
	print("step84: %d checks, %d failed" % [checks, fails])
	quit(1 if fails > 0 else 0)
