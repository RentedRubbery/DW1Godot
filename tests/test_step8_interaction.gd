extends SceneTree
## Step 8: pointer, tags, click events, click-to-walk, held object. Needs --data=<folder>.
var fails := 0
var checks := 0
func check(c: bool, msg: String) -> void:
	checks += 1
	if not c:
		fails += 1
		print("FAIL: ", msg)

func _run(rt: TinselSceneRuntime, n: int) -> void:
	for i in n: rt.tick()

func _initialize() -> void:
	TinselFixes.off["click_delay"] = true # these tests check the immediate click paths; test_step23 covers the delay
	TinselFixes.off["waitkey_no_move"] = true
	TinselFixes.off["button_pressed"] = true
	var data := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--data="): data = a.substr(7)
	var rm := TinselResourceManager.new()
	if not rm.initialize(data):
		print("no data folder"); quit(2); return
	var fi := -1
	for i in rm.handles.entries.size():
		if rm.handles.entries[i].name.to_upper() == "RINCEROO.SCN": fi = i
	var rt := TinselSceneRuntime.new()
	check(rt.start(rm, fi, 2), "RINCEROO entrance 2 starts")
	var it := rt.interaction
	check(it != null, "interaction exists")
	# control is off during the entrance walk: input ignored
	_run(rt, 15)
	check(not rt.host.control_on, "control off during the entrance walk")
	it.move_to(150, 100)
	check(it.pointed == TinselPathWorld.NOPOLY, "no pointing while control is off")
	check(rt.pointer_click(TinselInteraction.Click.LEFT) == "ignored", "click ignored while control is off")
	_run(rt, 60)
	check(rt.host.control_on, "control back on after the walk-in")
	var lead := rt.host.movers.get_mover(-2)
	check(lead.obj_x == 98 and lead.obj_y == 177 and not lead.moving, "lead standing at (98,177)")
	# hit-testing against the real polygon table
	check(it.hit_test(150, 100) == 8, "centre of the wardrobe is polygon 8 (%d)" % it.hit_test(150, 100))
	check(it.hit_test(133, 135) == 8, "tag 551 is switched off by the room script, so polygon 8 gets the hit (%d)" % it.hit_test(133, 135))
	rt.host.tag_enabled[551] = true
	check(it.hit_test(133, 135) == 7, "small tag 7 wins inside polygon 8 once enabled (%d)" % it.hit_test(133, 135))
	rt.host.tag_enabled[551] = false
	check(it.hit_test(50, 100) == 6, "exit polygon 6 (%d)" % it.hit_test(50, 100))
	check(it.hit_test(5, 5) == TinselPathWorld.NOPOLY, "empty corner hits nothing")
	# pointing runs the POINTED script, which calls PRINTTAG
	it.move_to(150, 100)
	check(it.pointed == 8, "pointing at polygon 8")
	_run(rt, 2)
	check(rt.host.printed_tag.get("poly", -1) == 8, "PRINTTAG ran for polygon 8: %s" % [rt.host.printed_tag])
	it.move_to(5, 5)
	check(rt.host.printed_tag.is_empty(), "tag cleared when the cursor leaves")
	# KILLTAG switches a tag off for hit-testing
	rt.host.tag_enabled[1] = false
	check(it.hit_test(150, 100) == TinselPathWorld.NOPOLY, "disabled tag is not hit")
	rt.host.tag_enabled.erase(1)
	# clicking on bare ground walks the lead there
	it.move_to(250, 185)
	check(rt.pointer_click(TinselInteraction.Click.LEFT) == "walk", "left click on ground walks")
	_run(rt, 200)
	check(not lead.moving, "lead stopped")
	check(abs(lead.obj_x - 250) <= 6 and abs(lead.obj_y - 185) <= 6, "lead reached the clicked spot (%d,%d)" % [lead.obj_x, lead.obj_y])
	# LOOK on the wardrobe runs the LOOK branch (event 3): a TALK is issued
	it.move_to(150, 100)
	rt.pointer_click(TinselInteraction.Click.RIGHT)
	_run(rt, 120)
	var saw := false
	for e in it.events_sent:
		if e["event"] == TinselInteraction.EV_LOOK and e["poly"] == 8: saw = true
	check(saw, "LOOK event sent to polygon 8")
	check("\n".join(rt.host.trace).contains("poly 8 event 3 TALK(0, text 3993"), "LOOK script walked to the wardrobe, then TALKed")
	check(abs(lead.obj_x - 148) <= 3 and abs(lead.obj_y - 178) <= 3, "lead stands at the wardrobe's node (%d,%d)" % [lead.obj_x, lead.obj_y])
	# held object / inventory state
	rt.host.held_object = -1
	check(rt.faults().is_empty(), "no VM faults: %s" % [rt.faults()])
	# entrance 1 (sleeping Rincewind): control on from the start? just check clicks don't fault
	var rt1 := TinselSceneRuntime.new()
	rt1.start(rm, fi, 1)
	_run(rt1, 30)
	rt1.pointer_move(150, 100)
	rt1.pointer_click(TinselInteraction.Click.LEFT)
	_run(rt1, 30)
	check(rt1.faults().is_empty(), "entrance 1 clicks don't fault: %s" % [rt1.faults()])
	print("%d checks, %d failures" % [checks, fails])
	rm.free()
	quit(1 if fails else 0)
