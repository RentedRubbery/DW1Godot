extends SceneTree
## Dumps the window-frame film (DECINVW), the cursor film and some object icons as PNGs, plus the object table.
##   godot --headless --path . --script res://tools/dump_inventory_art.gd -- --data=<folder> --out=<dir>
func _initialize() -> void:
	var data := ""; var out := "/tmp"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--data="): data = a.substr(7)
		elif a.begins_with("--out="): out = a.substr(6)
	var rm := TinselResourceManager.new()
	rm.initialize(data)
	DirAccess.make_dir_recursive_absolute(out)
	for spec in [["win", 0x4F200], ["cursor", 0x5B79C]]:
		var film := TinselStructs.read_film(rm, spec[1])
		print("ART film ", spec[0], " reels ", film.reels.size(), " rate ", film.frame_rate)
		for i in film.reels.size():
			var pl := TinselReelPlayer.for_film_reel(rm, film, i)
			pl.tick()
			var ps := pl.pieces()
			var sizes := []
			for p in ps: sizes.append("%dx%d at %s" % [p.image.get_width(), p.image.get_height(), p.top_left])
			print("ART   ", spec[0], " reel ", i, ": ", sizes)
			if not ps.is_empty():
				ps[0].image.save_png("%s/%s_%02d.png" % [out, spec[0], i])
	quit()
