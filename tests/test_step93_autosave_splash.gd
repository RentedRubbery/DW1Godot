extends SceneTree
## Addition 23: autosave, the white Luggage icon, the splash before the title, the Autosave menu row.
var fails := 0
var checks := 0
func ck(c: bool, m: String) -> void:
	checks += 1
	if not c:
		fails += 1
		print("FAIL ", m)

## Move `s` to scene `name` the way a script does (a scene request), tick up to 900 times and return the tick the autosave was written, or -1.
func _go(s: TinselSession, au: TinselAutosave, rm: TinselResourceManager, name: String) -> int:
	s.runtime.host.scene_request = {"scene": TinselHandleTable.make_handle(rm.handles.find_by_name(name), 0), "entrance": 1, "transition": 0}
	for t in 900:
		s.tick()
		if au.update(s):
			return t
	return -1

## Like _go, but the autosave is one arrival short of its turn, so the arrival in `name` is the one that saves (when it can be saved in).
func _go_due(s: TinselSession, au: TinselAutosave, rm: TinselResourceManager, name: String) -> int:
	au._arrivals = TinselAutosave.EVERY - 1
	return _go(s, au, rm, name)

var settings_for_names := TinselAudioSettings.new()

func _initialize() -> void:
	var base := ProjectSettings.globalize_path("user://t93")
	OS.execute("rm", ["-rf", base])
	TinselPaths.root_override = base + "/data"
	TinselPaths.reset()
	var data := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--data="): data = a.substr(7)
	if data == "": data = "data/DISCWLD"
	var rm := TinselResourceManager.new()
	if not rm.initialize(data):
		print("no data"); quit(2); return

	# --- the icon
	var icon := TinselSaveIcon.new()
	ck(icon.load_frames(rm), "the Luggage's walking film loads")
	ck(icon.frames.size() == 6, "six frames: %d" % icon.frames.size())
	var sz := icon.size()
	ck(sz.x > 10 and sz.y > 10 and sz.y < 60, "icon size %s" % [sz])
	var all_white := true
	var whites := 0
	var any_visible := false
	var same_size := true
	var secs_ok := true
	for f in icon.frames:
		var im: Image = f["image"]
		same_size = same_size and im.get_size() == sz
		secs_ok = secs_ok and float(f["seconds"]) > 0.0
		for y in im.get_height():
			for x in im.get_width():
				var c := im.get_pixel(x, y)
				if c.a > 0.0:
					any_visible = true
					if c == Color.WHITE: whites += 1
					else: all_white = all_white and c.r == 0.0 and absf(c.a - TinselSaveIcon.SHADOW.a) < 0.01 # the rest is the soft shadow
	ck(all_white and any_visible and whites > 100, "white shape with a dark shadow and nothing else (%d white pixels)" % whites)
	ck(same_size and secs_ok and icon.cycle_seconds() > 0.2 and icon.cycle_seconds() < 3.0, "same size, timed frames, one walk cycle %.2fs" % icon.cycle_seconds())
	ck(icon.frame_at(0.0) == icon.frames[0]["image"], "starts on the first frame")
	ck(icon.frame_at(icon.cycle_seconds() + 0.001) == icon.frames[0]["image"], "and loops")
	var pic := Image.create(320, 200, false, Image.FORMAT_RGBA8)
	pic.fill(Color.BLACK)
	icon.compose(pic)
	ck(pic.get_pixel(5, 5) == Color.BLACK and not icon.is_showing(), "nothing drawn until it is shown")
	icon.show()
	icon.compose(pic)
	ck(pic.get_pixel(8, 190) == Color.BLACK and pic.get_pixel(15, 185) == Color.BLACK, "the first instant is fully faded out")
	icon.tick(0.3)
	icon.compose(pic)
	var lit := 0
	var bad := false
	for y in 200:
		for x in 320:
			if pic.get_pixel(x, y) != Color.BLACK:
				lit += 1
				if x >= 6 + sz.x or y < 200 - 6 - sz.y or y >= 200 - 6: bad = true
	ck(lit > 50 and not bad, "drawn in the bottom left corner only (%d pixels)" % lit)
	icon.tick(0.7)
	ck(icon.is_showing(), "still showing after 1 s")
	icon.tick(2.0)
	ck(not icon.is_showing(), "gone after 2.5 s")
	var gone := Image.create(320, 200, false, Image.FORMAT_RGBA8)
	gone.fill(Color.BLACK)
	icon.compose(gone)
	ck(gone.get_pixel(10, 190) == Color.BLACK, "and draws nothing then")
	var broken := TinselSaveIcon.new()
	ck(not broken.load_frames(null) and broken.frames.is_empty() and not broken.is_showing(), "no files: no icon and no crash")

	# --- autosave
	var gs := TinselGameSettings.new()
	var au := TinselAutosave.new()
	au.settings = gs
	var s := TinselSession.new()
	s.start(rm, rm.handles.find_by_name("STREET.SCN"), 1)
	var first := false
	for t in 300:
		s.tick()
		first = first or au.update(s)
	ck(not first and TinselQuickSave.list().is_empty(), "the first scene of a session (a loaded game) is not autosaved")
	var wrote := _go_due(s, au, rm, "PARK.SCN")
	ck(wrote >= TinselAutosave.SETTLE_TICKS, "arriving in PARK: autosaved after the settle time (tick %d)" % wrote)
	ck(FileAccess.file_exists(TinselQuickSave.slot_path(TinselQuickSave.AUTOSAVE)), "autosave.json is in data/save")
	ck(not FileAccess.file_exists(TinselQuickSave.slot_path(TinselQuickSave.AUTOSAVE) + ".tmp"), "no leftover .tmp")
	var l := TinselQuickSave.list()
	ck(l.size() == 1 and l[0]["id"] == "autosave" and l[0]["desc"] == "Autosave: The Park", "listed as Autosave: The Park: %s" % [l])
	ck(TinselQuickSave.list(false).is_empty(), "the Save page's list leaves it out")
	var again := false
	for t in 300:
		s.tick()
		again = again or au.update(s)
	ck(not again and au.saved_count == 1, "one save per arrival")
	var d := TinselQuickSave.read(TinselQuickSave.AUTOSAVE)
	var fresh := TinselSession.new()
	ck(not d.is_empty() and TinselQuickSave.restore(fresh, rm, d) == "", "the autosave loads")
	var au_load := TinselAutosave.new()
	au_load.settings = gs
	var loaded_saved := false
	for t in 300:
		fresh.tick()
		loaded_saved = loaded_saved or au_load.update(fresh)
	ck(not loaded_saved, "loading a game does not autosave over it")
	var man := TinselQuickSave.save(s, "save_001", "My save")
	ck(man.begins_with("saved"), "manual save: " + man)
	var before := FileAccess.get_file_as_string(TinselQuickSave.slot_path("save_001"))
	var w2 := _go_due(s, au, rm, "SQUARE.SCN")
	ck(w2 >= 0 and TinselQuickSave.list().size() == 2, "SQUARE: the same slot is written again, the manual save stays (%d files)" % TinselQuickSave.list().size())
	ck(FileAccess.get_file_as_string(TinselQuickSave.slot_path("save_001")) == before, "the manual save is byte for byte the same")
	ck(TinselQuickSave.list(true).filter(func(e): return e["id"] == "autosave")[0]["desc"] == "Autosave: Square", "the autosave now says Square")
	# scenes that are never saved
	var skipped_all := true
	for n in ["TITLE", "DW", "PSYGNOSI", "TWG", "PERFECT1", "CREDITS", "ENDGAME", "PUB", "LIGHTNIN", "CLEAVAGE", "GODS", "INTROARC", "INTROHID", "INTROSHA", "INTROUNI", "CUTALLEY", "CUTBAR", "CUTTOILE", "DEATHDUN", "DEATHTHI", "pub.scn", "Gods.SCN"]:
		skipped_all = skipped_all and TinselAutosave.skips(n)
	ck(skipped_all, "PUB, LIGHTNIN, CLEAVAGE, GODS, INTRO*, CUT*, DEATH* and the front end are skipped")
	var kept_all := true
	for n in ["BAR", "STREET", "ALLEY", "ANKHMAP", "PASTBAR", "SQUARE", "RINCEROO", "PARK"]:
		kept_all = kept_all and not TinselAutosave.skips(n)
	ck(kept_all, "ordinary scenes are not skipped")
	var w_pub := _go_due(s, au, rm, "PUB.SCN")
	ck(w_pub < 0, "arriving in PUB writes nothing")
	var w_cut := _go_due(s, au, rm, "CUTALLEY.SCN")
	ck(w_cut < 0, "going into a cutscene writes nothing")
	ck(TinselQuickSave.list(true).filter(func(e): return e["id"] == "autosave")[0]["desc"] == "Autosave: Square", "so the autosave still says Square")
	var w_back := _go_due(s, au, rm, "ALLEY.SCN")
	ck(w_back >= 0, "coming back into a gameplay scene after the cutscene is saved")
	# every third arrival, and the start of each act
	var ar := TinselAutosave.new()
	ar.settings = gs
	var sr := TinselSession.new()
	sr.start(rm, rm.handles.find_by_name("STREET.SCN"), 1)
	for t in 5: sr.tick(); ar.update(sr)
	var results: Array = []
	for n in ["PARK.SCN", "SQUARE.SCN", "ALLEY.SCN", "BAR.SCN", "PUB.SCN", "STREET.SCN", "PARK.SCN"]:
		results.append(_go(sr, ar, rm, n) >= 0)
	ck(results == [false, false, true, false, false, false, true], "saves on every 3rd saveable arrival, PUB not counted: %s" % [results])
	var act_r: Array = []
	for n in ["PARK.SCN", "ACT2.SCN"]: # one arrival since the last save, then an act card (whose script goes on to the map: the act's first scene)
		act_r.append(_go(sr, ar, rm, n) >= 0)
	ck(act_r == [false, true], "the first scene after an act's title card is saved, whatever the count: %s" % [act_r])
	var after: Array = []
	for n in ["SQUARE.SCN", "PARK.SCN", "BAR.SCN"]:
		after.append(_go(sr, ar, rm, n) >= 0)
	ck(after == [false, false, true], "and then the count starts again: %s" % [after])
	# switched off
	gs.autosave = false
	var au2 := TinselAutosave.new()
	au2.settings = gs
	var s3 := TinselSession.new()
	s3.start(rm, rm.handles.find_by_name("SQUARE.SCN"), 1)
	var none := true
	for t in 5: s3.tick(); none = none and not au2.update(s3)
	ck(_go_due(s3, au2, rm, "PARK.SCN") < 0 and none and au2.saved_count == 0, "switched off: nothing is written")
	gs.autosave = true
	# place names
	ck(TinselSceneNames.display("STREET.SCN") == "Street" and TinselSceneNames.display("pastbar") == "The Drum (Past)" and TinselSceneNames.display("NOSUCH") == "NOSUCH", "place names: the table, and the file name when there is no entry")
	ck(TinselSceneNames.NAMES.size() == 74, "74 places have names: %d" % TinselSceneNames.NAMES.size())
	var lonely := true
	for k in TinselSceneNames.NAMES:
		lonely = lonely and not TinselAutosave.skips(k)
	ck(lonely, "no named place is also on the skip list")
	var skipped_xxx := true
	for n in ["ACT1", "ALTAR", "BOOK", "CLAWS2", "CLIMAX", "MONK2B", "OBJECTS", "PASTPUB", "SUNSET", "TURTLE2"]:
		skipped_xxx = skipped_xxx and TinselAutosave.skips(n)
	ck(skipped_xxx, "the scenes marked XXX are skipped")
	# the Load list: every name fits its row, or is shortened to fit
	var host_s := TinselSession.new()
	host_s.start(rm, rm.handles.find_by_name("STREET.SCN"), 1)
	var lm := TinselPauseMenu.new(settings_for_names)
	lm.open(host_s.runtime.host)
	var fit_ok := true
	for k in TinselSceneNames.NAMES:
		var im: Image = lm._fit_row("Autosave: " + TinselSceneNames.NAMES[k], TinselPauseMenu.TEXT_COL)
		fit_ok = fit_ok and im != null and im.get_width() <= TinselPauseMenu.SL_ROW_W - 2 * TinselPauseMenu.SL_TEXT_X
	ck(fit_ok, "every autosave line fits the Load list row")
	var plain: Image = lm._fit_row("Autosave: Street", TinselPauseMenu.TEXT_COL)
	var same: Image = lm._text_img("Autosave: Street")
	ck(plain.get_data() == same.get_data(), "a line that fits is left alone")
	var autoshort: Image = lm._fit_row("Autosave: Lady Ramkin's Dragon Cage", TinselPauseMenu.TEXT_COL)
	var autoexpect: Image = lm._text_img("Auto: Lady Ramkin's Dragon Cage")
	ck(autoshort.get_data() == autoexpect.get_data(), "a slightly long one becomes Auto: ...")

	# --- fades
	ck(TinselSaveIcon.fade(0.0, 2.0) == 0.0 and TinselSaveIcon.fade(5.0, 5.0) == 1.0 and TinselSaveIcon.fade(1.0, 0.0) == 0.0, "icon fade: in, full, out")
	ck(absf(TinselSaveIcon.fade(0.15, 2.0) - 0.5) < 0.01 and absf(TinselSaveIcon.fade(2.0, 0.15) - 0.5) < 0.01, "half way through each fade")
	var fi := TinselSaveIcon.faded(icon.frames[0]["image"], 0.5)
	var solid := 0
	var half := 0
	for y in fi.get_height():
		for x in fi.get_width():
			var c := fi.get_pixel(x, y)
			if c == Color.WHITE: solid += 1
			elif c.a > 0.0 and c.r == 1.0 and absf(c.a - 0.5) < 0.01: half += 1
	ck(solid == 0 and half > 100, "a half-faded icon has no solid white pixels (%d half)" % half)
	ck(TinselSplash.brightness(0.0, 5.4) == 0.0 and TinselSplash.brightness(3.0, 5.4) == 1.0 and TinselSplash.brightness(6.0, 5.4) == 0.0, "splash: black, full, black")
	ck(TinselSplash.brightness(2.0, 1.5) < 1.0 and TinselSplash.brightness(2.1, 1.5) == 0.0, "skipped: it starts to fade out at once")

	# --- settings file
	var cfg := base + "/g.cfg"
	gs.autosave = false
	gs.save(cfg)
	var g2 := TinselGameSettings.new()
	g2.load_saved(cfg)
	ck(not g2.autosave, "the autosave switch is remembered")
	gs.autosave = true

	# --- the menu row
	var settings := TinselAudioSettings.new()
	var m := TinselPauseMenu.new(settings)
	m.page = TinselPauseMenu.Page.SUBTITLES
	ck(m.elements().size() == 1, "no settings given: only the subtitles switch")
	m.game = gs
	var els := m.elements()
	ck(els.size() == 2 and els[1]["id"] == "autosave" and els[1]["text"] == "Autosave: On", "Subtitles page has an Autosave row")
	var wr := m.window_rect()
	ck(els[1]["rect"].end.y <= wr.end.y - 23 and els[1]["rect"].position.y >= els[0]["rect"].end.y, "the row fits in the window")
	m.activate(1)
	ck(not gs.autosave and m.elements()[1]["text"] == "Autosave: Off", "clicking switches it off")
	m.adjust(1, 1)
	ck(gs.autosave, "and Left/Right switch it back")
	m.selected = 1
	ck(m._page_note().begins_with("Saves when you arrive"), "the line under the window explains it")
	m._go(TinselPauseMenu.Page.LOAD, 0)
	ck(m.entries.size() == 2 and m.entries.any(func(e): return e["id"] == "autosave"), "Load lists the autosave")
	m._go(TinselPauseMenu.Page.SAVE, 0)
	ck(m.entries.size() == 1 and m.entries[0]["id"] == "save_001", "Save does not")

	# --- the splash
	ck(TinselSplash.TEXT == "When you see this icon, the game is saving. Please do not turn off your system while this icon is on screen.", "the splash says what was asked")
	var sp := TinselSplash.build(icon)
	var slot: Rect2i = sp["slot"]
	ck(slot.size.y >= sz.y and Rect2i(0, 0, 320, 200).encloses(slot), "the picture's band is inside the screen: %s" % [slot])
	var f0 := TinselSplash.frame(sp, icon, 0.0)
	var f1 := TinselSplash.frame(sp, icon, icon.frames[0]["seconds"] + 0.01)
	ck(f0.get_size() == Vector2i(320, 200) and f0.get_data() != f1.get_data(), "the splash picture walks")
	ck((sp["image"] as Image).get_data() != f0.get_data(), "and the base image is not changed")
	var lines := TinselStartupNotice.wrap_text(TinselSplash.TEXT)
	ck(lines.size() >= 3 and lines.size() <= 6, "the text wraps into %d lines" % lines.size())
	ck(TinselStartupNotice.render("hello").get_size() == Vector2i(320, 200), "plain notices still render")
	# the hold on the way to TITLE
	var title_fi := rm.handles.find_by_name("TITLE.SCN")
	var req := {"scene": TinselHandleTable.make_handle(title_fi, 0), "entrance": 1, "transition": 0}
	TinselSplash.front_end = false
	TinselSplash.done = false
	var a := TinselSession.new()
	a.start(rm, rm.handles.find_by_name("STREET.SCN"), 1)
	for t in 5: a.tick()
	a.runtime.host.scene_request = req
	for t in 6: a.tick()
	ck(not a.splash_wanted and a.runtime.info.name.to_upper() == "TITLE.SCN", "no front end: straight to the title (%s)" % a.runtime.info.name)
	TinselSplash.front_end = true
	var b := TinselSession.new()
	b.start(rm, rm.handles.find_by_name("STREET.SCN"), 1)
	for t in 5: b.tick()
	b.runtime.host.scene_request = req
	for t in 40: b.tick()
	ck(b.splash_wanted and b.runtime.info.name.to_upper() == "STREET.SCN", "with a front end: held while the splash is shown")
	TinselSplash.done = true
	b.splash_wanted = false
	for t in 12: b.tick()
	ck(b.runtime.info.name.to_upper() == "TITLE.SCN", "released: on to the title (%s)" % b.runtime.info.name)
	var c2 := TinselSession.new()
	c2.start(rm, rm.handles.find_by_name("STREET.SCN"), 1)
	for t in 5: c2.tick()
	c2.runtime.host.scene_request = req
	for t in 12: c2.tick()
	ck(not c2.splash_wanted and c2.runtime.info.name.to_upper() == "TITLE.SCN", "shown once only")
	TinselSplash.front_end = false
	TinselSplash.done = false
	TinselPaths.root_override = ""
	TinselPaths.reset()
	OS.execute("rm", ["-rf", base])
	print("step93: %d checks, %d failed" % [checks, fails])
	quit(1 if fails > 0 else 0)
