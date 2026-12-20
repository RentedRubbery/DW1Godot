extends SceneTree
## Step 25: R52 - Rincewind's butterfly-capture film is drawn in front of the drunk. Needs --data=<folder>.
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
	rt.start(rm, rm.handles.find_by_name("PASTPARK.SCN"), 1)
	for i in 500: rt.tick()
	var h := rt.host
	h.play_film(0x1B0296B4, 0, 0)
	for i in 3: rt.tick()
	h.play_film(0x1B028F54, 0, 0)
	for i in 3: rt.tick()
	var drunk := -1
	var rince := -1
	for o in h.draw_list():
		if o.film_handle == 0x1B0296B4 and o.actor_id == 265:
			drunk = o.z
		if o.film_handle == 0x1B028F54 and o.actor_id == 7:
			rince = o.z
	check(drunk >= 0 and rince >= 0, "both films are playing")
	check(rince > drunk, "the capture film (z %d) is in front of the drunk (z %d)" % [rince, drunk])
	print("test_step25_zorder: checks %d, failures %d" % [checks, fails])
	quit(1 if fails > 0 else 0)
