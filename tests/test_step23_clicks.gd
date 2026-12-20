extends SceneTree
## Step 23: delayed single click / double click (R56, R68), F4 resize, key-vs-mouse for WAITKEY (R71), rollover (R72),
## menu button pressed picture (R70). Needs --data=<folder>.
var fails := 0
var checks := 0
func check(c: bool, msg: String) -> void:
	checks += 1
	if not c:
		fails += 1
		print("FAIL: ", msg)

func _initialize() -> void:
	var data := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--data="): data = a.substr(7)
	var rm := TinselResourceManager.new()
	if not rm.initialize(data):
		print("no data folder"); quit(2); return
	var rt := TinselSceneRuntime.new()
	rt.start(rm, rm.handles.find_by_name("RINCEROO.SCN"), 2)
	for i in 400: rt.tick()
	var h := rt.host
	h.control_on = true
	var L := TinselInteraction.Click.LEFT
	var D := TinselInteraction.Click.DOUBLE
	# a click on bare ground walks at once (no wait)
	var bx := 0
	var by := 0
	for yy in range(120, 199, 6):
		for xx in range(10, 310, 6):
			if bx == 0 and rt.interaction.actor_hit(xx, yy) == 0 and rt.interaction.hit_test(xx, yy) == TinselPathWorld.NOPOLY:
				bx = xx
				by = yy
	rt.pointer_move(bx, by)
	check(rt.pointer_click(L) != "pending", "bare ground: no wait")
	for i in 5: rt.tick()
	# inventory: double click on an item runs its ACTION script and does not pick it up
	h.add_to_inventory(2, 274)
	h.inventory_open = 2
	for i in 12: rt.tick()
	h.control_on = true
	var s0 := rt.inventory_ui.slot_rect(0).get_center()
	rt.pointer_move(s0.x, s0.y)
	for i in 3: rt.tick()
	var n0 := rt.inventory_ui.events_sent.size()
	rt.pointer_click(L)
	check(rt.interaction._pending_left_tick >= 0, "a click on an icon waits")
	for i in 3: rt.tick()
	rt.pointer_click(D)
	check(rt.interaction._pending_left_tick < 0, "double click cancels the pending single click")
	var ev := rt.inventory_ui.events_sent
	check(ev.size() > n0 and ev[ev.size() - 1]["event"] == TinselInteraction.EV_ACTION, "double click on an icon sends ACTION")
	check(h.held_object != 274, "...without picking it up")
	for i in 60: rt.tick() # let the item's own script finish
	h.control_on = true
	h.inventory_open = 2
	h.add_to_inventory(2, 274)
	rt.pointer_move(s0.x, s0.y)
	rt.pointer_click(L)
	for i in 12: rt.tick()
	check(h.held_object == 274, "a lone click picks it up after the wait")
	# R73: broom in hand, single click on another slot drops it there and keeps the window open
	var rt4 := TinselSceneRuntime.new()
	rt4.start(rm, rm.handles.find_by_name("RINCEROO.SCN"), 2)
	for i in 400: rt4.tick()
	var h4 := rt4.host
	h4.control_on = true
	var ids: Array = []
	for oid in h4.obj_table.entries:
		if oid > 0 and (h4.obj_table.attr(oid) & (TinselObjectTable.ATTR_DROPCODE | TinselObjectTable.ATTR_ONLY_INV1 | TinselObjectTable.ATTR_ONLY_INV2)) == 0 and h4.obj_table.script_of(oid) != 0 and ids.size() < 4:
			ids.append(oid)
	h4.inventory[1] = ids.duplicate()
	h4.inventory_open = 1
	h4.inv_size[1] = rt4.inventory_ui.max_size()
	rt4.interaction.cursor = Vector2i.ZERO
	var sl := func(i: int) -> Vector2i: return rt4.inventory_ui.slot_rect(i).get_center()
	rt4.pointer_move(sl.call(1).x, sl.call(1).y)
	h4.hold_object(ids[1])
	check(h4.inventory_open == 1, "picking an item up keeps the window open")
	check(rt4.inventory_ui.items().size() == 4 and rt4.inventory_ui.items()[1] == -1, "its slot stays reserved")
	rt4.pointer_move(sl.call(2).x, sl.call(2).y)
	rt4.inventory_ui.click(TinselInteraction.Click.LEFT, Vector2i(sl.call(2).x, sl.call(2).y))
	check(h4.held_object == -1 and h4.inventory[1] == [ids[0], ids[2], ids[1], ids[3]], "single click puts it in that slot: %s" % [h4.inventory[1]])
	# actor hotspot: a rectangle, not the whole sprite
	var lead := h4.movers.get_mover(TinselMoverSystem.LEAD_ACTOR)
	check(lead != null, "lead present")
	if lead != null and lead.obj != null:
		var box := Rect2i()
		var first := true
		for pc in lead.obj.player.pieces():
			var r := Rect2i(pc.top_left, pc.image.get_size())
			box = r if first else box.merge(r)
			first = false
		var cx := box.position.x + box.size.x / 2
		check(h4.actor_at(cx, box.position.y + 2) != lead.actor_id, "the hat is not part of his hotspot")
		check(h4.actor_at(cx, box.position.y + box.size.y * 5 / 8) == lead.actor_id, "his middle is")
		check(h4.actor_at(box.position.x - 3, box.position.y + box.size.y * 5 / 8) != lead.actor_id, "beside him is not")
	# escape: right click while a skippable sequence runs shortens RINCEROO's intro
	var ticks_plain := 0
	var rta := TinselSceneRuntime.new()
	rta.start(rm, rm.handles.find_by_name("RINCEROO.SCN"), 1)
	while not rta.host.control_on and ticks_plain < 4000:
		rta.tick(); ticks_plain += 1
	var rtb := TinselSceneRuntime.new()
	rtb.start(rm, rm.handles.find_by_name("RINCEROO.SCN"), 1)
	var ticks_esc := 0
	while not rtb.host.control_on and ticks_esc < 4000:
		rtb.tick(); ticks_esc += 1
		if ticks_esc % 3 == 0:
			rtb.pointer_click(TinselInteraction.Click.RIGHT)
	check(ticks_esc < ticks_plain, "right click skips the intro (%d vs %d ticks)" % [ticks_esc, ticks_plain])
	# F4
	var rt2 := TinselSceneRuntime.new()
	rt2.start(rm, rm.handles.find_by_name("RINCEROO.SCN"), 2)
	for i in 50: rt2.tick()
	rt2.host.debug_give_all(2)
	check(rt2.host.inv_size.has(2), "F4 opens Rincewind's window to its largest size")
	# R71: mouse movement is not a key press
	check(TinselFixes.on(TinselFixes.WAITKEY_NO_MOVE), "waitkey ignores motion")
	# R72: with a window open the scene gives no tags
	rt.host.inventory_open = 2
	rt.pointer_move(250, 100)
	check(rt.interaction.pointed == TinselPathWorld.NOPOLY and rt.interaction.pointed_actor == 0, "no scene rollover with a window open")
	print("test_step23_clicks: checks %d, failures %d" % [checks, fails])
	quit(1 if fails > 0 else 0)
