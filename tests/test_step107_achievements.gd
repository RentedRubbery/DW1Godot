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
	ck(a.fired.has("act1_complete") and not a.fired.has("act2_complete"), "ACT2 card = Act I done: " + str(a.fired))
	_go(s, a, rm, "ACT3.SCN")
	_go(s, a, rm, "ACT4.SCN")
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
	s.runtime.host.add_to_inventory(1, 263)
	_go(s, a, rm, "SPIRE.SCN")
	ck(not a.fired.has("tower_without_mirror"), "with the mirror: no")
	s.runtime.host.inventory[1].erase(263)
	_go(s, a, rm, "STREET.SCN")
	_go(s, a, rm, "SPIRE.SCN")
	ck(a.fired.has("tower_without_mirror"), "without the mirror: yes")
	a = TinselAchievements.new()
	s = TinselSession.new()
	s.start(rm, rm.handles.find_by_name("STREET.SCN"), 1)
	for t in 30:
		s.tick(); a.update(s)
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
	# a game loaded with both toys: reported as earlier
	a = TinselAchievements.new()
	var s2 := TinselSession.new()
	s2.start(rm, rm.handles.find_by_name("STREET.SCN"), 1)
	s2.runtime.host.add_to_inventory(1, 219)
	s2.runtime.host.add_to_inventory(1, 221)
	a.update(s2)
	ck(a.fired == ["toys_collected (earlier)"], "a save that has the toys: earlier: " + str(a.fired))
	# the library hands messages over in real time; let it (matters only in Test Mode, where they are written to a log)
	for i in 40:
		OS.delay_msec(50)
		a.update(s2)
	print("achievements test: ", ok, " ok, ", bad, " failed")
	quit(1 if bad > 0 else 0)
