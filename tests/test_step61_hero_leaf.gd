extends SceneTree
## Addition 5: the hero calculator's fig leaf (spell book + sword, no pouch) - drawn only for that combination and only when the addition is on.
func _frame(host, film: int) -> Image:
	var o = host.play_film(film, 0, 0, 0, false, true)
	if o == null: return null
	o.tick()
	var ps = o.player.pieces()
	return ps[0].image if ps.size() > 0 else null
func _initialize() -> void:
	var rm := TinselResourceManager.new(); rm.initialize("data/DISCWLD")
	var s := TinselSession.new()
	s.start(rm, rm.handles.find_by_name("CITYGATE.SCN"), 1)
	for i in 5: s.tick()
	var host = s.runtime.host
	var ok := true
	TinselAdditions.enabled = true
	TinselAdditions.hero_cover = OS.get_environment("COVER") if OS.get_environment("COVER") != "" else "pouch"
	var with_leaf := _frame(host, 0x0B8153B8)
	var pouch := _frame(host, 0x0B8157F8)
	var hands := _frame(host, 0x0B8152A8)
	TinselAdditions.off[TinselAdditions.HERO_LEAF] = true
	var without := _frame(host, 0x0B8153B8)
	if with_leaf == null or without == null or pouch == null or hands == null:
		print("TEST S61 FAIL missing frame"); quit(); return
	var leaf_px := with_leaf.get_pixel(38, 68)
	var bare_px := without.get_pixel(38, 68)
	var n_diff := 0
	for y in without.get_height():
		for x in without.get_width():
			if with_leaf.get_pixel(x, y) != without.get_pixel(x, y): n_diff += 1
	print("leaf px ", leaf_px, " bare ", bare_px, " changed pixels ", n_diff)
	ok = ok and n_diff > 30 and n_diff < 400 and leaf_px != bare_px
	# the pouch and hands-covering frames are never touched
	TinselAdditions.off.erase(TinselAdditions.HERO_LEAF)
	var pouch2 := _frame(host, 0x0B8157F8)
	var hands2 := _frame(host, 0x0B8152A8)
	for y in pouch.get_height():
		for x in pouch.get_width():
			if pouch.get_pixel(x, y) != pouch2.get_pixel(x, y): ok = false
	for y in hands.get_height():
		for x in hands.get_width():
			if hands.get_pixel(x, y) != hands2.get_pixel(x, y): ok = false
	# master switch off = original
	TinselAdditions.enabled = false
	var off_all := _frame(host, 0x0B8153B8)
	for y in off_all.get_height():
		for x in off_all.get_width():
			if off_all.get_pixel(x, y) != without.get_pixel(x, y): ok = false
	TinselAdditions.enabled = true
	with_leaf.save_png("/tmp/claude-0/ex/leaf_on.png")
	print("TEST S61 OK" if ok else "TEST S61 FAIL")
	quit()
