extends SceneTree
## Usage: godot --headless --path . --script res://tools/dump_film.gd -- --data=<folder> --film=0x09052AB8
func _initialize() -> void:
	var data := ""
	var film_h := -1
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--data="): data = a.substr(7)
		elif a.begins_with("--film="): film_h = a.substr(7).hex_to_int()
	var rm := TinselResourceManager.new()
	if not rm.initialize(data) or film_h < 0:
		print("need --data=<folder> and --film=<hex handle>")
		quit(2); return
	var film := TinselStructs.read_film(rm, film_h)
	if film == null:
		print("not a film: ", rm.errors); quit(1); return
	print("film 0x%08X frate=%d (%d ticks/frame) reels=%d" % [film_h, film.frame_rate, TinselAnimStepper.rate_for_film(film.frame_rate), film.reels.size()])
	for i in film.reels.size():
		var reel := film.reels[i]
		var mi := TinselStructs.read_multi_init(rm, reel.mobj_handle)
		print("reel %d: multi=0x%08X flags=0x%X id=%d pos=(%d,%d) z=%d" % [i, reel.mobj_handle, mi.flags, mi.id, mi.x, mi.y, mi.z])
		print(TinselAnimScript.decode(rm, reel.script_handle).listing())
	rm.free()
	quit()
