extends SceneTree
## Step 29: conversation topic lists per conversation, CONVERSATION(1), talk-film protection, loop-film hand-over.
## Needs --data=<folder>.
var fails := 0
var checks := 0
func check(c: bool, msg: String) -> void:
	checks += 1
	if not c:
		fails += 1
		print("FAIL: ", msg)

var rm: TinselResourceManager

func start(scn: String) -> TinselSession:
	var s := TinselSession.new()
	if not s.start(rm, rm.handles.find_by_name(scn), 160 if scn == "THRONE.SCN" else 1):
		print("cannot start ", scn)
	for i in 120: s.tick()
	return s

func poly_of(rt, id: int) -> int:
	for p in rt.info.polygons:
		if p.type == TinselSceneTables.TYPE_TAG and p.id == id:
			return p.index
	return -1

func open_conv(s: TinselSession, id: int) -> bool:
	var h := s.runtime.host
	s.runtime.interaction.run_poly(poly_of(s.runtime, id), TinselInteraction.EV_ACTION)
	var k := 0
	while k < 6000 and h.inventory_open != 3: s.tick(); k += 1
	return h.inventory_open == 3

func film_of(h, actor: int) -> Array:
	var r := []
	for o in h.objects:
		if o.actor_id == actor and not o.is_mover: r.append(o.film_handle)
	return r

func _initialize() -> void:
	TinselFixes.off["click_delay"] = true
	var data := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--data="): data = a.substr(7)
	rm = TinselResourceManager.new()
	if not rm.initialize(data):
		print("no data"); quit(2); return

	# 1. THRONE: the Chancellor-type conversation deletes 328 and adds 339; the next one starts from the five base topics
	var s := start("THRONE.SCN")
	var h := s.runtime.host
	check(open_conv(s, 482), "THRONE poly 482 opens a window")
	check(h.inventory[3] == [327, 330, 329, 339, 331], "first conversation: 328 removed, 339 added before goodbye (S35): %s" % [h.inventory[3]])
	h.conv_active = false; h.inventory_open = 0
	for i in 60: s.tick()
	check(open_conv(s, 369), "THRONE poly 369 opens a window")
	check(h.inventory[3] == [327, 330, 328, 329, 331], "next conversation starts from the five base topics again: %s" % [h.inventory[3]])
	check(h.conv_perm == [327, 330, 328, 329, 331], "CONVTOPIC filled the permanent list: %s" % [h.conv_perm])

	# 2. DINING: luggage (342) and library (343) are not offered to the other characters, nor at the start
	s = start("DINING.SCN")
	h = s.runtime.host
	check(open_conv(s, 7), "DINING table conversation opens")
	check(not h.inventory[3].has(342), "luggage topic needs global 258 (not set at the start): %s" % [h.inventory[3]])
	h.conv_active = false; h.inventory_open = 0
	h.globals[258] = 1
	for i in 60: s.tick()
	check(open_conv(s, 7), "opens again")
	check(h.inventory[3].has(342), "luggage topic offered once 258 is 1: %s" % [h.inventory[3]])
	h.conv_select(-1); h.inventory_open = 0 # say goodbye and let the script finish
	var g := 0
	while g < 4000 and (h.conv_active or not h.control_on): s.tick(); g += 1
	check(open_conv(s, 3), "Windle Poons' conversation opens")
	check(not h.inventory[3].has(342) and not h.inventory[3].has(343), "...and the luggage topic does not follow us to him: %s" % [h.inventory[3]])
	# R75: Windle's film while he speaks is his talk film, and the horn-to-ear film is back after the line
	h.conv_select(327); h.inventory_open = 0
	var talk_ok := 0; var talk_ticks := 0; var seen_horn := false
	var t := 0
	while t < 700 and h.inventory_open != 3:
		s.tick(); t += 1
		var fl := film_of(h, 161)
		if "talking_actors" in h and h.talking_actors.has(161):
			talk_ticks += 1
			if fl == [0x2C87160C]: talk_ok += 1
		elif fl == [0x2C8704B4]:
			seen_horn = true
	check(talk_ticks > 100 and talk_ok == talk_ticks, "Windle keeps his talk film for the whole line (%d of %d ticks)" % [talk_ok, talk_ticks])
	check(seen_horn, "...and holds his horn to his ear while others speak")

	# 3. BAR: CONVERSATION(1) opens the window, at the bottom of the screen
	s = start("BAR.SCN")
	h = s.runtime.host
	check(open_conv(s, 586), "BAR Hublanders' window appears (R79)")
	check(h.conv_pos == 1, "CONVERSATION(1) = window at the bottom")
	var wr := s.runtime.inventory_ui.window_rect()
	check(wr.position.y > 100, "window sits low on the screen: %s" % wr)

	# 4. THRONE: Chucky (reel 1 of the Fool's film) is back after he has spoken
	s = start("THRONE.SCN")
	h = s.runtime.host
	check(open_conv(s, 369), "Fool conversation opens")
	h.conv_select(327); h.inventory_open = 0
	t = 0
	while t < 3000 and h.inventory_open != 3: s.tick(); t += 1
	check(not film_of(h, 204).is_empty() and not film_of(h, 23).is_empty(), "Fool (23) and Chucky (204) both on screen after the talk: %s %s" % [film_of(h, 23), film_of(h, 204)])

	# 5. KITCHEN: the dazed-Rincewind loop is gone once he stands up again
	s = start("KITCHEN.SCN")
	h = s.runtime.host
	check(open_conv(s, 363), "cook conversation opens")
	h.conv_select(327); h.inventory_open = 0
	t = 0
	while t < 3000 and h.inventory_open != 3: s.tick(); t += 1
	check(not film_of(h, 7).has(0x3D018F7C), "no sitting Rincewind left over beside the standing one: %s" % [film_of(h, 7)])

	print("step29: ", checks, " checks, ", fails, " failed")
	quit(1 if fails > 0 else 0)
