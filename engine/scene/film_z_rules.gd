class_name TinselFilmZRules
extends RefCounted

## Films that the original draws in the wrong order and that a few lines of rule put right (fix S53, TinselFixes.FILM_Z_RULES).
## A rule moves every reel of `film` (keeping their order among themselves) so that reel 0 is just in front of ("above") or
## just behind ("behind") the reel `other_col` of `other`, whenever both are on the screen.

static func table() -> Array:
	return [
		# bug 1: DUNGEON, the crank on the rack with Chucky on it: Rincewind stood on top of the coals (film 318387E0)
		{"scene": "DUNGEON.SCN", "film": 0x31839144, "rel": "behind", "other": 0x318387E0, "other_col": 0},
		# bug 17 / X17: WITCH, the potions (film 4281597C) went behind the table scenery when the wool is used, and "above" it put
		# them in front of Rincewind as he runs past. They are drawn on the very same layer as the table (a "same" rule). That scenery is reel 2
		# (actor 44, the table drawn without the potions) of the wool climb 42816838, and of the two films that share its
		# reels: 42815B34 (coming back from SHEEP) and 42815CD4 (the walk to the exit).
		{"scene": "WITCH.SCN", "film": 0x4281597C, "rel": "same", "other": [0x42816838, 0x42815B34, 0x42815CD4], "other_col": 2},
		# X2B: LIVERY, Rincewind's own reel of the scrubbing films is drawn in front of the Luggage (actor 8) even when the Luggage
		# stands lower on the screen, nearer to us; the Luggage goes in front when it is lower than the reel
		{"scene": "LIVERY.SCN", "film": [0x1400C300, 0x1400C450, 0x1400C218], "rel": "behind_actor", "actor": 8},
		# X5A: CUTPUB, in the troll's film the door on green legs that walks past him (steps 68-88 of reel 0, actor 310) is drawn in
		# front of him (reel 1, actor 131, the standing troll). It goes behind him for those steps only; the other steps of reel 0
		# are his own faces and the scream, which must stay in front.
		{"scene": "CUTPUB.SCN", "film": 0x3B80A5F8, "rel": "reel_behind", "col": 0, "other_col": 1, "from_step": 68, "to_step": 88},
		# bug 16: BARBER, the machine's arm (film 23016264) was hidden behind the patient (film 23016490), leaving a black bar
		{"scene": "BARBER.SCN", "film": 0x23016264, "rel": "above", "other": 0x23016490, "other_col": 0},
	]

static func apply(objects: Array, scene_name: String) -> void:
	for r in table():
		if r["scene"] != scene_name:
			continue
		if r["rel"] == "behind_actor":
			_behind_actor(objects, r)
			continue
		if r["rel"] == "reel_behind":
			var me = null
			var other = null
			for o in objects:
				if o.finished or o.film_handle != r["film"]:
					continue
				if o.column == r["col"]:
					me = o
				elif o.column == r["other_col"]:
					other = o
			if me != null and other != null and me.steps >= int(r.get("from_step", 0)) and me.steps <= int(r.get("to_step", 1000000)) and me.z >= other.z:
				me.z = other.z - 1
			continue
		var mine: Array = []
		var ref = null
		for o in objects:
			if o.finished:
				continue
			if o.film_handle == r["film"]:
				mine.append(o)
			elif o.column == r["other_col"] and (o.film_handle in r["other"] if r["other"] is Array else o.film_handle == r["other"]):
				ref = o
		if mine.is_empty() or ref == null:
			continue
		var first = null
		for o in mine:
			if first == null or o.column < first.column:
				first = o
		if r["rel"] == "behind":
			var top = first
			for o in mine:
				if o.z > top.z:
					top = o
			if top.z >= ref.z:
				var shift: int = ref.z - 1 - top.z
				for o in mine:
					o.z += shift
		elif r["rel"] == "same":
			var shift3: int = ref.z - first.z
			for o in mine:
				o.z += shift3
		else:
			if first.z <= ref.z:
				var shift2: int = ref.z + 1 - first.z
				for o in mine:
					o.z += shift2


## `film`'s reels go just behind actor `actor`'s object (a walker, not a film of the rule) while that object is lower on the screen.
static func _behind_actor(objects: Array, r: Dictionary) -> void:
	var mine: Array = []
	var ref = null
	for o in objects:
		if o.finished:
			continue
		if o.film_handle in r["film"]:
			mine.append(o)
		elif o.actor_id == r["actor"] and not o.is_background:
			ref = o
	if mine.is_empty() or ref == null:
		return
	for o in mine:
		if o.actor_id != 7:
			continue # Rincewind's reel, not the bubbles
		if _bottom(ref) > _bottom(o) and o.z >= ref.z:
			o.z = ref.z - 1

static func _bottom(o) -> int:
	var low := -1000000
	for p in o.player.pieces():
		low = maxi(low, p.top_left.y + p.image.get_height())
	return low
