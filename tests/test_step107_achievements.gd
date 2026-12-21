extends SceneTree
## RecompLauncher achievements: the events the game fires, against the real game data.
var ok := 0
var bad := 0
func ck(c: bool, m: String) -> void:
	if c: ok += 1
	else:
		bad += 1
		print("FAIL: ", m)

func _go(s: TinselSession, a: TinselAchievements, rm: TinselResourceManager, name: String) -> void:
	s.runtime.host.scene_request = {"scene": TinselHandleTable.make_handle(rm.handles.find_by_name(name), 0), "entrance": 1, "transition": 0}
	for t in 900:
		s.tick()
		a.update(s)
		if s.runtime.info.name.to_upper() == name:
			break
	for t in 5:
		s.tick()
		a.update(s)

func _initialize() -> void:
	var base := ProjectSettings.globalize_path("user://t107")
	OS.execute("rm", ["-rf", base])
	TinselPaths.root_override = base + "/data"
	TinselPaths.reset()
	var data := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--data="): data = arg.substr(7)
	if data == "": data = "data/DISCWLD"
	var rm := TinselResourceManager.new()
	if not rm.initialize(data):
		print("no data"); quit(2); return
	var a := TinselAchievements.new()
	a.start() # works with or without the native library
	ck(a.device != null or not ClassDB.class_exists("TinselAchievementsDevice"), "a device exactly when the library exists")
	TinselAchievements.queue(TinselAchievements.E_SWEAR)
	a.update(null)
	ck(a.fired == [TinselAchievements.E_SWEAR], "a queued event is sent: " + str(a.fired))
	a.fire(TinselAchievements.E_SWEAR)
	ck(a.fired.size() == 1, "an event is sent once")

	# acts: the act cards are the arrivals
	a = TinselAchievements.new()
	var s := TinselSession.new()
	s.start(rm, rm.handles.find_by_name("STREET.SCN"), 1)
	for t in 30:
		s.tick(); a.update(s)
	ck(a.fired.is_empty(), "nothing fires on a fresh start: " + str(a.fired))
	_go(s, a, rm, "ACT2.SCN")
	for t in 3000: # the act card's script sets the counter after the card has been shown
		if s.runtime.host.globals[281] == 2: break
		s.tick(); a.update(s)
	ck(s.runtime.host.globals[281] == 2, "the ACT2 script sets global 281 to 2")
	ck(a.fired.has("act1_complete") and not a.fired.has("act2_complete"), "ACT2 card = Act I done: " + str(a.fired))
	for sc in [["ACT3.SCN", 3], ["ACT4.SCN", 4]]:
		_go(s, a, rm, sc[0])
		for t in 3000:
			if s.runtime.host.globals[281] == sc[1]: break
			s.tick(); a.update(s)
	ck(a.fired.has("act2_complete") and a.fired.has("act3_complete"), "ACT3 and ACT4 cards: " + str(a.fired))

	# time rift: LSPACE then SPACE
	a = TinselAchievements.new()
	s = TinselSession.new()
	s.start(rm, rm.handles.find_by_name("STREET.SCN"), 1)
	for t in 30:
		s.tick(); a.update(s)
	_go(s, a, rm, "SPACE.SCN")
	ck(not a.fired.has("time_rift"), "SPACE alone is not the rift")
	_go(s, a, rm, "LSPACE.SCN")
	_go(s, a, rm, "SPACE.SCN")
	ck(a.fired.has("time_rift"), "LSPACE then SPACE = the rift: " + str(a.fired))

	# tower without the mirror
	a = TinselAchievements.new()
	s = TinselSession.new()
	s.start(rm, rm.handles.find_by_name("STREET.SCN"), 1)
	for t in 30:
		s.tick(); a.update(s)
	s.runtime.host.globals[281] = 1
	s.runtime.host.add_to_inventory(2, 263) # box 2 is Rincewind's, box 1 the Luggage's
	_go(s, a, rm, "SPIRE.SCN")
	ck(not a.fired.has("tower_without_mirror"), "Rincewind has the mirror: no")
	s.runtime.host.inventory[2].erase(263)
	_go(s, a, rm, "STREET.SCN")
	_go(s, a, rm, "SPIRE.SCN")
	ck(not a.fired.has("tower_without_mirror"), "the mirror no longer exists (used up): no")
	s.runtime.host.add_to_inventory(1, 263)
	_go(s, a, rm, "STREET.SCN")
	_go(s, a, rm, "SPIRE.SCN")
	ck(a.fired.has("tower_without_mirror"), "the mirror is in the Luggage: yes")
	var am := TinselAchievements.new()
	var sm := TinselSession.new()
	sm.start(rm, rm.handles.find_by_name("STREET.SCN"), 1)
	for t in 30:
		sm.tick(); am.update(sm)
	sm.runtime.host.globals[281] = 1
	sm.runtime.host.add_to_inventory(1, 263)
	sm.runtime.host.add_to_inventory(1, 224)
	_go(sm, am, rm, "SPIRE.SCN")
	ck(not am.fired.has("tower_without_mirror"), "mirror and Dragon Breath both in the Luggage: no")
	a = TinselAchievements.new()
	s = TinselSession.new()
	s.start(rm, rm.handles.find_by_name("STREET.SCN"), 1)
	for t in 30:
		s.tick(); a.update(s)
	s.runtime.host.globals[281] = 1
	s.runtime.host.add_to_inventory(1, 224)
	s.tick(); a.update(s)
	s.runtime.host.inventory[1].erase(224)
	_go(s, a, rm, "SPIRE.SCN")
	ck(not a.fired.has("tower_without_mirror"), "after Dragon Breath: no")

	# toys: both, in either inventory
	a = TinselAchievements.new()
	s = TinselSession.new()
	s.start(rm, rm.handles.find_by_name("STREET.SCN"), 1)
	for t in 30:
		s.tick(); a.update(s)
	s.runtime.host.add_to_inventory(1, 219)
	s.tick(); a.update(s)
	ck(not a.fired.has("toys_collected"), "one toy: no")
	s.runtime.host.add_to_inventory(2, 221)
	s.tick(); a.update(s)
	ck(a.fired.has("toys_collected"), "both toys across the two inventories: yes")

	# the act counter (global 281) drives the act events, and a loaded game reports what it already has
	a = TinselAchievements.new()
	s = TinselSession.new()
	s.start(rm, rm.handles.find_by_name("STREET.SCN"), 1)
	s.runtime.host.globals[281] = 3
	a.update(s)
	ck(a.fired.is_empty(), "a save in Act III hands out nothing: " + str(a.fired))
	s.runtime.host.globals[281] = 4
	a.update(s)
	ck(a.fired.has("act3_complete"), "281 -> 4 = Act III done")
	s.runtime.host.globals[281] = 5
	a.update(s)
	ck(a.fired.has("game_complete"), "281 -> 5 = the end")
	# act IV: the tower does not count
	a = TinselAchievements.new()
	s = TinselSession.new()
	s.start(rm, rm.handles.find_by_name("STREET.SCN"), 1)
	for t in 30:
		s.tick(); a.update(s)
	s.runtime.host.globals[281] = 2
	_go(s, a, rm, "SPIRE.SCN")
	ck(not a.fired.has("tower_without_mirror"), "Act II: no tower achievement")

	# dragon, tomato, hero calculator: globals
	a = TinselAchievements.new()
	s = TinselSession.new()
	s.start(rm, rm.handles.find_by_name("STREET.SCN"), 1)
	for t in 30:
		s.tick(); a.update(s)
	var gl := s.runtime.host.globals
	gl[145] = 1
	s.tick(); a.update(s)
	ck(a.fired.has("swamp_dragon_explodes"), "145 0 -> 1: the dragon")
	gl[281] = 1
	s.tick(); a.update(s)
	gl[339] = 120
	s.tick(); a.update(s)
	ck(not a.fired.has("tax_collector_tomato2"), "the first throw (0 -> 120) is not the second")
	gl[339] = 115
	s.tick(); a.update(s)
	gl[339] = 120
	s.tick(); a.update(s)
	ck(a.fired.has("tax_collector_tomato2"), "115 -> 120 in Act I: the second tomato")
	# the Matches on the old timers: 121 -> 140 the first time, then 425 -> 140
	gl[137] = 121
	s.tick(); a.update(s)
	ck(not a.fired.has("old_timer_matched"), "137 = 121 alone is nothing")
	gl[137] = 140
	s.tick(); a.update(s)
	ck(a.fired.has("old_timer_matched"), "137 121 -> 140: the old timer is on fire")
	# hero calculator: only the six story picks make exactly 1000
	for n in [86, 87, 88, 91, 92, 93]:
		gl[n] = 1
	gl[94] = 1000
	s.tick(); a.update(s)
	ck(not a.fired.has("hero_calculator_best"), "picks alone are not the result")
	gl[96] = 1
	s.tick(); a.update(s)
	ck(not a.fired.has("hero_calculator_best"), "not yet: the guard has not finished")
	s.runtime.host.info.name = "CITYGATE.SCN"
	TinselAchievements.on_library(s.runtime.host, "TALK", PackedInt32Array([0, 5721]))
	s.tick(); a.update(s)
	var talk := TinselTextItem.new()
	talk.kind = "talk"
	s.runtime.host.text_items.append(talk)
	s.tick(); a.update(s)
	ck(not a.fired.has("hero_calculator_best"), "still not: he is still speaking")
	s.runtime.host.text_items.erase(talk)
	s.tick(); a.update(s)
	ck(a.fired.has("hero_calculator_best"), "after \"it may just work\": 1 in 1,000,000")
	var b := TinselAchievements.new()
	var s3 := TinselSession.new()
	s3.start(rm, rm.handles.find_by_name("STREET.SCN"), 1)
	for t in 30:
		s3.tick(); b.update(s3)
	var g3 := s3.runtime.host.globals
	for n in [86, 87, 88, 91, 92, 93, 89]:
		g3[n] = 1
	g3[94] = 1100
	g3[96] = 1
	s3.tick(); b.update(s3)
	ck(not b.fired.has("hero_calculator_best"), "with the mask as well it is not the top result")

	# library calls: text ids, films, objects, in their scenes
	_go(s, a, rm, "CLOSEUP.SCN")
	ck(a.fired.has("rincewind_finds_you"), "CLOSEUP = the screensaver")
	var calls := [
		["TALK", [0, 3646], "STREET", "rincewind_annoyed"],
		["TALK", [0, 3239], "PASTHIDE", "hideout_password"],
		["TALK", [0, 3383], "STREET", "strange_man"],
		["PLAY", [553685036, -1, -1, -1, 0, 0], "CELLAR", "wine_gulp"],
		["PLAY", [0x2D01CA18, -1, -1, -1, 0, 0], "LWOOD", "pouch_well"],
		["PLAY", [402969808, -1, -1, -1, 0, 0], "SQUARE3", "donkey_egg"],
		["DELINV", [311], "MINE", "luggage_wine"],
		["DELINV", [314], "SQUARE2", "cook_tomato"],
		["TALKAT", [0, 0, 3471], "ENDGAME", "game_complete"],
		["PLAY", [830707860, -1, -1, -1, 0, 0], "DUNGEON", "fool_stretched"],
	]
	for c in calls:
		var t := TinselAchievements.new()
		var ss := TinselSession.new()
		ss.start(rm, rm.handles.find_by_name(c[2] + ".SCN"), 1)
		for i in 5:
			ss.tick()
		t.update(ss)
		TinselAchievements.on_library(ss.runtime.host, c[0], PackedInt32Array(c[1]))
		t.update(ss)
		ck(t.fired.has(c[3]), "%s in %s -> %s: %s" % [c[0], c[2], c[3], str(t.fired)])
	# the same film or text in the wrong scene is nothing
	var w := TinselAchievements.new()
	var sw := TinselSession.new()
	sw.start(rm, rm.handles.find_by_name("STREET.SCN"), 1)
	for i in 5:
		sw.tick()
	w.update(sw)
	TinselAchievements.on_library(sw.runtime.host, "PLAY", PackedInt32Array([553685036, -1, -1, -1, 0, 0]))
	TinselAchievements.on_library(sw.runtime.host, "DELINV", PackedInt32Array([311]))
	w.update(sw)
	ck(w.fired.is_empty(), "wrong scene: nothing: " + str(w.fired))
	# the banana: wanted (126 == 145) is no achievement, any other time is
	var bs := TinselSession.new()
	bs.start(rm, rm.handles.find_by_name("LIBRARY.SCN"), 1)
	for i in 5:
		bs.tick()
	var bw := TinselAchievements.new()
	bw.update(bs)
	bs.runtime.host.globals[126] = 145
	TinselAchievements.on_library(bs.runtime.host, "DELINV", PackedInt32Array([190]))
	bw.update(bs)
	ck(not bw.fired.has("librarian_banana"), "banana when the story wants it")
	bs.runtime.host.globals[126] = 0
	TinselAchievements.on_library(bs.runtime.host, "DELINV", PackedInt32Array([190]))
	bw.update(bs)
	ck(bw.fired.has("librarian_banana"), "banana for no real reason")
	# egg, tomato and banana at once, across the hand and both inventories
	var eb := TinselAchievements.new()
	var se := TinselSession.new()
	se.start(rm, rm.handles.find_by_name("STREET.SCN"), 1)
	for i in 5:
		se.tick(); eb.update(se)
	se.runtime.host.add_to_inventory(2, 226)
	se.runtime.host.add_to_inventory(1, 314)
	se.tick(); eb.update(se)
	ck(not eb.fired.has("egg_tomato_banana"), "two of three: no")
	se.runtime.host.held_object = 190
	se.tick(); eb.update(se)
	ck(eb.fired.has("egg_tomato_banana"), "egg, tomato, banana (hand + both boxes): yes")
	# a game loaded with both toys: nothing handed out
	a = TinselAchievements.new()
	var s2 := TinselSession.new()
	s2.start(rm, rm.handles.find_by_name("STREET.SCN"), 1)
	s2.runtime.host.add_to_inventory(1, 219)
	s2.runtime.host.add_to_inventory(1, 221)
	a.update(s2)
	s2.tick(); a.update(s2)
	ck(a.fired.is_empty(), "a save that has the toys: nothing: " + str(a.fired))
	# the library hands messages over in real time; let it (matters only in Test Mode, where they are written to a log)
	for i in 40:
		OS.delay_msec(50)
		a.update(s2)
	print("achievements test: ", ok, " ok, ", bad, " failed")
	quit(1 if bad > 0 else 0)
