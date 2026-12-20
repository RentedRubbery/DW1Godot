extends SceneTree
## S40 (sheet R89): after CITYGATE's hero calculator the conversation ends (no topic window to loop through).
func _run(on: bool) -> String:
	TinselFixes.off.erase("hero_calc_ends_conversation")
	if not on: TinselFixes.off["hero_calc_ends_conversation"] = true
	var rm := TinselResourceManager.new(); rm.initialize("data/DISCWLD")
	var s := TinselSession.new()
	s.start(rm, rm.handles.find_by_name("CITYGATE.SCN"), 1)
	for i in 5: s.tick()
	var rt = s.runtime; var h = rt.host
	h.globals[281] = 3; h.globals[128] = 148
	h.pending_actor_starts.append(24)
	for i in 5: s.tick()
	var poly := -1
	for p in rt.info.polygons:
		if p.type == TinselSceneTables.TYPE_TAG and p.id == 374: poly = p.index
	h.control_on = true
	var ctx = rt.interaction.run_poly(poly, TinselInteraction.EV_ACTION)
	for i in 600:
		s.tick()
		if h.conv_active and h.conv_ctx != null and not h.conv_ctx.is_finished(): break
	if not (h.conv_active and h.conv_ctx != null): return "no conversation"
	h.conv_ctx.state = TinselVmContext.State.HALTED # the calculator has been used
	for i in 10: s.tick()
	return "window" if (h.conv_active or h.inventory_open == 3) else "ended"
func _initialize() -> void:
	var a := _run(true); var b := _run(false)
	print("fix on: ", a, " off: ", b)
	print("TEST S40 OK" if a == "ended" and b == "window" else "TEST S40 FAIL")
	quit()
