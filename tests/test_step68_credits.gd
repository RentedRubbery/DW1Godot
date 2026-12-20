extends SceneTree
## S68: the improved credits: 24 cards, 24 scenes in order, no errors, post-credit scene, then back to the title.
## Set CREDITS_SHOTS=/some/dir to also write a picture of every scene at the moment its credit is fully shown.
var fails := 0
func check(c: bool, m: String) -> void:
	print(("ok   " if c else "FAIL ") + m)
	if not c: fails += 1

func shot(s: TinselSession, path: String) -> void:
	var img := Image.create(320, 200, false, Image.FORMAT_RGBA8)
	img.fill(Color.BLACK)
	var h := s.runtime.host
	var sc: Vector2i = h.scroll
	for o in h.draw_list():
		for p in o.player.pieces():
			img.blend_rect(p.image, Rect2i(Vector2i.ZERO, p.image.get_size()), p.top_left - (Vector2i.ZERO if o.screen_fixed else sc))
	for p in h.overlay_pieces():
		img.blend_rect(p["image"], Rect2i(Vector2i.ZERO, p["image"].get_size()), p["top_left"] - sc)
	if s.credits != null:
		s.credits.compose(img)
	img.save_png(path)

func _initialize() -> void:
	var rm := TinselResourceManager.new(); rm.initialize("data/DISCWLD")
	var s := TinselSession.new()
	s.start(rm, rm.handles.find_by_name("ENDGAME.SCN"), 5)
	var shots := OS.get_environment("CREDITS_SHOTS")
	var series: Array = []
	for x in OS.get_environment("CREDITS_STEPS").split(",", false): series.append(int(x))
	var times: Array = []
	for x in OS.get_environment("CREDITS_TIMES").split(",", false): times.append(int(x))
	if shots != "": DirAccess.make_dir_recursive_absolute(shots)
	check(s.begin_credits(), "the credits start (errors: %s)" % [str(s.errors)])
	var cr := s.credits
	check(cr.block_count() == 24, "24 credit cards cut from the scroll picture (got %d)" % cr.block_count())
	check(not cr.music.history.is_empty(), "the credits tune was started (history %s)" % [str(cr.music.history)])
	var order: Array[String] = []
	var seen := {}
	var ticks := 0
	var done_at := -1
	while ticks < 12000:
		var before := s.credits
		s.tick()
		ticks += 1
		if shots != "" and cr.si >= 0 and series.has(cr.si + 1) and times.has(cr.t):
			shot(s, "%s/s%02d_t%03d.png" % [shots, cr.si + 1, cr.t])
		if cr.si >= 0 and cr.t == cr._credit_at + 40 and not seen.has(cr.si):
			seen[cr.si] = true
			order.append(s.runtime.info.name)
			if shots != "": shot(s, "%s/c%02d_%s.png" % [shots, cr.si + 1, s.runtime.info.name.get_basename()])
		if cr._post and cr._post_state == 3 and cr._post_t == 20 and shots != "":
			shot(s, shots + "/post_say.png")
		if cr._post and cr._post_state == 0 and cr._post_t == 40 and shots != "":
			shot(s, shots + "/post_start.png")
		if s.credits == null:
			done_at = ticks
			break
	print("ended after ", ticks, " ticks; order: ", order)
	check(order.size() == 24, "all 24 scenes were shown")
	check(done_at > 0, "the sequence finishes and the game returns to the start")
	check(s.runtime != null and s.runtime.info.name.to_upper() == "TITLE.SCN", "back on the title screen (%s)" % s.runtime.info.name)
	check(cr.errors.is_empty(), "no errors: " + str(cr.errors))
	print("TEST S68 OK" if fails == 0 else "TEST S68 FAIL")
	quit()
