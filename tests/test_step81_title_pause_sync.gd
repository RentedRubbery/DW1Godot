extends SceneTree
## S81: the opening goes PSYGNOSI -> TWG -> PERFECT1 -> CREDITS -> TITLE (not the ending credits); TWG waits for its sound; PERFECT1's sound
## is started late enough in itself for the boom to meet the star; the title opens the menu (no Save, no auto-start); voices pause with the menu.
var fails := 0
var checks := 0
func check(c: bool, msg: String) -> void:
	checks += 1
	if not c:
		fails += 1
		print("FAIL: ", msg)

func _chain(rm: TinselResourceManager, tail_on: bool, sync_on: bool, max_ticks: int) -> Dictionary:
	TinselAdditions.off.erase("sound_tail"); TinselAdditions.off.erase("perfect1_sync")
	if not tail_on: TinselAdditions.off["sound_tail"] = true
	if not sync_on: TinselAdditions.off["perfect1_sync"] = true
	var s := TinselSession.new()
	s.start_game(rm)
	var start := {}
	var left_twg_voice := -1.0
	var p1_voice = null
	var last := ""
	var credits_at := -1
	for i in max_ticks:
		var h := s.runtime.host
		var nm := h.scene_label
		if nm != last:
			if last == "twg.scn":
				var left := 0.0
				for v in s.runtime.host.sound.voices: left = maxf(left, v.ticks_left)
			start[nm] = i
			last = nm
		if nm == "twg.scn":
			left_twg_voice = 0.0
			for v in h.sound.voices: left_twg_voice = maxf(left_twg_voice, v.ticks_left)
		if nm == "perfect1.scn" and p1_voice == null and not h.sound.voices.is_empty():
			p1_voice = {"skip_s": h.sound.voices[0].skip_s, "left": h.sound.voices[0].ticks_left}
		if s.credits != null and credits_at < 0: credits_at = i
		s.tick()
	return {"start": start, "twg_left": left_twg_voice, "p1": p1_voice, "credits_at": credits_at, "session": s}

func _initialize() -> void:
	var rm := TinselResourceManager.new()
	var data := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--data="): data = a.substr(7)
	if not rm.initialize(data if data != "" else "data/DISCWLD"):
		print("no data folder"); quit(2); return

	# ---- the credits redirect: only ENDGAME's hand-off starts the new credits
	TinselAdditions.off.erase("credits_sequence")
	check(TinselAdditions.credits_redirect("ENDGAME.SCN") == "start", "ENDGAME starts the credits")
	check(TinselAdditions.credits_redirect("title.scn") == "drop", "the title's idle credits are dropped")
	check(TinselAdditions.credits_redirect("PERFECT1.SCN") == "", "PERFECT1's hand-off to CREDITS.SCN goes through")
	check(TinselAdditions.credits_redirect("PSYGNOSI.SCN") == "", "other scenes go through")

	# ---- the opening, start to title
	var a := _chain(rm, true, true, 700)
	var st: Dictionary = a["start"]
	check(st.has("psygnosi.scn") and st.has("twg.scn") and st.has("perfect1.scn"), "the three logos play")
	check(st.has("credits.scn") and st.has("title.scn"), "PERFECT1 -> CREDITS.SCN -> TITLE.SCN (%s)" % [st.keys()])
	check(a["credits_at"] < 0, "the improved credits are not started by the opening")
	check(a["session"].runtime.host.scene_label == "title.scn" or st.has("title.scn"), "ends on the title")

	# ---- TWG waits for its sound
	var off := _chain(rm, false, false, 400)
	var twg_len_off: int = int(off["start"]["perfect1.scn"]) - int(off["start"]["twg.scn"])
	var twg_len_on: int = int(a["start"]["perfect1.scn"]) - int(a["start"]["twg.scn"])
	print("TWG length: %d ticks original, %d with the tail; sound left at hand-off: %.1f" % [twg_len_off, twg_len_on, a["twg_left"]])
	check(twg_len_on > twg_len_off + 10, "TWG is held for its sound")
	check(twg_len_on <= twg_len_off + TinselAdditions.SOUND_TAIL_MAX + 2, "but not longer than the cap")
	check(a["twg_left"] <= TinselAdditions.SOUND_TAIL_QUIET + 1.0, "TWG's sound is nearly over when it goes (%.1f ticks left)" % a["twg_left"])
	check(off["twg_left"] > 20.0, "without the addition it is cut with ~%.0f ticks to go" % off["twg_left"])

	# ---- PERFECT1's sound starts 13 ticks in
	var v_on = a["p1"]
	var v_off = off["p1"]
	var full := (rm.handles != null)
	check(v_on != null and v_off != null, "PERFECT1 plays its sample")
	if v_on != null and v_off != null:
		check(is_equal_approx(v_off["skip_s"], 0.0), "original: from the top")
		check(absf(v_on["skip_s"] - float(TinselAdditions.PERFECT1_SKIP_TICKS) / 24.0) < 0.001, "addition: skips %d ticks" % TinselAdditions.PERFECT1_SKIP_TICKS)
		check(absf((v_off["left"] - v_on["left"]) - TinselAdditions.PERFECT1_SKIP_TICKS) < 1.5, "and the sample is that much shorter (%.1f vs %.1f)" % [v_on["left"], v_off["left"]])
	check(TinselAdditions.sample_skip_ticks("twg.scn", TinselAdditions.PERFECT1_SAMPLE) == 0, "only PERFECT1 is shifted")
	TinselAdditions.off.erase("sound_tail"); TinselAdditions.off.erase("perfect1_sync")

	# ---- Save is blank on the title, and Start a new game needs no confirmation there
	var s := TinselSession.new()
	s.start(rm, rm.handles.find_by_name("TITLE.SCN"), 1)
	for i in 80: s.tick()
	check(TinselQuickSave.refusal(s) != "", "no saving on the title: " + TinselQuickSave.refusal(s))
	TinselAdditions.off["title_menu"] = true
	check(not TinselAdditions.title_menu_active("TITLE.SCN"), "switch off = the original title")
	TinselAdditions.off.erase("title_menu")
	var menu := TinselPauseMenu.new(TinselAudioSettings.new())
	menu.title_mode = true
	menu.save_reason = TinselQuickSave.refusal(s)
	menu.open(s.runtime.host)
	var save_on := true
	var restart_i := -1
	var els := menu.elements()
	for i in els.size():
		if els[i]["id"] == "save": save_on = els[i]["enabled"]
		if els[i]["id"] == "restart": restart_i = i
	check(not save_on, "the Save row is greyed out on the title")
	menu.selected = restart_i
	menu.key(KEY_ENTER)
	check(menu.take_action() == "restart" and not menu.is_open(), "Start a new game on the title goes straight on")
	var menu2 := TinselPauseMenu.new(TinselAudioSettings.new())
	menu2.open(s.runtime.host)
	menu2.selected = restart_i
	menu2.key(KEY_ENTER)
	check(menu2.is_open() and menu2.take_action() == "", "in the game it still asks first")

	# ---- voices and sound effects pause with the game
	var rt := TinselSceneRuntime.new()
	rt.start(rm, rm.handles.find_by_name("TWG.SCN"), 1)
	var audio := TinselAudioSystem.new()
	root.add_child(audio)
	await process_frame # the players only hold a pause once they are in the tree
	audio.attach(rt.host)
	var voice := rt.host.sound.play(6839, false)
	audio._process(0.0)
	check(voice.player != null, "a sound effect got a player")
	audio.samples_paused = true
	audio._process(0.0)
	check(voice.player.stream_paused, "paused: the effect holds still")
	audio.samples_paused = false
	audio._process(0.0)
	check(not voice.player.stream_paused, "resumed")
	audio.samples_paused = true
	var talk := rt.host.sound.play(6838, true) # a voice (any sample id will do)
	audio._process(0.0)
	check(talk.player != null and talk.player.stream_paused, "a voice that starts while paused waits too")
	audio.samples_paused = false
	audio._process(0.0)
	check(not talk.player.stream_paused, "and speaks once resumed")
	audio.queue_free()

	print("step81: %d checks, %d failed" % [checks, fails])
	quit(1 if fails > 0 else 0)
