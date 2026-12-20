extends SceneTree
## Step 18: the library calls that were missing (TOPPLAY, MOVECURSOR, TRYPLAYSAMPLE, WAITKEY, EFFECTACTOR,
## ENABLEMENU, RESTARTGAME, IDLETIME) and the master script running on as a global process. Needs --data=<folder>.
var fails := 0
var checks := 0
func check(c: bool, msg: String) -> void:
	checks += 1
	if not c:
		fails += 1
		print("FAIL: ", msg)

func _call(rt: TinselSceneRuntime, lib: String, args: Array) -> TinselVmHost.Result:
	var ctx := TinselVmContext.new(PackedByteArray(), "test")
	return rt.host.call_library(ctx, TinselDw1Library.index_of(lib), PackedInt32Array(args))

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
	# --- the calls themselves, in LIBRARY.SCN (its close-up films)
	var rt := TinselSceneRuntime.new()
	rt.start(rm, rm.handles.find_by_name("LIBRARY.SCN"), 1)
	for i in 60: rt.tick()
	var h := rt.host
	_call(rt, "TOPPLAY", [0x118378A4, 80, 50, -1, 0, 0])
	var top := false
	for o in h.objects:
		if o.z >= TinselSceneHost.TOP_Z: top = true
	check(top, "TOPPLAY draws above everything")
	_call(rt, "MOVECURSOR", [123, 45])
	check(h.cursor_warp == Vector2i(123, 45), "MOVECURSOR asks the front end to move the pointer")
	var before := h.stubs_hit.size()
	_call(rt, "TRYPLAYSAMPLE", [6006, 0])
	_call(rt, "ENABLEMENU", [])
	check(h.stubs_hit.size() == before and h.menu_enabled, "TRYPLAYSAMPLE / ENABLEMENU are real calls")
	var r := _call(rt, "WAITKEY", [])
	check(r.wait.is_valid() and not r.wait.call(), "WAITKEY waits")
	h.user_events += 1
	check(r.wait.call(), "WAITKEY ends on a key press")
	h.control_on = true
	h.idle_ticks = 24 * 90
	check(_call(rt, "IDLETIME", []).value == 90, "IDLETIME is in seconds")
	_call(rt, "RESETIDLETIME", [])
	check(h.idle_ticks == 0, "RESETIDLETIME")
	_call(rt, "RESTARTGAME", [])
	check(h.restart_requested, "RESTARTGAME is recorded")
	# --- EFFECTACTOR: DRAGCAGE's effect polygon 11 sets global 349 when the lead (7) walks in
	var rd := TinselSceneRuntime.new()
	rd.start(rm, rm.handles.find_by_name("DRAGCAGE.SCN"), 1)
	for i in 120: rd.tick()
	var lead := rd.host.movers.get_mover(-2)
	var p := rd.info.polygons[11]
	lead.obj_x = (p.cx[0] + p.cx[2]) / 2
	lead.obj_y = (p.cy[0] + p.cy[2]) / 2
	for i in 10: rd.tick()
	check(rd.host.globals[349] == 112, "EFFECTACTOR identifies the lead in an effect polygon (g349=%d)" % rd.host.globals[349])
	# --- the master script keeps running: idle for 5 minutes plays the idle scene
	var sess := TinselSession.new()
	check(sess.start_game(rm), "game starts")
	for i in 72: sess.tick()
	check(sess.runtime.master_ctx != null, "master script is alive after the first NEWSCENE")
	var first := sess.runtime.info.name
	sess.runtime.host.idle_ticks = 301 * 24
	for i in 72: sess.tick()
	check(sess.runtime.info.name != first and sess.runtime.master_ctx != null, "5 minutes idle starts the idle scene (now %s)" % sess.runtime.info.name)
	print("test_step18_libcalls: checks ", checks, ", failures ", fails)
	quit(1 if fails > 0 else 0)
