extends SceneTree
## Addition 19: Rincewind looks back over his shoulder and blinks when left alone facing away.
var fails := 0
var checks := 0
func ck(c: bool, m: String) -> void:
	checks += 1
	if not c:
		fails += 1
		print("FAIL ", m)
func _tick_until(s: TinselSession, h: TinselSceneHost, pred: Callable, limit: int) -> int:
	for i in limit:
		s.tick()
		if pred.call():
			return i
	return -1
func _initialize() -> void:
	var rm := TinselResourceManager.new(); rm.initialize("data/DISCWLD")
	var s := TinselSession.new()
	ck(s.start(rm, rm.handles.find_by_name("RINCEROO.SCN"), 2), "scene starts")
	for i in 80: s.tick()
	var h := s.runtime.host
	var m := h.movers.get_mover(TinselMoverSystem.LEAD_ACTOR)
	var sc := m.scale - 1
	var back_film: int = m.stand_reels[sc][TinselMoverSystem.Dir.AWAY]
	var prof_film: int = m.stand_reels[sc][TinselMoverSystem.Dir.RIGHTREEL]
	# the two pictures
	var pics := TinselAdditions.look_pictures(rm, back_film, prof_film)
	ck(not pics.is_empty(), "the two standing frames join")
	var open: Image = pics["open"]
	var shut: Image = pics["shut"]
	ck(open.get_size() == shut.get_size(), "open and shut pictures are the same size")
	var diff := 0
	var box := Rect2i()
	for y in open.get_height():
		for x in open.get_width():
			if open.get_pixel(x, y) != shut.get_pixel(x, y):
				diff += 1
				box = box.expand(Vector2i(x, y)) if box.size != Vector2i.ZERO or diff > 1 else Rect2i(x, y, 0, 0)
	ck(diff >= 3 and diff <= 16, "blinking changes only the eye: %d pixels" % diff)
	ck(box.size.x <= 6 and box.size.y <= 5, "the changed pixels sit in a small box %s" % box)
	var back_img: Image = TinselAdditions._stand_piece(rm, back_film)["image"]
	ck(open.get_height() >= back_img.get_height() - 2 and open.get_height() <= back_img.get_height() + 4, "the joined picture is as tall as his back view (%d vs %d)" % [open.get_height(), back_img.get_height()])
	ck(open.get_width() >= back_img.get_width() - 2 and open.get_width() <= back_img.get_width() + 10, "and not much wider (%d vs %d)" % [open.get_width(), back_img.get_width()])
	open.save_png("/tmp/claude-0/idle_look_open.png")
	shut.save_png("/tmp/claude-0/idle_look_shut.png")
	# every size he is drawn at joins up, and the blink only touches the eye
	var scales_done := 0
	for k in TinselMoverSystem.TOTAL_SCALES:
		var bf: int = m.stand_reels[k][TinselMoverSystem.Dir.AWAY]
		var pf: int = m.stand_reels[k][TinselMoverSystem.Dir.RIGHTREEL]
		if bf == 0 or pf == 0:
			continue
		var pk := TinselAdditions.look_pictures(rm, bf, pf)
		var tall: int = (TinselAdditions._stand_piece(rm, bf)["image"] as Image).get_height()
		ck(pk.is_empty() == (tall < 30), "scale %d (%d px tall): %s" % [k + 1, tall, "joins" if not pk.is_empty() else "too small, no look"])
		if pk.is_empty():
			continue
		scales_done += 1
		var d2 := 0
		for y in pk["open"].get_height():
			for x in pk["open"].get_width():
				if pk["open"].get_pixel(x, y) != pk["shut"].get_pixel(x, y):
					d2 += 1
		ck(d2 <= 40 and (d2 >= 1 or tall < 50), "scale %d: the blink changes %d pixels (small figures have no eye to shut)" % [k + 1, d2])
	ck(scales_done >= 1, "at least one scale checked: %d" % scales_done)
	print("scales with both frames: ", scales_done)
	# facing front: nothing happens however long he waits
	h.movers.set_mover_direction(m, TinselMoverSystem.Dir.FORWARD)
	h.movers.set_mover_standing(m)
	for i in 400: s.tick()
	ck(h.idle_look_obj == null and m.obj.player.swap_images.is_empty(), "facing the camera: no look-back")
	# facing away: after the first wait he looks
	h.movers.set_mover_direction(m, TinselMoverSystem.Dir.AWAY)
	h.movers.set_mover_standing(m)
	h.idle_ticks = 0
	h.idle_look_at = TinselAdditions.IDLE_LOOK_FIRST
	var n := _tick_until(s, h, func(): return h.idle_look_obj != null, 400)
	ck(n >= 0 and h.idle_ticks >= TinselAdditions.IDLE_LOOK_FIRST, "he looks after being left alone for %d ticks (idle %d)" % [TinselAdditions.IDLE_LOOK_FIRST, h.idle_ticks])
	var pl := m.obj.player
	ck(pl.swap_images.size() == TinselAdditions.IDLE_LOOK_PLAN.size(), "the plan is queued")
	var ps := pl.pieces()
	ck(ps.size() == 1 and ps[0].image.get_size() == open.get_size(), "he is drawn with the joined picture")
	var first_tl: Vector2i = ps[0].top_left
	var seen_shut := false
	for i in 200:
		s.tick()
		if h.idle_look_obj == null:
			break
		var cur := pl.pieces()[0]
		if cur.image == shut:
			seen_shut = true
		ck(cur.top_left == first_tl, "he stays put while he looks")
	ck(seen_shut, "he blinks")
	ck(h.idle_look_obj == null and pl.swap_images.is_empty(), "then he looks forward again")
	ck(h.idle_look_at - h.idle_ticks >= TinselAdditions.IDLE_LOOK_GAP_MIN - 2, "the next look is a good while off: %d ticks" % (h.idle_look_at - h.idle_ticks))
	# any input cancels it
	h.idle_look_at = h.idle_ticks
	_tick_until(s, h, func(): return h.idle_look_obj != null, 10)
	ck(h.idle_look_obj != null, "starts again when due")
	for i in 5: s.tick()
	h.user_events += 1
	s.tick()
	ck(h.idle_look_obj == null and pl.swap_images.is_empty(), "a click or key puts him back at once")
	ck(h.idle_look_at == TinselAdditions.IDLE_LOOK_FIRST, "and the wait starts again")
	# switched off
	TinselAdditions.off[TinselAdditions.IDLE_LOOK] = true
	h.idle_look_at = 0
	for i in 60: s.tick()
	ck(h.idle_look_obj == null, "switched off: no look")
	TinselAdditions.off.erase(TinselAdditions.IDLE_LOOK)
	# control off (a cutscene): no look
	h.control_on = false
	h.idle_look_at = 0
	for i in 60: s.tick()
	ck(h.idle_look_obj == null, "control off: no look")
	print("step78: %d checks, %d failed" % [checks, fails])
	quit(1 if fails > 0 else 0)
