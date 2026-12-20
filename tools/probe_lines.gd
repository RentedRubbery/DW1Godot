extends SceneTree
func _initialize() -> void:
	var dd := "res://data/DISCWLD"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--data="): dd = a.substr(7)
	var rm := TinselResourceManager.new()
	if not rm.initialize(dd): print("open failed ", rm.errors); quit(1); return
	var bad := 0; var total := 0; var shown := 0
	for fi in rm.handles.entries.size():
		var nm: String = rm.handles.entries[fi].name.to_upper()
		if not nm.ends_with(".SCN") or nm == "DW.SCN": continue
		print("scene ", nm)
		var info := TinselSceneLoader.load_scene_info(rm, fi)
		if info == null: continue
		for p in info.polygons:
			if p.nodes.size() > 1:
				if p.lines.size() != (p.nodes.size() - 1) * 3:
					print(nm, " poly ", p.index, " lines missing"); bad += 1; continue
				for i in p.nodes.size() - 1:
					total += 1
					var x1 := int(p.nodes[i].x); var y1 := int(p.nodes[i].y)
					var x2 := int(p.nodes[i+1].x); var y2 := int(p.nodes[i+1].y)
					var a: int = p.lines[i*3]; var b: int = p.lines[i*3+1]; var c: int = p.lines[i*3+2]
					# candidate: a=y1-y2, b=x2-x1, c=y1*x2-x1*y2 (same as polygon sides)
					var ok: bool = a == y1 - y2 and b == x2 - x1 and c == x1 * y2 - y1 * x2
					if not ok:
						bad += 1
						if shown < 6:
							shown += 1
							print(nm, " poly ", p.index, " line ", i, " nodes ", p.nodes[i], p.nodes[i+1], " abc ", a, ",", b, ",", c)
	print("lines checked ", total, " mismatches ", bad)
	quit(0)
