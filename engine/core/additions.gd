class_name TinselAdditions
extends RefCounted

## The "additions" layer: things that were never in the original game, added on purpose (see docs/ADDITIONS.md).
## Unlike TinselFixes nothing here repairs a mistake. Every addition has a name and can be switched off, and
## `enabled = false` gives the original game. Nothing is stored: pictures are drawn from a few lines of rules at run time.

static var enabled := true
## name -> true. The hint sheet is parked (switched off) until the hint design is settled: erase "hint_sheet" to bring it back.
static var off: Dictionary = {"hint_sheet": true}

static func on(addition_name: String) -> bool:
	return enabled and not off.has(addition_name)

## Addition 5 (sheet BugsAdditions): a fig leaf on Rincewind in CITYGATE's hero calculator.
## Frame index = 4*g90 (posing pouch) + 2*g93 (sword) + g91 (spell book); the calculator plays one of eight films.
## Spell book + sword and no pouch is film 0x0B8153B8: both hands are busy, so nothing covers him.
const HERO_LEAF := "hero_leaf"
const HERO_LEAF_FILM := 0x0B8153B8
## What covers him: "pouch" = Rincewind's own money pouch (inventory object 284, icon film 0x0080B104), decoded from the data at run time;
## "leaf" = a small green fig leaf drawn from the rules below.
static var hero_cover := "pouch"
const HERO_POUCH_ICON_FILM := 0x0080B104
const HERO_POUCH_X := 31 ## top-left of the pouch icon (19 x 20 px) in his picture, centred on the posing pouch's spot
const HERO_POUCH_Y := 63
const HERO_LEAF_X := 34 ## top-left of the leaf inside Rincewind's picture (65 x 113 px); the posing pouch sits at x 29-47, y 63-76
const HERO_LEAF_Y := 66
const HERO_LEAF_ART := [
	"....o....",
	"...ovo...",
	"..ogvgo..",
	".oghvggo.",
	".oghvggo.",
	".oggvggo.",
	".oggvggo.",
	"..ogvgo..",
	"...ovo...",
	"....o....",
]

## Draws the leaf into `im` (a copy of Rincewind's picture). Colours: dark green outline, green fill, light and dark veins.
static func paint_hero_leaf(im: Image) -> void:
	var colours := {
		"o": Color8(0x14, 0x40, 0x0c), "g": Color8(0x3f, 0x9a, 0x2a),
		"h": Color8(0x6f, 0xc8, 0x4a), "v": Color8(0x24, 0x6e, 0x18),
	}
	for row in HERO_LEAF_ART.size():
		var line: String = HERO_LEAF_ART[row]
		for col in line.length():
			var ch := line[col]
			if ch == ".":
				continue
			var x := HERO_LEAF_X + col
			var y := HERO_LEAF_Y + row
			if x >= 0 and y >= 0 and x < im.get_width() and y < im.get_height():
				im.set_pixel(x, y, colours[ch])

## Pastes Rincewind's own money pouch (the inventory icon, passed in as `icon`) over the same spot, with its transparent edges.
static func paint_hero_pouch(im: Image, icon: Image) -> void:
	var ic := icon.duplicate()
	ic.convert(Image.FORMAT_RGBA8)
	im.blend_rect(ic, Rect2i(0, 0, ic.get_width(), ic.get_height()), Vector2i(HERO_POUCH_X, HERO_POUCH_Y))


## ===== Addition 1: the third dungeon cell (DUNGEON.SCN) =====
const FIRST_NEW_TEXT_ID := 900000 ## the game's own text ids stop far below this
const DUNGEON_CELL_LABEL := "dungeon_cell"
const VIRTUAL_SCRIPT_BASE := 0xF0000000 ## "handles" that point at scripts we build in memory instead of at the game's files
const CELL_SCRIPT := 0xF0000001

## New words. The matching voice lines are <id>.wav files in the alternate_voice_clips folder (8-bit mono 22050 Hz).
const EXTRA_TEXT := {
	900001: "Hello.",
	900002: "Distributing video game assets\nwithout explicit permission from\nthe rights holders.",
	900003: "I mean, can you believe it?\nThe game is over 30 years old!",
}

## Who the voice in the cell is. The actor number picks the text colour. Real ones in this room: 207 Sleazy Guy, 203 Fool, 204 Chucky, 202 Torturer, 117 Thief.
## A number the game does not use (9000) can be given its own colour in EXTRA_ACTOR_COLOURS.
const CELL_SPEAKER := 9000 ## a brand-new actor number (the game's own go up to a few hundred), so it can have its own colour

## Text colours for actors we invented. Red, green, blue each 0-255.
const EXTRA_ACTOR_COLOURS := {
	9000: Color8(190, 110, 255), # the voice in the third cell (a purple placeholder: change to taste)
}

static func extra_actor_colour(actor: int) -> Variant:
	if EXTRA_ACTOR_COLOURS.has(actor) and on(DUNGEON_CELL_LABEL):
		return EXTRA_ACTOR_COLOURS[actor]
	return null

## ===== The title screen's "Press F1 for Menu." (text id 5971) now says what is true: the menu opens on any key or click (and Esc is the menu in the game).
const TITLE_MENU_TEXT := "title_menu_text"
const TITLE_MENU_TEXT_ID := 5971
const TITLE_MENU_TEXT_NEW := "Press Any Key for Menu."

static func extra_text(id: int) -> Variant:
	if id == TITLE_MENU_TEXT_ID and on(TITLE_MENU_TEXT) and on(TITLE_MENU):
		return TITLE_MENU_TEXT_NEW
	if id >= FIRST_NEW_TEXT_ID and on(DUNGEON_CELL_LABEL) and EXTRA_TEXT.has(id):
		return EXTRA_TEXT[id]
	return null

## Called once when a scene has been read from the game files and before anything runs.
static func apply_scene(info: TinselSceneInfo) -> void:
	TinselHints.note_scene(info.name) # hint sheet: our own "visited" flag per scene
	if info.name.to_upper() == "FINALE.SCN" and on(SWEAR_EGG):
		_apply_swear(info)
	if info.name.to_upper() == "SQUARE.SCN" and on(WORM_SPOT):
		_apply_worm_tag(info)
	if info.name.to_upper() == "DUNGEON.SCN" and on(DUNGEON_CELL_LABEL):
		var p := TinselSceneTables.Polygon.new()
		p.index = info.polygons.size()
		p.type = TinselSceneTables.TYPE_TAG
		p.cx = PackedInt32Array([526, 547, 553, 526])
		p.cy = PackedInt32Array([74, 108, 161, 158])
		p.tag_x = 540
		p.tag_y = 100
		p.tag_text = 4967 ## the game's own word "Cell"
		p.node_x = 535 ## where Rincewind walks to
		p.node_y = 168
		p.id = 600
		p.script_handle = CELL_SCRIPT
		p.compute_derived()
		info.polygons.append(p)

## The script for a handle we invented, or an empty array.
static func virtual_script(handle: int) -> PackedByteArray:
	if handle == CELL_SCRIPT and on(DUNGEON_CELL_LABEL):
		return _cell_script()
	if handle == GOODBYE_SCRIPT and on(GOODBYE_QUIT):
		return _goodbye_script()
	if handle == SWEAR_SCRIPT and on(SWEAR_EGG):
		TinselAchievements.queue(TinselAchievements.E_SWEAR) # the egg has been set off
		return _swear_script()
	if handle == CREDITS_SAY_SCRIPT and on(CREDITS_SEQ):
		return _credits_say_script()
	if handle >= SWEAR_SPOT_SCRIPT and handle < SWEAR_SPOT_SCRIPT + 5 and on(SWEAR_EGG):
		return _swear_spot_script(handle - SWEAR_SPOT_SCRIPT)
	return PackedByteArray()

## Reads (event 0), walks (1), uses (2) and looks (3). Same shape as the game's own tag scripts.
static func _cell_script() -> PackedByteArray:
	var a := TinselAsm.new()
	a.alloc(1)
	a.libcall(31) # EVENT: which kind of click is this?
	# event 0: the pointer is over it -> show its name
	a.when(0)
	a.imm(0)
	a.libcall(55) # PRINTTAG
	a.end_when()
	# event 1: walk to it
	a.when(1)
	a.walk_to_tag()
	a.end_when()
	# event 2: use it - the conversation
	a.when(2)
	a.walk_to_tag()
	a.control(false) # lock the player out for the whole conversation (as the game's own cells do around theirs)
	a.escon() # Escape may skip it
	a.say_lead(291) # Rincewind: "Um... Hello?"                  (the game's own line)
	a.say_actor(CELL_SPEAKER, 540, 100, 900001) # new line
	a.say_lead(1374) # Rincewind: "What are you doing in there?"   (the game's own line)
	a.say_actor(CELL_SPEAKER, 540, 100, 900002) # new line
	a.say_actor(CELL_SPEAKER, 540, 100, 900003) # new line
	a.say_lead(347) # Rincewind: "Hmmmm - yes, yes, I see..."    (the game's own line)
	a.say_lead(2045) # Rincewind: "Right - well, carry on!"       (the game's own line)
	a.escoff()
	a.control(true) # hand control back
	a.end_when()
	# event 3: look
	a.when(3)
	a.walk_to_tag()
	a.say_lead(4974)
	a.end_when()
	a.finish()
	return a.bytes()


## ===== Addition: a more visible mallet (SHEEP.SCN) =====
const MALLET_COLOUR := "mallet_colour" ## the switch name
const MALLET_BITS := 0x48812EE6 ## the mallet's pixel data (image #286 in the Discovery Tool; film 0x488162AC shows it)
const MALLET_PALETTE := 0x48812F18 ## its palette: the four browns/black below are what it holds

## The mallet's original colours, and what each becomes. The main brown is the one you asked for (131,83,0).
const MALLET_MAIN := Color8(91, 47, 0)
const MALLET_MID := Color8(139, 75, 0)
const MALLET_LIGHT := Color8(183, 119, 0)
const MALLET_NEW_MAIN := Color8(131, 83, 0)
const MALLET_NEW_SHADOW := Color8(92, 56, 0) ## main brown on the sides facing away from the light (bottom right)
const MALLET_NEW_LIT := Color8(166, 108, 8) ## main brown on the sides facing the light (top left)
const MALLET_NEW_MID := Color8(178, 114, 0)
const MALLET_NEW_LIGHT := Color8(232, 168, 40)

static func _same(c: Color, o: Color) -> bool:
	return c.r8 == o.r8 and c.g8 == o.g8 and c.b8 == o.b8

## Called by the image decoder for the mallet only. `raw` holds each pixel's palette index (1.. ; 0 = black or nothing), `pixels` is RGBA
## that is rewritten here. A palette-lit scene still works: each new colour is scaled by how much the scene's palette dims the original.
static func shade_mallet(rm: TinselResourceManager, w: int, h: int, pixels: PackedByteArray, raw: PackedByteArray, lut: PackedByteArray) -> void:
	var canon := TinselStructs.read_palette(rm, MALLET_PALETTE)
	if canon == null:
		return
	var kind := PackedByteArray() # per pixel: 0 none/outline, 1 main, 2 mid, 3 light
	kind.resize(w * h)
	for i in w * h:
		var v := raw[i]
		if pixels[i * 4 + 3] == 0 or v == 0 or v > canon.colors.size():
			continue
		var c: Color = canon.colors[v - 1]
		if _same(c, MALLET_MAIN):
			kind[i] = 1
		elif _same(c, MALLET_MID):
			kind[i] = 2
		elif _same(c, MALLET_LIGHT):
			kind[i] = 3
	for y in h:
		for x in w:
			var i := y * w + x
			var k := kind[i]
			if k == 0:
				continue
			var tone := MALLET_NEW_MAIN
			if k == 1:
				var lit := 0
				var dark := 0
				for d in [Vector2i(-1, 0), Vector2i(0, -1), Vector2i(-1, -1)]: # up and left of this pixel
					if kind[_at(w, h, x + d.x, y + d.y)] == 0:
						lit += 1
				for d in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]: # down and right
					if kind[_at(w, h, x + d.x, y + d.y)] == 0:
						dark += 1
				if dark > lit:
					tone = MALLET_NEW_SHADOW
				elif lit > dark:
					tone = MALLET_NEW_LIT
			elif k == 2:
				tone = MALLET_NEW_MID
			else:
				tone = MALLET_NEW_LIGHT
			# scale by how much this scene's palette has dimmed the original colour of this pixel (1.0 normally)
			var v := raw[i]
			var orig: Color = canon.colors[v - 1]
			var ratio := 1.0
			if orig.r8 > 0:
				ratio = float(lut[v * 3]) / float(orig.r8)
			pixels[i * 4] = clampi(roundi(tone.r8 * ratio), 0, 255)
			pixels[i * 4 + 1] = clampi(roundi(tone.g8 * ratio), 0, 255)
			pixels[i * 4 + 2] = clampi(roundi(tone.b8 * ratio), 0, 255)

## Index of (x, y) in the kind grid, or 0's index-safe "outside" (an out-of-range neighbour counts as outside the mallet).
static func _at(w: int, h: int, x: int, y: int) -> int:
	if x < 0 or y < 0 or x >= w or y >= h:
		return 0 # pixel 0 is a corner and is never part of this mallet (checked by the test), so it reads as "outside"
	return y * w + x


## ===== Addition 13: Rincewind says goodbye when you quit from the menu =====
const GOODBYE_QUIT := "goodbye_quit" ## the switch name
const GOODBYE_SCRIPT := 0xF0000002
## All Rincewind's own lines (each has a recording): 3575 "Look - I'll just go and stand over here, then - All right?",
## 3577 "Well, goodbye.", 3581 "Well I'll just move along then, shall I? Fine.", 3583 "Well, I'll catch you later, then.",
## 3584 "Right - well, don't be a stranger. Cheers!", 2224 "Right you are, then!", 2241 "Ah - jolly good. Carry on.",
## 2237 "If you'll excuse me, I believe I'm needed somewhere else..."
const GOODBYE_LINES := [3575, 3577, 3581, 3583, 3584, 2224, 2241, 2237]
static var goodbye_line := 0 ## the line chosen for this quit (read when the script is built)
static var _last_goodbye := 0
static var _rng := RandomNumberGenerator.new()

## Picks a goodbye at random, never the same one twice in a row, and remembers it for the script.
static func pick_goodbye() -> int:
	_rng.randomize()
	var choices: Array = GOODBYE_LINES.filter(func(id): return id != _last_goodbye)
	goodbye_line = choices[_rng.randi_range(0, choices.size() - 1)]
	_last_goodbye = goodbye_line
	return goodbye_line

static func _goodbye_script() -> PackedByteArray:
	var a := TinselAsm.new()
	a.alloc(1)
	a.escon() # Escape (or a click) skips the line
	a.say_lead(goodbye_line)
	a.escoff()
	a.finish()
	return a.bytes()


## ===== Addition 8: the swear easter egg (FINALE.SCN), from the PlayStation version's FINALE scripts =====
## The PSX scripts keep a counter (its global 84). Five tiny hidden hotspots sit on the crowd picture. ACTION (double-click) on spot 1,
## 2, 3, 4 in that order (the left eye then the right eye of the first character, then of the second; anything else done to them
## resets it), then LOOK (right-click) at spot 5, which now reads "Fascinating...": Rincewind faces the front and says text 5931.
## Hovering the spot you need next shows no name at all (the "Crowd" label disappears); every other time they read "Crowd".
## The positions are the real ones, read from the PlayStation FINALE.SCN's polygon table (five one-pixel TAG polygons, ids 31-35,
## stored first in the table). Press H in PlayScene to see them.
const SWEAR_EGG := "swear_egg" ## the switch name
const SWEAR_SCRIPT := 0xF0000003 ## the egg itself (Rincewind's line)
const SWEAR_SPOT_SCRIPT := 0xF0000010 ## + 0..4: the hover scripts of the five spots
const SWEAR_LINE := 5931 ## "I want to be the first person in a game to say #$%&*." (it has a recording)
const SWEAR_STEPS := [601, 602, 603, 604] ## tag ids of the four ACTION spots
const SWEAR_FINAL := 605 ## tag id of the LOOK spot
## Scene positions (x, y) of the five one-pixel spots, in order: first character left eye, right eye; second character left eye,
## right eye; the LOOK spot. Read from the PSX FINALE.SCN (polygons 0-4: corners all equal, tag text 4287 "Crowd", the last one text 3).
const SWEAR_SPOTS := [Vector2i(338, 123), Vector2i(344, 123), Vector2i(362, 108), Vector2i(368, 108), Vector2i(234, 127)]
const SWEAR_SPOT_SIZE := 0 ## a single pixel: all four corners are the same point, as on the PSX
static var swear_state := 0 ## how many steps in a row have been done

## Adds the five spots to FINALE (ahead of all the other tags, so they are found first). Called when the scene has been read.
static func _apply_swear(info: TinselSceneInfo) -> void:
	var at := -1 # where the spots go: before every other tag, because the first tag found at a point wins and tag 593 covers the whole scene
	var crowd: TinselSceneTables.Polygon = null
	for i in info.polygons.size():
		var q: TinselSceneTables.Polygon = info.polygons[i]
		if at < 0 and q.type == TinselSceneTables.TYPE_TAG:
			at = i
		if q.type == TinselSceneTables.TYPE_TAG and q.id == 533:
			crowd = q
	if crowd == null or at < 0:
		return
	for n in 5:
		var sp: Vector2i = SWEAR_SPOTS[n]
		var p := TinselSceneTables.Polygon.new()
		p.type = TinselSceneTables.TYPE_TAG
		p.cx = PackedInt32Array([sp.x, sp.x + SWEAR_SPOT_SIZE, sp.x + SWEAR_SPOT_SIZE, sp.x])
		p.cy = PackedInt32Array([sp.y, sp.y, sp.y + SWEAR_SPOT_SIZE, sp.y + SWEAR_SPOT_SIZE])
		p.tag_x = crowd.tag_x
		p.tag_y = crowd.tag_y
		p.tag_text = 3 if n == 4 else 4287 # "Fascinating..." / "Crowd"
		p.node_x = crowd.node_x
		p.node_y = crowd.node_y
		p.id = SWEAR_FINAL if n == 4 else SWEAR_STEPS[n]
		p.script_handle = SWEAR_SPOT_SCRIPT + n
		p.compute_derived()
		info.polygons.insert(at + n, p)
	for i in info.polygons.size():
		info.polygons[i].index = i

## Called for every click on a polygon (event 0 pointed, 1 walk-to, 2 action, 3 look). Returns a script handle to run instead of the
## polygon's own script (the egg itself), or 0 to carry on as normal.
static func swear_handle(scene_name: String, tag_id: int, ev: int) -> int:
	if scene_name.to_upper() != "FINALE.SCN" or not on(SWEAR_EGG) or ev == 0:
		return 0
	var step := SWEAR_STEPS.find(tag_id)
	if step >= 0:
		if ev == 2 and step == swear_state:
			swear_state = step + 1
		else:
			swear_state = 0
	elif tag_id == SWEAR_FINAL:
		if ev == 3 and swear_state >= SWEAR_STEPS.size():
			swear_state = 0
			return SWEAR_SCRIPT
		if ev != 3:
			swear_state = 0
	return 0

## Which of the five spots (0-4) is next, for the hint overlay.
static func swear_next_step() -> int:
	return mini(swear_state, SWEAR_STEPS.size())

## The hover script of spot n: it only decides what name to show (the clicks are handled in swear_handle).
static func _swear_spot_script(n: int) -> PackedByteArray:
	var a := TinselAsm.new()
	a.alloc(1)
	a.libcall(31) # EVENT
	a.when(0) # pointed at
	if n == 4:
		if swear_state >= SWEAR_STEPS.size():
			a.imm(0) # its own name: "Fascinating..."
		else:
			a.imm(4287) # "Crowd"
		a.libcall(55) # PRINTTAG
	elif swear_state != n:
		a.imm(0) # its own name: "Crowd"
		a.libcall(55) # PRINTTAG
	# the spot that is needed next prints nothing: the Crowd label disappears
	a.end_when()
	a.finish()
	return a.bytes()

## What the PSX script does: Rincewind turns to face the front (STAND), then says the line.
static func _swear_script() -> PackedByteArray:
	var a := TinselAsm.new()
	a.alloc(1)
	a.imm(7) # actor 7 = Rincewind
	a.imm(-1) # keep x
	a.imm(-1) # keep y
	a.imm(2) # facing down (the front)
	a.libcall(72) # STAND
	a.say_lead(SWEAR_LINE)
	a.finish()
	return a.bytes()

## ===== Addition 9: a shorter rain on the monk (CUTMONKC.SCN) =====
## The scene plays the rain sample (6614) three times, each one waited out to its end (about 242 ticks apiece), so the cloud sits over
## the monk until tick 821 and only then does the last film start. The sheet asks for about 450. The scene script is not touched: a
## wait on the rain sample simply ends (and the sample is cut) when the scene reaches MONK_RAIN_END; a rain sample asked for after
## that is skipped. The monk's own films and the two globals it sets (304, 321) are unchanged.
const MONK_RAIN := "monk_rain"
const MONK_RAIN_SCENE := "CUTMONKC.SCN"
const MONK_RAIN_SAMPLE := 6614
static var monk_rain_end := 450 ## the scene tick (24 a second) at which the rain stops; the original is 821

## The scene tick after which the rain sample must stop, or -1 for "no limit" (another scene, another sample, or the addition is off).
static func rain_deadline(scene_name: String, sample: int) -> int:
	if sample == MONK_RAIN_SAMPLE and scene_name.to_upper() == MONK_RAIN_SCENE and on(MONK_RAIN):
		return monk_rain_end
	return -1

## ===== Addition 14: the improved credits (see TinselCredits). Switch off for the original scrolling credits, which then also
## start again on the title screen after a while. =====
const CREDITS_SEQ := "credits_sequence"
const CREDITS_SAY_SCRIPT := 0xF0000004 ## Chucky's line in the post-credit scene
static var credits_say_pos := Vector2i(800, 60) ## where it is printed (scene coordinates), set by the director
static var music_fade := 1.0 ## 0..1 on top of the player's music volume; the credits fade the tune with the picture

static func _credits_say_script() -> PackedByteArray:
	var a := TinselAsm.new()
	a.alloc(1)
	a.say_actor(TinselCredits.CHUCKY_ACTOR, credits_say_pos.x, credits_say_pos.y, TinselCredits.CHUCKY_TEXT)
	a.finish()
	return a.bytes()

## True when a NEWSCENE to CREDITS.SCN made from `scene_name` should be handled by the new credits. TITLE's idle credits are
## simply dropped (returns "drop"); ENDGAME's hand-off starts the sequence ("start"); "" = leave it to the game. The opening
## logos end in a NEWSCENE to CREDITS.SCN too (PERFECT1 -> CREDITS.SCN -> TITLE.SCN), and that one must go through.
static func credits_redirect(scene_name: String) -> String:
	if not on(CREDITS_SEQ):
		return ""
	match scene_name.to_upper():
		"TITLE.SCN": return "drop"
		"ENDGAME.SCN": return "start"
	return ""

## Addition 15 (sheet row 15): the smoke in ALSHOP is drawn half see-through, so what happens behind it can be seen.
## Films 0D047C64 and 0E0312D8 (every reel) and reel 1 of 0E031138. `smoke_alpha` is how solid it stays (0.5 = 50 %).
const ALSHOP_SMOKE := "alshop_smoke"
static var smoke_alpha := 0.5
const SMOKE_FILMS := {0x0D047C64: -1, 0x0E0312D8: -1, 0x0E031138: 1} ## film -> reel (-1 = all reels)

## How solid reel `col` of film `handle` is drawn: 1.0 = as the original, below that = see-through.
static func film_alpha(handle: int, col: int) -> float:
	if on(ALSHOP_SMOKE) and SMOKE_FILMS.has(handle) and (SMOKE_FILMS[handle] < 0 or SMOKE_FILMS[handle] == col):
		return smoke_alpha
	return 1.0

## Addition 16: the alchemist's run to the livery for the corn (ALSHOP, Act 3, after Rincewind's talk with him) plays film 0D04761C,
## a scared look-and-run that begins with a turn of its own; he then turns twice more before leaving. Starting it at frame 10
## (the first frame is 0) cuts the extra turn: he looks at Rincewind, turns and leaves. This film is played only by that line.
const ALCHEMIST_RUN := "alchemist_run"
const ALCHEMIST_RUN_FILM := 0x0D04761C
static var alchemist_run_from := 10

## Addition 17: SQUARE's worm (the tomato's worm on the pavement, film 17050078, actor 381) is hard to see and wriggles about. It is
## replaced by two pictures (the worm and the tomato, drawn from the rules below) that swap every WORM_SWAP ticks and stay at WORM_POS.
## The worm's tag (polygon id 556) is made a little larger than the picture so it is easy to point at.
const WORM_SPOT := "worm_spot"
const WORM_FILM := 0x17050078
const WORM_POS := Vector2i(534, 175) ## top-left of the picture at full size (19x10); a smaller picture keeps its bottom-left corner here
const WORM_SCALE := 0.8 ## 1.0 = the size of the drawing
const WORM_SWAP := 24 ## ticks between the two pictures (12 film frames at 12 a second)
const WORM_TAG_ID := 556
const WORM_TAG_MARGIN := Vector2i(1, 1) ## the tag reaches this far past the picture on the left/top, and one more on the right/bottom
const WORM_PALETTE := {
	"a": Color8(215, 123, 186), "b": Color8(176, 126, 160), "c": Color8(127, 0, 0), "d": Color8(255, 0, 0),
	"e": Color8(255, 123, 99), "f": Color8(127, 255, 127), "g": Color8(47, 191, 47), "h": Color8(0, 127, 0),
}
const WORM_ART := [
	[
		"...................",
		".............a.....",
		"..............a....",
		".............ba....",
		"...........cdbae...",
		"........cdddeaeeef.",
		"....ccdddeddddadedg",
		"dddddddddddddbadchh",
		"....ccccdcddddcccc.",
		"........cccccccccc.",
	],
	[
		"...................",
		"..............a....",
		".............a.....",
		".............ab....",
		"...........cdabe...",
		"........cdddeeaeef.",
		"....ccdddedddaddedg",
		"dddddddddddddabdchh",
		"....ccccdcddddcccc.",
		"........cccccccccc.",
	],
]
static var _worm_images: Array = []

static func worm_images() -> Array:
	if _worm_images.is_empty():
		for rows in WORM_ART:
			var im := Image.create(rows[0].length(), rows.size(), false, Image.FORMAT_RGBA8)
			for y in rows.size():
				for x in rows[y].length():
					var ch: String = rows[y][x]
					if WORM_PALETTE.has(ch):
						im.set_pixel(x, y, WORM_PALETTE[ch])
			if WORM_SCALE < 1.0:
				im.resize(maxi(1, roundi(im.get_width() * WORM_SCALE)), maxi(1, roundi(im.get_height() * WORM_SCALE)), Image.INTERPOLATE_LANCZOS)
			_worm_images.append(im)
	return _worm_images

## Top-left of the (possibly smaller) picture: its bottom-left corner stays where the full-size one had it.
static func worm_top_left() -> Vector2i:
	var img: Image = worm_images()[0]
	return Vector2i(WORM_POS.x, WORM_POS.y + WORM_ART[0].size() - img.get_height())

static func _apply_worm_tag(info: TinselSceneInfo) -> void:
	var img: Image = worm_images()[0]
	var tl := worm_top_left()
	var l := tl.x - WORM_TAG_MARGIN.x
	var t := tl.y - WORM_TAG_MARGIN.y
	var r := tl.x + img.get_width() + WORM_TAG_MARGIN.x + 1
	var b := tl.y + img.get_height() + WORM_TAG_MARGIN.y + 1
	for p in info.polygons:
		if p.type == TinselSceneTables.TYPE_TAG and p.id == WORM_TAG_ID:
			p.cx = PackedInt32Array([l, r, r, l])
			p.cy = PackedInt32Array([t, t, b, b])
			p.compute_derived()

## Addition 18: LIBRARY's magic book (inventory object, icon film 0080B8B8) is a tiny thing on a shelf (its tag, polygon id 550, is 4x6 pixels).
## While it can still be taken (global 281 = 3 and global 150 = 0, the conditions the scene script uses for that tag) the icon's sparkles,
## and only the sparkles, glitter round it. The pictures are made at run time from the icon's own frames: in each frame the largest
## connected shape (the book) is dropped and what is left (the sparkles) is kept. The icon itself is unchanged.
const BOOK_SPARKLES := "book_sparkles"
const BOOK_ICON_FILM := 0x0080B8B8
const BOOK_SCENE := "LIBRARY.SCN"
const BOOK_TAG_ID := 550
const BOOK_SPARKLE_SCALE := 1.0 ## 1.0 = the size they have on the icon
const BOOK_SPARKLE_TICKS := 2 ## ticks per frame (the icon plays 12 a second)
static var _sparkles: Dictionary = {} ## {"images", "origin" (where the first image's top-left is, relative to the book's centre)}

## The sparkle pictures of the book icon: {"images": [Image..], "origin": Vector2i} or {} when the icon cannot be read.
static func book_sparkles(rm: TinselResourceManager) -> Dictionary:
	if not _sparkles.is_empty():
		return _sparkles
	var film := TinselStructs.read_film(rm, BOOK_ICON_FILM)
	if film == null or film.reels.is_empty():
		return {}
	var player := TinselReelPlayer.for_film_reel(rm, film, 0, {})
	if player == null:
		return {}
	var frames := TinselAnimScript.decode(rm, film.reels[0].script_handle).frame_handles()
	var shots: Array = [] # [image (sparkles only), top-left in the icon's own space]
	var union := Rect2i()
	for n in frames.size():
		var ps := player._pieces_for(frames[n])
		if ps.is_empty():
			continue
		var im: Image = ps[0].image.duplicate()
		im.convert(Image.FORMAT_RGBA8)
		# the book: everything inside the largest piece's outline that is part of that piece is cleared, i.e. keep only pixels outside it
		var w := im.get_width()
		var main := _piece_mask(im)
		for y in im.get_height():
			for x in w:
				if main[y * w + x] != 0:
					im.set_pixel(x, y, Color(0, 0, 0, 0))
		var rect := Rect2i(ps[0].top_left, im.get_size())
		union = rect if shots.is_empty() else union.merge(rect)
		shots.append([im, ps[0].top_left])
	if shots.is_empty():
		return {}
	var images: Array = []
	for sh in shots:
		var canvas := Image.create(union.size.x, union.size.y, false, Image.FORMAT_RGBA8)
		canvas.blit_rect(sh[0], Rect2i(Vector2i.ZERO, sh[0].get_size()), sh[1] - union.position)
		if BOOK_SPARKLE_SCALE != 1.0:
			canvas.resize(maxi(1, roundi(canvas.get_width() * BOOK_SPARKLE_SCALE)), maxi(1, roundi(canvas.get_height() * BOOK_SPARKLE_SCALE)), Image.INTERPOLATE_NEAREST)
		images.append(canvas)
	# centre the box that holds all the sparkles on the tag (they were drawn mostly above and beside the book)
	var used := Rect2i()
	var first := true
	for im in images:
		for y in im.get_height():
			for x in im.get_width():
				if im.get_pixel(x, y).a > 0.0:
					used = Rect2i(Vector2i(x, y), Vector2i.ONE) if first else used.expand(Vector2i(x, y))
					first = false
	_sparkles = {"images": images, "origin": -(used.position + used.size / 2)}
	return _sparkles

## Mask (1 = in the largest connected piece) of an image.
static func _piece_mask(im: Image) -> PackedByteArray:
	var w := im.get_width()
	var h := im.get_height()
	var seen := PackedByteArray()
	seen.resize(w * h)
	var best: Array[int] = []
	var comps: Array = []
	for y0 in h:
		for x0 in w:
			var i0 := y0 * w + x0
			if seen[i0] != 0 or im.get_pixel(x0, y0).a < 0.5:
				continue
			var comp: Array[int] = []
			var stack: Array[int] = [i0]
			seen[i0] = 1
			while not stack.is_empty():
				var i: int = stack.pop_back()
				comp.append(i)
				for dy in range(-1, 2):
					for dx in range(-1, 2):
						var nx: int = i % w + dx
						var ny: int = i / w + dy
						if nx < 0 or ny < 0 or nx >= w or ny >= h:
							continue
						var ni := ny * w + nx
						if seen[ni] == 0 and im.get_pixel(nx, ny).a >= 0.5:
							seen[ni] = 1
							stack.append(ni)
			if comp.size() > best.size():
				best = comp
	var mask := PackedByteArray()
	mask.resize(w * h)
	for i in best:
		mask[i] = 1
	return mask

## Called every tick by the scene host: the sparkle object exists while the book can be taken.
static func book_sparkles_tick(h: TinselSceneHost) -> void:
	if h.info == null or h.info.name.to_upper() != BOOK_SCENE or not on(BOOK_SPARKLES):
		return
	var want: bool = int(h.globals[281]) == 3 and int(h.globals[150]) == 0
	if want and h.book_sparkle_obj == null:
		var data := book_sparkles(h.rm)
		var tag = null
		for p in h.info.polygons:
			if p.id == BOOK_TAG_ID:
				tag = p
		if data.is_empty() or tag == null:
			return
		var film := TinselStructs.read_film(h.rm, BOOK_ICON_FILM)
		var o := h._new_object(film, BOOK_ICON_FILM, 0)
		if o == null:
			return
		var centre := Vector2i((tag.cx[0] + tag.cx[2]) / 2, (tag.cy[0] + tag.cy[2]) / 2)
		o.actor_id = 0
		o.z = 5000
		o.player.swap_images = data["images"]
		o.player.swap_every = BOOK_SPARKLE_TICKS
		o.player.swap_pos = centre + data["origin"]
		o.player.stepper = TinselAnimStepper.new(TinselCredits.make_script(PackedInt64Array([o.player.multi_init.frame_handle]), 1), o.player.stepper.rate)
		o.tick()
		h.objects.append(o)
		h.book_sparkle_obj = o
	elif not want and h.book_sparkle_obj != null:
		h.objects.erase(h.book_sparkle_obj)
		h.book_sparkle_obj = null

## The third cell's tag is only there before Act 4: the Act 4 scene (ACT4.SCN) sets global 70 to 154 (it is 162 in Act 3, see the sheet),
## and with that the cell is switched off (KILLTAG 600) every tick.
const CELL_ACT4_GLOBAL := 70
const CELL_ACT4_VALUE := 154
static func cell_tag_tick(h: TinselSceneHost) -> void:
	if h.info == null or h.info.name.to_upper() != "DUNGEON.SCN" or not on(DUNGEON_CELL_LABEL):
		return
	h.tag_enabled[600] = int(h.globals[CELL_ACT4_GLOBAL]) != CELL_ACT4_VALUE

## Addition 4: the hint sheet, reached by a button at the top-left of the screen while the pause menu is open in the game (not on the title).
const HINT_SHEET := "hint_sheet"
const HINT_NO_BUTTON_SCENES := ["TITLE.SCN", "PSYGNOSI.SCN", "CREDITS.SCN"] ## the button is not offered here

## Addition 19: Rincewind's look-behind idle. Standing with his back to us and left alone for a few seconds, he turns his head to look
## over his shoulder, blinks (twice), and turns back. Nothing is stored: the picture is his own AWAY standing frame with the head of his
## RIGHT-facing standing frame pasted on at the neck (both frames are narrowest there), and the blink is the same head with the eye's white
## painted out and a dark lid line drawn. Both are built from the game's own frames at run time, for whichever scale he is drawn at.
const IDLE_LOOK := "idle_look"
const IDLE_LOOK_FIRST := 24 * 6 ## ticks of being left alone (the same idle count IDLETIME reads) before the first look
const IDLE_LOOK_GAP_MIN := 24 * 10 ## then another look this much later at the earliest ...
const IDLE_LOOK_GAP_MAX := 24 * 18 ## ... and this much at the latest, while he is still left alone
const IDLE_LOOK_STEP := 3 ## ticks each picture of the plan stays up
const IDLE_LOOK_PLAN := [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 0, 0, 0, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0] ## 0 = looking back, 1 = eyes shut
static var _look_cache: Dictionary = {}
static var look_rng := RandomNumberGenerator.new()

## First picture of a film's reel 0: {image, top_left} (relative to his feet), or null.
static func _stand_piece(rm: TinselResourceManager, film_handle: int) -> Variant:
	if film_handle == 0:
		return null
	var film := TinselStructs.read_film(rm, film_handle)
	if film == null:
		return null
	var pl := TinselReelPlayer.for_film_reel(rm, film, 0)
	if pl == null:
		return null
	pl.tick()
	var ps := pl.pieces()
	if ps.size() != 1:
		return null
	return {"image": (ps[0].image as Image).duplicate(), "top_left": ps[0].top_left}

static func _row_width(im: Image, y: int) -> int:
	var n := 0
	for x in im.get_width():
		if im.get_pixel(x, y).a > 0.0:
			n += 1
	return n

## The neck: the narrowest row in the band where it sits (a quarter to nearly half-way down the figure).
static func neck_row(im: Image) -> int:
	var h := im.get_height()
	var best := -1
	var best_w := 1 << 30
	for y in range(int(h * 0.25), int(h * 0.45)):
		var w := _row_width(im, y)
		if w > 0 and w < best_w:
			best_w = w
			best = y
	return best

static func _row_centre(im: Image, y: int) -> float:
	var lo := im.get_width()
	var hi := -1
	for x in im.get_width():
		if im.get_pixel(x, y).a > 0.0:
			lo = mini(lo, x)
			hi = maxi(hi, x)
	return (lo + hi) / 2.0

## Where the head ends and the collar begins: the narrowest row ABOVE the collar's flare (the last one if several are equally narrow).
## Everything from the next row down stays as it was, so his collar does not move when he turns his head.
static func collar_cut(im: Image) -> int:
	var neck := neck_row(im)
	if neck < 0:
		return -1
	var best := -1
	var best_w := 1 << 30
	for y in range(int(im.get_height() * 0.25), neck - 2):
		var w := _row_width(im, y)
		if w > 0 and w <= best_w:
			best_w = w
			best = y
	return best

## The same head with the eye shut: the eye's white (the bright blob around the one pure-white pixel) takes the skin colour and a
## dark lid line runs through its middle row, ending at the pupil. Returns the head unchanged when no such eye is found.
static func shut_eye(head: Image) -> Image:
	var out := head.duplicate() as Image
	var w := out.get_width()
	var h := out.get_height()
	var start := Vector2i(-1, -1)
	for y in h:
		for x in w:
			var c := out.get_pixel(x, y)
			if c.a > 0.0 and minf(c.r, minf(c.g, c.b)) >= 0.97:
				start = Vector2i(x, y)
				break
		if start.x >= 0:
			break
	if start.x < 0:
		return out
	var cluster: Array = []
	var seen := {start: true}
	var stack: Array = [start]
	while not stack.is_empty():
		var p: Vector2i = stack.pop_back()
		cluster.append(p)
		for dy in [-1, 0, 1]:
			for dx in [-1, 0, 1]:
				var q := Vector2i(p.x + dx, p.y + dy)
				if q.x < 0 or q.y < 0 or q.x >= w or q.y >= h or seen.has(q):
					continue
				var c := out.get_pixel(q.x, q.y)
				if c.a > 0.0 and minf(c.r, minf(c.g, c.b)) >= 0.5 and maxf(c.r, maxf(c.g, c.b)) - minf(c.r, minf(c.g, c.b)) < 0.14:
					seen[q] = true
					stack.append(q)
	if cluster.size() < 2 or cluster.size() > 14:
		return out
	var counts := {}
	for p in cluster:
		for d in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
			var q: Vector2i = p + d
			if q.x < 0 or q.y < 0 or q.x >= w or q.y >= h or seen.has(q):
				continue
			var c := out.get_pixel(q.x, q.y)
			if c.a > 0.0 and maxf(c.r, maxf(c.g, c.b)) > 0.3:
				counts[c.to_html()] = int(counts.get(c.to_html(), 0)) + 1
	var skin := Color(0.83, 0.55, 0.4)
	var top := 0
	for k in counts:
		if int(counts[k]) > top:
			top = int(counts[k])
			skin = Color(k)
	var ys := cluster.map(func(p): return p.y)
	var mid: int = (ys.min() + ys.max()) / 2
	var xmax := -1
	var xs := cluster.map(func(p): return p.x)
	var lids := Rect2i(xs.min() - 1, ys.min() - 1, xs.max() - xs.min() + 7, ys.max() - ys.min() + 3) ## the eye and the brow glint beside it
	for y in range(lids.position.y, lids.end.y):
		for x in range(lids.position.x, lids.end.x):
			if x < 0 or y < 0 or x >= w or y >= h:
				continue
			var c2 := out.get_pixel(x, y)
			if c2.a > 0.0 and minf(c2.r, minf(c2.g, c2.b)) >= 0.5 and maxf(c2.r, maxf(c2.g, c2.b)) - minf(c2.r, minf(c2.g, c2.b)) < 0.14:
				out.set_pixel(x, y, skin) # a stray light pixel left open would make it look like a wink
	for p in cluster:
		out.set_pixel(p.x, p.y, skin)
		if p.y == mid:
			xmax = maxi(xmax, p.x)
	for p in cluster:
		if p.y == mid:
			out.set_pixel(p.x, p.y, Color.BLACK)
	if xmax >= 0 and xmax + 1 < w:
		out.set_pixel(xmax + 1, mid, Color.BLACK) # the pupil's place: the lid line runs on to it
	return out

## Back view with the right-facing head on it. {open, shut, rel} where rel = where the picture's top-left sits relative to the back
## view's own top-left; {} when the two frames cannot be joined.
static func look_pictures(rm: TinselResourceManager, back_film: int, prof_film: int) -> Dictionary:
	var key := "%d_%d" % [back_film, prof_film]
	if _look_cache.has(key):
		return _look_cache[key]
	var res := {}
	var back: Variant = _stand_piece(rm, back_film)
	var prof: Variant = _stand_piece(rm, prof_film)
	if back != null and prof != null:
		var b: Image = back["image"]
		var p: Image = prof["image"]
		b.convert(Image.FORMAT_RGBA8)
		p.convert(Image.FORMAT_RGBA8)
		var by := collar_cut(b)
		var py := collar_cut(p)
		if by > 0 and py > 0 and b.get_height() >= 30: # a figure far in the distance is a few pixels: no head to turn
			var bpos: Vector2i = back["top_left"]
			var ppos: Vector2i = prof["top_left"]
			var shift := Vector2i(int(round(bpos.x + _row_centre(b, by) - ppos.x - _row_centre(p, py))), bpos.y + by - ppos.y - py)
			var head_pos: Vector2i = ppos + shift
			var body_rect := Rect2i(bpos + Vector2i(0, by + 1), Vector2i(b.get_width(), b.get_height() - by - 1))
			var head_rect := Rect2i(head_pos, Vector2i(p.get_width(), py + 1))
			var all := body_rect.merge(head_rect)
			var pics: Array = []
			for variant in [p, shut_eye(p)]:
				var canvas := Image.create(all.size.x, all.size.y, false, Image.FORMAT_RGBA8)
				canvas.blend_rect(b, Rect2i(0, by + 1, b.get_width(), b.get_height() - by - 1), body_rect.position - all.position)
				canvas.blend_rect(variant, Rect2i(0, 0, p.get_width(), py + 1), head_rect.position - all.position)
				pics.append(canvas)
			res = {"open": pics[0], "shut": pics[1], "rel": all.position - bpos}
	_look_cache[key] = res
	return res

static func _look_ok(h: TinselSceneHost, m: TinselMoverSystem.Mover) -> bool:
	if m == null or not m.active or m.hidden or m.moving or m.obj == null or not h.control_on or h.talk_depth != 0:
		return false
	if m.direction != TinselMoverSystem.Dir.AWAY or m.scale < 1 or m.scale > TinselMoverSystem.TOTAL_SCALES:
		return false
	return m.last_film != 0 and m.last_film == m.stand_reels[m.scale - 1][TinselMoverSystem.Dir.AWAY] ## really standing, not in some scripted pose

static func _look_stop(h: TinselSceneHost) -> void:
	if h.idle_look_obj != null:
		h.idle_look_obj.player.swap_images = []
		h.idle_look_obj = null

## Called every tick by the scene host.
static func idle_look_tick(h: TinselSceneHost) -> void:
	var m := h.movers.get_mover(TinselMoverSystem.LEAD_ACTOR)
	var ok := on(IDLE_LOOK) and _look_ok(h, m)
	if h.idle_ticks < h.idle_look_seen:
		h.idle_look_at = IDLE_LOOK_FIRST # something was done: the wait starts again
	h.idle_look_seen = h.idle_ticks
	if h.idle_look_obj != null:
		h.idle_look_n += 1 # counted here: a standing reel's own script is finished, so the player no longer ticks
		h.idle_look_obj.player._swap_ticks = h.idle_look_n
		var done: bool = h.idle_look_n >= IDLE_LOOK_PLAN.size() * IDLE_LOOK_STEP
		if not ok or done or m.obj != h.idle_look_obj or h.idle_ticks == 0:
			_look_stop(h)
			if done:
				h.idle_look_at = h.idle_ticks + look_rng.randi_range(IDLE_LOOK_GAP_MIN, IDLE_LOOK_GAP_MAX)
		return
	if not ok or h.idle_ticks < h.idle_look_at:
		return
	var sc := m.scale - 1
	var pics := look_pictures(h.rm, m.stand_reels[sc][TinselMoverSystem.Dir.AWAY], m.stand_reels[sc][TinselMoverSystem.Dir.RIGHTREEL])
	var now := m.obj.player.pieces()
	if pics.is_empty() or now.size() != 1:
		h.idle_look_at = h.idle_ticks + IDLE_LOOK_GAP_MAX # cannot be built here (another costume): try again much later
		return
	var imgs: Array = []
	for step in IDLE_LOOK_PLAN:
		imgs.append(pics["shut"] if int(step) == 1 else pics["open"])
	var pl := m.obj.player
	pl.swap_images = imgs
	pl.swap_every = IDLE_LOOK_STEP
	pl.swap_pos = now[0].top_left + (pics["rel"] as Vector2i)
	pl._swap_ticks = 0
	h.idle_look_n = 0
	h.idle_look_obj = m.obj


## ===== Addition 20: the title screen is a menu. A key or a click on TITLE.SCN no longer starts the opening: it opens the pause menu
## (Start a new game / Load / Sound ...), Save is greyed out, and "Start a new game" is what lets the title go on to the opening.
## Switch off for the original: any key or click on the title starts the game.
const TITLE_MENU := "title_menu"
const TITLE_SCENE := "TITLE.SCN"

static func title_menu_active(scene_name: String) -> bool:
	return on(TITLE_MENU) and scene_name.to_upper() == TITLE_SCENE

## ===== Addition 21: a scene that ends before its sound does is held until the sound has faded out (TWG's logo ends when its
## animation does, ~1.2 s before the sound). The picture and its animation carry on; only the hand-off to the next scene waits.
## ===== Addition 23 (title splash) is TinselSplash; autosave is TinselAutosave. This is the switch for the splash.
const TITLE_SPLASH := "title_splash"

const SOUND_TAIL := "sound_tail"
const SOUND_TAIL_SCENES := ["TWG.SCN"]
const SOUND_TAIL_QUIET := 14.0 ## ticks of the sound that may still be left over when the scene goes (the end of it is inaudible)
const SOUND_TAIL_MAX := 48 ## never hold longer than this many ticks

## True while the hand-off from `scene_name` should keep waiting. `held` is how many ticks it has waited so far.
static func sound_tail_hold(scene_name: String, host: TinselSceneHost, held: int) -> bool:
	if not on(SOUND_TAIL) or not SOUND_TAIL_SCENES.has(scene_name.to_upper()) or held >= SOUND_TAIL_MAX:
		return false
	for v in host.sound.voices:
		if not v.speech and v.ticks_left > SOUND_TAIL_QUIET:
			return true
	return false

## ===== Addition 22: PERFECT1's sound lined up with its picture. The big star lands on the corner of the logo at tick 118 of
## the scene, but the boom the sound builds up to comes about 0.5 s later (measured from the sample: its loudness and brightness
## peak 4.3-4.5 s in, i.e. scene tick ~131). The sound is started that far into itself, which brings the boom onto the star.
## The first half second is a quiet start of the whoosh. Change SYNC_SKIP_TICKS to nudge it (more = the boom earlier).
const PERFECT1_SYNC := "perfect1_sync"
const PERFECT1_SCENE := "PERFECT1.SCN"
const PERFECT1_SAMPLE := 6838
const PERFECT1_SKIP_TICKS := 13

## How many ticks into sample `id` playback should start when a scene asks for it (0 = from the top).
static func sample_skip_ticks(scene_name: String, id: int) -> int:
	if on(PERFECT1_SYNC) and id == PERFECT1_SAMPLE and scene_name.to_upper() == PERFECT1_SCENE:
		return PERFECT1_SKIP_TICKS
	return 0
