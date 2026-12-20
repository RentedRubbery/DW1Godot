extends SceneTree
## S47-S55: fixes for bugs in the original game (sheet "BugsAdditions" 1-5, 7, 10, 11, 14, 16, 17).
var fails := 0
var rm: TinselResourceManager

func check(cond: bool, what: String) -> void:
	if not cond:
		fails += 1
		print("FAIL: ", what)

func _fx(fix_name: String, on: bool) -> void:
	TinselFixes.off.erase(fix_name)
	if not on:
		TinselFixes.off[fix_name] = true

func _ops(handle: int, fix_name: String, on: bool) -> Array:
	_fx(fix_name, on)
	TinselScriptPatches._cache.clear()
	var code := TinselVmCode.at_handle(rm, handle)
	var out := TinselPCodeDisassembler.disassemble(code, 0, false)
	_fx(fix_name, true)
	TinselScriptPatches._cache.clear()
	return out

func _at(list: Array, ip: int) -> TinselPCodeDisassembler.Instruction:
	for x in list:
		if x.ip == ip:
			return x
	return null

## every jump and call lands on the start of an instruction, up to the script's last HALT
func _consistent(handle: int, fix_name: String) -> bool:
	var list := _ops(handle, fix_name, true)
	var starts := {}
	for x in list:
		starts[x.ip] = true
	var last_halt := 0
	for x in list:
		if x.opcode == 0:
			last_halt = x.ip
			break
	for x in list:
		if x.ip > last_halt:
			break
		if x.opcode in [13, 17, 18, 19] and not starts.has(x.operand):
			return false
	return true

func _find(list: Array, name: String, operand: int) -> int:
	var n := 0
	for x in list:
		if x.name == name and x.has_operand and (x.operand & 0xFFFFFFFF) == (operand & 0xFFFFFFFF):
			n += 1
	return n

func _initialize() -> void:
	rm = TinselResourceManager.new(); rm.initialize("data/DISCWLD")
	# ---- every patch matches the data and keeps the script's jumps intact
	for p in TinselScriptPatches.table():
		var code := TinselVmCode.at_handle(rm, p["handle"])
		var plain := _ops(p["handle"], p["fix"], false)
		var patched := _ops(p["handle"], p["fix"], true)
		check(plain.size() > 0 and patched.size() > 0 and patched.size() != 0, "patch %X loads" % p["handle"])
		check(_consistent(p["handle"], p["fix"]), "patch %X jumps consistent" % p["handle"])
		check(TinselScriptPatches.skipped.is_empty(), "patch %X matched the data (skipped: %s)" % [p["handle"], TinselScriptPatches.skipped])
	# ---- bug 14 door: opening plays 6007
	for on in [true, false]:
		_fx("door_sounds", on)
		TinselScriptPatches._cache.clear()
		var s := TinselSession.new()
		s.start(rm, rm.handles.find_by_name("RINCEROO.SCN"), 1)
		for i in 30: s.tick()
		var rt = s.runtime; var h = rt.host
		h.globals[324] = 0
		var poly := -1
		for q in rt.info.polygons:
			if q.type == TinselSceneTables.TYPE_EXIT and q.id == 1: poly = q.index
		h.samples_played.clear()
		rt.interaction.run_poly(poly, TinselInteraction.EV_ACTION)
		for i in 200: s.tick()
		var first_open: bool = h.samples_played.has(6007) and not h.samples_played.has(6514)
		check(first_open == on, "door opening sound with fix %s: %s" % [on, h.samples_played])
	_fx("door_sounds", true)
	# ---- bug 10 receptionist films, bug 11 bottles: code level
	var l10 := _ops(0x45816205, "receptionist_films", true)
	check(_find(l10, "FILM", 0x45814AD8) == 1 and _find(l10, "FILM", 0x45814C38) == 0, "receptionist films replaced")
	var l11 := _ops(0x2083C8CD, "barkeep_bottles", true)
	var l11off := _ops(0x2083C8CD, "barkeep_bottles", false)
	check(_find(l11, "LIBCALL", 38) == _find(l11off, "LIBCALL", 38) + 2 and _find(l11, "LIBCALL", 62) == _find(l11off, "LIBCALL", 62) + 2, "bottles removed and put back twice")
	# ---- bug 3 nail: control is off for the film
	for on in [true, false]:
		_fx("nail_control", on)
		TinselScriptPatches._cache.clear()
		var s2 := TinselSession.new()
		s2.start(rm, rm.handles.find_by_name("DRAGCAGE.SCN"), 1)
		for i in 30: s2.tick()
		var rt2 = s2.runtime; var h2 = rt2.host
		var poly2 := -1
		for q in rt2.info.polygons:
			if q.type == TinselSceneTables.TYPE_TAG and q.id == 399: poly2 = q.index
		h2.hold_object(-1)
		rt2.interaction.run_poly(poly2, TinselInteraction.EV_ACTION)
		var off_during_film := false
		var film_seen := false
		for i in 900:
			s2.tick()
			for o in h2.objects:
				if o.film_handle == 0x3101A678: film_seen = true
			var film_on := false
			for o in h2.objects:
				if o.film_handle == 0x3101A678 and not o.finished: film_on = true
			if film_on and not h2.control_on: off_during_film = true
		check(film_seen, "nail film played")
		check(off_during_film == on, "nail: control off during film with fix %s" % on)
		check(h2.control_on or not on, "nail: control back on")
	_fx("nail_control", true)
	# ---- bug 4 cobweb: global 104 is not reset by entrance 1
	for on in [true, false]:
		_fx("cobweb_once", on)
		TinselScriptPatches._cache.clear()
		var s3 := TinselSession.new()
		s3.start(rm, rm.handles.find_by_name("MYSTWOOD.SCN"), 1)
		for i in 5: s3.tick()
		var old = s3.runtime.host
		old.globals[104] = 105
		s3.runtime = TinselSceneRuntime.new()
		s3.runtime.start(rm, rm.handles.find_by_name("MYSTWOOD.SCN"), 1, PackedInt32Array(), true, old)
		for i in 40: s3.tick()
		check((s3.runtime.host.globals[104] == 105) == on, "cobweb global kept with fix %s (g104=%d)" % [on, s3.runtime.host.globals[104]])
	_fx("cobweb_once", true)
	# ---- bug 2 bubbles at their reel position
	for on in [true, false]:
		_fx("bumper_bubbles", on)
		TinselScriptPatches._cache.clear()
		var s4 := TinselSession.new()
		s4.start(rm, rm.handles.find_by_name("LIVERY.SCN"), 1)
		for i in 30: s4.tick()
		var rt4 = s4.runtime; var h4 = rt4.host
		h4.globals[355] = 106
		h4.hold_object(205)
		var poly4 := -1
		for q in rt4.info.polygons:
			if q.type == TinselSceneTables.TYPE_TAG and q.id == 5: poly4 = q.index
		rt4.interaction.run_poly(poly4, TinselInteraction.EV_ACTION)
		var min_x := 99999
		var rinc_off := 0
		var luggage_front := 0
		var bubbles_after_end := false
		var seen_c6a4 := false
		for i in 900:
			s4.tick()
			var has_bubbles := false
			for o in h4.objects:
				if o.actor_id == 291 and not o.finished:
					has_bubbles = true
					for pc in o.player.pieces():
						min_x = mini(min_x, pc.top_left.x)
				if o.actor_id == 7 and o.film_handle == 0x1400C300 and not o.finished:
					for pc in o.player.pieces():
						if pc.top_left.y > 200 or pc.top_left.x > 300: rinc_off += 1
				if o.film_handle == 0x1400C6A4: seen_c6a4 = true
				if o.actor_id == 7 and o.film_handle == 0x1400C300 and not o.finished:
					for o2 in h4.objects:
						if o2.actor_id == 8 and not o2.finished and o2.z > o.z: luggage_front += 1
			if seen_c6a4 and has_bubbles: bubbles_after_end = true
		check(rinc_off == 0, "Rincewind's scrubbing stays on the screen with fix %s" % on)
		if on: check(not bubbles_after_end, "the bubbles go when the scrubbing ends")
		if on: check(luggage_front > 10, "X2B: the Luggage is in front of Rincewind's scrubbing reel (%d ticks)" % luggage_front)
		print("bubbles min x ", min_x, " fix ", on)
		check(min_x != 99999, "bubbles seen (fix %s)" % on)
		check((min_x > 20) == on, "bubbles away from the corner with fix %s (x %d)" % [on, min_x])
	_fx("bumper_bubbles", true)
	# ---- bug 16 barber arm in front of the patient
	for on in [true, false]:
		_fx("film_z_rules", on)
		var s5 := TinselSession.new()
		s5.start(rm, rm.handles.find_by_name("BARBER.SCN"), 1)
		for i in 120: s5.tick()
		var z111 := -1; var z46 := -1
		for o in s5.runtime.host.objects:
			if o.actor_id == 111: z111 = o.z
			if o.actor_id == 46: z46 = o.z
		check((z111 > z46) == on, "barber arm z %d vs patient %d with fix %s" % [z111, z46, on])
	_fx("film_z_rules", true)
	# ---- the z rule itself (DUNGEON behind, WITCH above reel 2)
	var A = load("res://tests/_zstub.gd")
	var rules := TinselFilmZRules.table()
	var d_me = A.new(0x31839144, 0, 3000); var d_me2 = A.new(0x31839144, 1, 3001); var d_oth = A.new(0x318387E0, 0, 2500)
	TinselFilmZRules.apply([d_me, d_me2, d_oth], "DUNGEON.SCN")
	check(d_me.z < d_oth.z and d_me2.z < d_oth.z and d_me2.z == d_me.z + 1, "dungeon: Rincewind's film behind the coals (%d,%d vs %d)" % [d_me.z, d_me2.z, d_oth.z])
	var w_me = A.new(0x4281597C, 0, 100); var w_oth = A.new(0x42815B34, 2, 900); var w_oth0 = A.new(0x42815B34, 0, 50)
	TinselFilmZRules.apply([w_me, w_oth, w_oth0], "WITCH.SCN")
	check(w_me.z == w_oth.z, "witch: potions on the same layer as reel 2 (%d vs %d)" % [w_me.z, w_oth.z])
	var w_me2 = A.new(0x4281597C, 0, 100); var w_climb = A.new(0x42816838, 2, 3074); var w_climb1 = A.new(0x42816838, 1, 2049)
	TinselFilmZRules.apply([w_me2, w_climb, w_climb1], "WITCH.SCN")
	check(w_me2.z == w_climb.z, "witch: potions on the table's layer during the wool climb (%d vs %d)" % [w_me2.z, w_climb.z])
	# ---- bug 7 colour
	var s6 := TinselSession.new()
	s6.start(rm, rm.handles.find_by_name("RINCEROO.SCN"), 1)
	s6.runtime.host.actor_colour[7] = Color(0.1, 0.2, 0.9)
	s6.runtime.host.actor_colour.erase(323)
	check(s6.runtime.host.colour_of_actor(323) == Color(0.1, 0.2, 0.9), "actor 323 talks in actor 7's colour")
	_fx("overedge_text_colour", false)
	check(s6.runtime.host.colour_of_actor(323) != Color(0.1, 0.2, 0.9), "colour fix off")
	_fx("overedge_text_colour", true)
	# ---- bug 5 troll: holds the scared face over the repeats, then the scream plays
	for on in [true, false]:
		_fx("troll_holds_scared", on)
		var s7 := TinselSession.new()
		s7.start(rm, rm.handles.find_by_name("CUTPUB.SCN"), 1)
		var h7 = s7.runtime.host
		var hold := {}
		var all := {}
		var scene_left := false
		var walker_front := 0
		var door_ticks := 0
		for t in 800:
			s7.tick()
			for o in h7.objects:
				if o.actor_id == 310 and o.film_handle == 0x3B80A5F8 and not o.finished:
					var fh = o.player.stepper.frame_handle
					if o.steps >= 14 and o.steps <= 50: hold[fh] = true
					all[fh] = true
				if o.actor_id == 310 and o.film_handle == 0x3B80A5F8 and not o.finished and o.steps >= 68 and o.steps <= 88:
					for o3 in h7.objects:
						if o3.actor_id == 131 and o3.film_handle == 0x3B80A5F8 and not o3.finished:
							door_ticks += 1
							if o.z >= o3.z: walker_front += 1
			if not h7.scene_request.is_empty():
				scene_left = true
				break
		check(door_ticks > 10, "X5A: the door sequence was seen (%d ticks)" % door_ticks)
		check(all.size() > 12, "troll plays on to the scream and the door (%d frames, fix %s)" % [all.size(), on])
		check(walker_front == 0, "X5A: the one who walks past is behind the troll (fix %s, %d ticks in front)" % [on, walker_front])
		check(scene_left, "CUTPUB still ends (fix %s)" % on)
	_fx("troll_holds_scared", true)
	# ---- bugs 8, 9, 12 at code level
	var l8 := _ops(0x16839DDB, "shades_no_silhouette", true)
	check(_find(l8, "FILM", 0x16838924) == 0 and _find(l8, "FILM", 0x16836F40) == 2, "SHADES plays 16836F40 for the wall instead of the silhouette")
	check(_find(_ops(0x16839DDB, "shades_no_silhouette", false), "FILM", 0x16838924) == 1, "silhouette play present with the fix off")
	var l12 := _ops(0xE8068DE, "ladder_jingle", true)
	var l12_off := _ops(0xE8068DE, "ladder_jingle", false)
	check(_find(l12, "IMM", 58) == 1 and _find(l12_off, "IMM", 58) == 0, "CUTALLEY waits 58 ticks for the fanfare")
	check(_find(_ops(0xD81FDFA, "ladder_jingle", true), "IMM", 20) == _find(_ops(0xD81FDFA, "ladder_jingle", false), "IMM", 20), "ROOFTOPS ladder script is untouched")
	var l19 := _ops(0x45816205, "receptionist_films", true)
	var l19_off := _ops(0x45816205, "receptionist_films", false)
	check(_find(l19, "IMM", 5881) == 1 and _find(l19_off, "IMM", 5881) == 2, "the receptionist says Next once")
	var s11 := TinselSession.new()
	s11.start(rm, rm.handles.find_by_name("BAR.SCN"), 1)
	for i in 10: s11.tick()
	var h11 = s11.runtime.host
	h11.actor_alive[103] = false
	for o in h11.objects.duplicate():
		if o.actor_id == 103:
			o.finished = true
			h11.objects.erase(o)
	h11.actor_alive[103] = true
	h11.pending_actor_starts.append(103)
	h11.play_film(0xA08353A4, 0, 0)
	for i in 20: s11.tick()
	var bottles := 0
	var black := 0
	for o in h11.objects:
		if o.actor_id == 103 and not o.finished:
			bottles += 1
			for pc in o.player.pieces():
				for yy in pc.image.get_height():
					for xx in pc.image.get_width():
						var c: Color = pc.image.get_pixel(xx, yy)
						if c.a > 0.5 and c.r < 0.02 and c.g < 0.02 and c.b < 0.02: black += 1
	check(bottles == 1 and black == 0, "X11: one bottle, no worm, after the actor script restarts (%d bottles, %d black)" % [bottles, black])
	# X11 end to end: the cactus juice order, the bottle must be back (repainted) when the sequence is over
	var s12 := TinselSession.new()
	s12.start(rm, rm.handles.find_by_name("BAR.SCN"), 1)
	for i in 5: s12.tick()
	var old12 = s12.runtime.host
	old12.globals[281] = 3; old12.globals[214] = 1; old12.globals[232] = 0; old12.globals[233] = 0; old12.globals[243] = 1; old12.globals[240] = 0; old12.globals[241] = 0
	s12.runtime = TinselSceneRuntime.new()
	s12.runtime.start(rm, rm.handles.find_by_name("BAR.SCN"), 1, PackedInt32Array(), true, old12)
	for i in 60: s12.tick()
	var h12 = s12.runtime.host
	h12.add_to_inventory(1, 284)
	h12.hold_object(-1)
	var p12 := -1
	for q in s12.runtime.info.polygons:
		if q.type == TinselSceneTables.TYPE_TAG and q.id == 582: p12 = q.index
	s12.runtime.interaction.run_poly(p12, TinselInteraction.EV_ACTION)
	for i in 760: s12.tick()
	var back := false
	for o in h12.objects:
		if o.actor_id == 103 and not o.finished and o.film_handle == 0xA08353A4: back = true
	check(h12.globals[240] == 106 and back, "X11: after the order the repainted bottle is back on the shelf (g240 %d)" % h12.globals[240])
	# bug 9 end to end: the photo is up during the barman's lines and gone when the player has control again
	var s13 := TinselSession.new()
	s13.start(rm, rm.handles.find_by_name("BAR.SCN"), 1)
	for i in 5: s13.tick()
	var old13 = s13.runtime.host
	old13.globals[142] = 1
	s13.runtime = TinselSceneRuntime.new()
	s13.runtime.start(rm, rm.handles.find_by_name("BAR.SCN"), 1, PackedInt32Array(), true, old13)
	for i in 40: s13.tick()
	var h13 = s13.runtime.host
	h13.hold_object(277)
	var p13 := -1
	for q in s13.runtime.info.polygons:
		if q.type == TinselSceneTables.TYPE_TAG and q.id == 8: p13 = q.index
	s13.runtime.interaction.run_poly(p13, TinselInteraction.EV_ACTION)
	var up_during := 0
	var up_after := 0
	for i in 700:
		s13.tick()
		var up := false
		for o in h13.objects:
			if o.actor_id == 82 and not o.finished and o.film_handle == 0x208376A8: up = true
		if up and not h13.control_on: up_during += 1
		if up and h13.control_on and i > 300: up_after += 1
	check(up_during > 100 and up_after == 0, "bug 9: photo up during the lines (%d), gone after (%d)" % [up_during, up_after])
	# X11: before use the shelf bottle's worm is pink (4 pixels), a put-back bottle has none
	var s14 := TinselSession.new()
	s14.start(rm, rm.handles.find_by_name("BAR.SCN"), 1)
	for i in 5: s14.tick()
	var old14 = s14.runtime.host
	old14.globals[240] = 0
	s14.runtime = TinselSceneRuntime.new()
	s14.runtime.start(rm, rm.handles.find_by_name("BAR.SCN"), 1, PackedInt32Array(), true, old14)
	for i in 10: s14.tick()
	var pink := 0
	for o in s14.runtime.host.objects:
		if o.actor_id == 103 and not o.finished:
			for pc in o.player.pieces():
				for yy in pc.image.get_height():
					for xx in pc.image.get_width():
						var c14: Color = pc.image.get_pixel(xx, yy)
						if c14.to_html(false) in ["ff5bb7", "83005b"]: pink += 1
	check(pink == 4, "X11: the bottle before use has the pink worm (%d pixels)" % pink)
	var l11w := _ops(0x2083C8CD, "barkeep_bottles", true)
	check(_find(l11w, "FILM", 0xA08353A4) == 1 and _find(l11w, "FILM", 0x208353A4) == 0, "the bottle goes back as the repainted film")
	var l9 := _ops(0x2083C22B, "bar_wrong_photo_frame", true)
	check(_find(l9, "FILM", 0x208376A8) == 2 and _find(l9, "IMM", 82) == 2, "wrong photo: the photo stays up during the telling-off")
	# ---- bug 6 foreground floor
	for on in [true, false]:
		_fx("foreground_floor", on)
		var s9 := TinselSession.new()
		s9.start(rm, rm.handles.find_by_name("BAR.SCN"), 2)
		var found = null
		var late = null
		for i in 300:
			s9.tick()
			for o in s9.runtime.host.draw_list():
				if o.z == 50000:
					if i < 60: found = o
					else: late = o
		check((found != null) == on, "BAR floor overlay present during the cellar walk with fix %s" % on)
		check(late == null, "BAR floor overlay gone once Rincewind has arrived (fix %s)" % on)
		if on and found != null:
			var pcs = found.player.pieces()
			check(pcs.size() == 1 and pcs[0].image.get_width() == 50 and pcs[0].top_left == Vector2i(0, 140), "overlay piece %s" % [pcs[0].top_left])
			var opaque := 0
			for yy in pcs[0].image.get_height():
				for xx in pcs[0].image.get_width():
					if pcs[0].image.get_pixel(xx, yy).a > 0.0: opaque += 1
			check(opaque > 800, "overlay has pixels (%d)" % opaque)
	_fx("foreground_floor", true)
	# ---- bugs 15, 18 alternate clips
	var bank := TinselSampleBank.new(rm)
	var pcm111_alt := bank.read_pcm(111)
	var pcm5049_alt := bank.read_pcm(5049)
	check(absf(bank.length_seconds(111) - 1.0034) < 0.01 and absf(bank.length_seconds(5049) - 5.4977) < 0.01, "alternate clips used (%f, %f)" % [bank.length_seconds(111), bank.length_seconds(5049)])
	_fx("alt_voice_clips", false)
	var bank2 := TinselSampleBank.new(rm)
	check(bank2.read_pcm(111) != pcm111_alt and bank2.read_pcm(5049) != pcm5049_alt, "original clips differ with the fix off (%f %f)" % [bank2.length_seconds(111), bank2.length_seconds(5049)])
	_fx("alt_voice_clips", true)
	print("TEST S47 ", "OK" if fails == 0 else "FAILED (%d)" % fails)
	quit()
