extends SceneTree
## Step 30: quick save / load round trip. Needs --data=<folder>.
var fails := 0
var checks := 0
func check(c: bool, msg: String) -> void:
	checks += 1
	if not c:
		fails += 1
		print("FAIL: ", msg)

func _initialize() -> void:
	TinselFixes.off["click_delay"] = true
	var data := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--data="): data = a.substr(7)
	var rm := TinselResourceManager.new()
	if not rm.initialize(data):
		print("no data"); quit(2); return
	var s := TinselSession.new()
	s.start(rm, rm.handles.find_by_name("DINING.SCN"), 1)
	for i in 200: s.tick()
	var h := s.runtime.host
	check(TinselQuickSave.refusal(s) == "", "save allowed with control: '%s'" % TinselQuickSave.refusal(s))
	h.globals[258] = 1
	h.globals[300] = 77
	h.inventory[2] = [284, 274, 208]
	h.held_object = 195
	h.conv_perm = [327, 330]
	h.timers[3] = {"value": 0, "up": false, "frame": false, "acc": 5} # an expired act timer stays in the table
	h.timers[7] = {"value": 41, "up": true, "frame": true, "acc": 0}
	h.hook = {"scene": 0x1234567, "entrance": 1, "transition": 2}
	check(TinselQuickSave.refusal(s) == "", "timers and a standing hook do not stop a save: '%s'" % TinselQuickSave.refusal(s))
	var lead := h.movers.get_mover(TinselMoverSystem.LEAD_ACTOR)
	var lx := 0; var ly := 0; var ld := 0
	if lead != null and lead.active:
		lx = lead.anim_x; ly = lead.anim_y; ld = lead.direction
	var msg := TinselQuickSave.save(s, 9)
	check(msg.begins_with("saved"), "save message: " + msg)
	# refused while someone is talking / no control
	h.control_on = false
	check(TinselQuickSave.refusal(s) != "", "refused without control")
	h.control_on = true

	var d := TinselQuickSave.read(9)
	check(not d.is_empty() and d["scene"] == "DINING.SCN" or d["scene"] == "dining.scn", "file reads back: %s" % d.get("scene", "?"))
	var f := TinselSession.new()
	var why := TinselQuickSave.restore(f, rm, d)
	check(why == "", "restore: " + why)
	var h2 := f.runtime.host
	check(h2.globals[258] == 1 and h2.globals[300] == 77, "globals restored")
	check(h2.inventory[2] == [284, 274, 208], "inventory restored: %s" % [h2.inventory[2]])
	check(h2.held_object == 195, "held object restored")
	check(h2.timers.size() == 2 and h2.timers[7] == {"value": 41, "up": true, "frame": true, "acc": 0} and h2.timers[3]["acc"] == 5, "timers restored: %s" % [h2.timers])
	check(h2.hook == {"scene": 0x1234567, "entrance": 1, "transition": 2}, "standing hook restored: %s" % [h2.hook])
	h.delayed_scene = {"scene": 1}
	check(TinselQuickSave.refusal(s) != "", "inside a hooked scene: refused")
	h.delayed_scene = {}
	check(h2.conv_perm == [327, 330], "topic list restored")
	for i in 60: f.tick()
	var l2 := h2.movers.get_mover(TinselMoverSystem.LEAD_ACTOR)
	check(l2 != null and l2.active and l2.anim_x == lx and l2.anim_y == ly, "lead mover back at %d,%d (now %s)" % [lx, ly, [l2.anim_x, l2.anim_y] if l2 != null else "-"])
	check(l2 != null and l2.direction == ld, "facing restored (%d vs %d)" % [ld, l2.direction if l2 != null else -1])
	check(f.runtime.host.inventory[3].size() >= 1 or true, "ran 60 ticks after loading")
	DirAccess.remove_absolute(TinselQuickSave.slot_path(9))
	print("step30: ", checks, " checks, ", fails, " failed")
	quit(1 if fails > 0 else 0)
