class_name TinselSceneHost
extends TinselVmHost

## Library implementation for a running scene. Implemented so far: BACKGROUND,
## PLAY (film display + completion wait), WAITFRAME, KILLACTOR/SETACTOR,
## KILLTAG/SETTAG, CONTROL, ACTORSON and the audio calls as logged no-ops.
## Everything else is still a logged stub (see TinselVmHost.stubs_hit).

var rm: TinselResourceManager
var info: TinselSceneInfo

var objects: Array[TinselFilmObject] = []
var credits_requested := false ## addition 14: a NEWSCENE to the credits was made (ENDGAME)
var samples_locked := false ## addition 14: PLAYSAMPLE is ignored (the credits are silent but for the tune)
var music_locked := false ## addition 14: PLAYMIDI and STOPMIDI are ignored (the credits keep one tune going)
var background: TinselFilmObject
var _fg_built_for: TinselFilmObject ## S56: the background the foreground overlays were cut from
var _fg_overlays: Array[TinselFilmObject] = []
var pending_actor_restores: Array = [] ## S34: SETACTOR on an actor whose film another film replaced: its script is restarted next tick
var pending_actor_starts: Array = [] ## actors whose script the runtime must (re)start: SETACTOR on a dead actor
var actor_alive: Dictionary = {} ## id -> bool (default true, as RegisterActors)
var actor_steps: Dictionary = {} ## id -> frames elapsed of its latest play
var actor_masking: Dictionary = {} ## id -> ACT_* / positive z factor, from the scene's actor table
var tag_enabled: Dictionary = {} ## polygon id -> bool
var world: TinselPathWorld
var movers: TinselMoverSystem
var talking_actors: Dictionary = {} ## actor id -> true while a TALK film plays on it (its film is not its "latest PLAY")
var _in_talk_play: bool = false ## a TALK film is being started: its reels are not anyone's "latest PLAY"
const SAFE_LINE_UNSURE := 4910 ## PASTINNR: "Good! Good - I'm sure I'll figure out what this is for!" (film 3582C08C)
const SAFE_BOX_EARLY_TICKS := 2 ## half a second
const SAFE_LINE := 4908 ## PASTINNR: the line that lets go of the reading picture (film 3582BC98)
const STRANGE_LAST_LINE := 3382 ## "...", the last line before the librarian hits the Strange Man
const STRANGE_TALK_FILMS := {0x17052550: true, 0x178583B4: true, 0x180516B0: true, 0x01855534: true} ## his talking-with-the-note film in FINALE (the real one) and SQUARE, SQUARE2, SQUARE3
var actor_last_film: Dictionary = {} ## non-moving actor id -> film of its latest PLAY (restored after it talks)
var actor_displaced: Dictionary = {} ## actor id -> true once another film took its place (S34: SETACTOR then restarts its script)
var actor_pos: Dictionary = {} ## id -> Vector2i, last PLAY position of a non-moving actor
var control_on: bool = true
var talk_depth: int = 0 ## TALK lines in progress (any speaker): clicks only skip the line, nothing else is reachable
var cursor: Vector2i = Vector2i(160, 100)
var printed_tag: Dictionary = {} ## set by PRINTTAG: {poly, text} (text itself arrives with the text step)
var exit_enabled: Dictionary = {} ## EXIT polygon id -> bool (KILLEXIT / SETEXIT)
## Inventory state (dialogs.cpp is not in the source set: contents only, no UI yet).
## Container numbers are assumed: 1 = INV_1, 2 = INV_2, 3 = "open" inventory.
var strings: TinselStringTable
var tag_font_handle: int = 0
var talk_font_handle: int = 0
var _fonts: Dictionary = {} ## handle -> TinselFont
var actor_colour: Dictionary = {} ## actor id -> Color (ACTORATTR)
var default_actor_colour: Color = Color.WHITE ## ACTORATTR(-1, ...)
var talk_colour: Color = Color.WHITE ## "text palette" last set by TALKATTR / TALKAT
const TAG_COLOUR := Color(0.0, 0.702, 1.0) ## unverified: the font palette's own text slot colour
const TEXT_TIME_BASE := 24 ## TextTime(): length + one second
## Text speed setting in percent (config _textSpeed). tinlib.cpp TextTime: length + ONE_SECOND + (_textSpeed * 5 * ONE_SECOND) / 100
## (0 adds nothing). The engine's own default (DEFTEXTSPEED) is 0, but ScummVM reads its "talkspeed" setting over it
## (global default 60 of 255 = 23 %), which is what the intro videos show: ~1.1 s longer per line than length + 1 s.
## play_scene sets 23; the stored-percent conversion talkspeed*100/255 is inferred from writeToDisk, unverified.
static var text_speed := 0
var text_items: Array[TinselTextItem] = []
var tags_active: bool = true ## DisableTags()/EnableTags() while somebody talks
var left_events: int = 0 ## counts left clicks (talk is cut short by one)

var _tag_item: TinselTextItem
var _tag_key: String = ""
var held_object: int = -1
var held_origin: int = 0 ## the box the held object was taken from (0: from the scene)
var ever_held: Dictionary = {} ## object id -> true once the player has picked it up (survives scene changes)
var obj_table: TinselObjectTable ## inventory objects (OBJECTS.SCN), loaded in setup
## Conversation (dialogs.cpp is not available; reconstructed from the scripts). The conversation window is
## inventory box 3 holding the topic icons (objects 327-331 via CONVTOPIC, more via ADDTOPIC, removed by DELICON).
## CONVERSATION(0) starts one and runs the character's script with event 7 (CONVERSE); SCANICON() then answers -2
## (just started), an icon's object id (clicked) or -1 (player closed the window). CONVERSATION(2) ends it.
var conv_active: bool = false
## Permanent topic list (CONVTOPIC). Every new conversation starts from it: DELICON and ADDTOPIC only change the
## window of the conversation in hand (R76/R77/R81). Inferred from the scripts (DELICON 328 in LIBRARY would otherwise
## remove "question" for everyone for good); ScummVM's permanent-icon list is the same idea (unverified).
var conv_pos: int = 0 ## CONVERSATION's first argument: 0 default, 1 window at the bottom, 3 at the top (unverified placement)
const WHISTLE := 322
const WHISTLE_CLEARED := -322 ## a marker in ever_held (so it is saved): the Whistle has already cleared Rincewind's box once
const WHISTLE_KEEPS := [241, 274, 284, 285] ## Handshake, Pickpocket, Pouch (and Pouch with Sand): never moved to the Luggage
const CONV_GOODBYE := 331 ## the hand: "Useful for leaving a conversation." (text 3965)
var conv_perm: Array = []
const CONV_PERM_DEFAULT := [327, 330, 328, 329, 331] ## what DW.SCN registers, used if a loaded save has no list
var conv_icon: int = -2
var conv_origin: Dictionary = {} ## {actor, poly}: the script that started the conversation
var conv_request: Dictionary = {} ## set when a CONVERSE run is due; the runtime spawns it
var conv_ctx: TinselVmContext
var mover_unhidden_this_tick: bool = false ## a film that hid a mover ended during this tick's object pass (R23)
var conv_took_control: bool = false ## the running CONVERSE script owns the player's control (R34)
var inv_window_pos: Dictionary = {} ## box -> Vector2i screen top-left, set when the player drags a window
var inv_scroll: Dictionary = {} ## box -> first visible row
var inv_resized: Dictionary = {} ## box -> true once a script has set its size with SETINVSIZE (S43)
var inv_size: Dictionary = {} ## box -> Vector2i size in icons, once the player has resized the window
var scheduler_ref: TinselVmScheduler ## set by the runtime, for escapable_running()
var held_gap: int = -1 ## slot the held item came from while its window stays open (-1: none)
var held_gap_box: int = 0
var lead_tag_text: int = 0 ## DECLEAD's last argument: the lead actor is always taggable with it
var actor_tags: Dictionary = {} ## actor id -> {text, where}: TAGACTOR'd actors (pointable/clickable)
var inv_config: Dictionary = {} ## box -> {title, cols, rows, args}: DECINV1/DECINV2/DECCONVW (meaning of the args is partly inferred)
var inv_window_film: int = 0 ## DECINVW
var cursor_film: int = 0 ## DECCURSOR
## DECCSTRINGS: string ids for the options menu (0..7 main boxes, 10 Restart Game, 11..13 slider labels, 18 Display Subtitles, 19 Quit Game).
var config_strings: Array = []
## Scene changes (handled by TinselSession, which looks at these after every tick).
var scene_request: Dictionary = {}
var cursor_warp: Variant = null ## set by MOVECURSOR; the front end moves the pointer there and clears it
var user_events: int = 0 ## any key, click or pointer movement (the front end counts them): IDLETIME
var idle_ticks: int = 0
var _last_user_events: int = 0
var key_events: int = 0 ## key presses / clicks, for WAITKEY (set by the front end)
var menu_enabled: bool = false ## ENABLEMENU
var restart_requested: bool = false ## RESTARTGAME
var bg_palette_handle: int = 0 ## palette of the background's first image (ScummVM BgPal())
var background_palette: int = 0 ## SETPALETTE's last argument (not rendered yet)
## Scroll offset stored in an imported save (applied by load_dos_save).
var save_scroll := Vector2i.ZERO

# ---- camera (scroll.cpp). Constants follow my recollection of ScummVM's Tinsel 1 values and are UNVERIFIED:
# the distance/step values were not in any source I could read.
const SCROLLPIXELS := 8   ## pixels per tick for automatic and default scrolling
const RLDISTANCE := 50    ## actor this close to a side edge triggers a horizontal scroll
const DDISTANCE := 20
const UDISTANCE := 20
const RLSCROLL := 160     ## distance of one automatic horizontal scroll
const UDSCROLL := 100
var scroll := Vector2i.ZERO          ## Loffset, Toffset: world position of the screen's top-left
var left_scroll := 0                 ## outstanding horizontal scroll (+ = toward the image's right)
var down_scroll := 0
var scroll_px := Vector2i(SCROLLPIXELS, SCROLLPIXELS)
var scroll_actor := 0                ## 0 = the lead actor
var no_h_scroll: Array = []          ## vertical lines: {ln, c1, c2}
var no_v_scroll: Array = []          ## horizontal lines
var _scroll_old := Vector2i.ZERO ## {scene: handle, entrance: int, transition: int} set by NEWSCENE / UNHOOKSCENE
var save_requested: bool = false ## SAVESCENE: keep this scene frozen when the next one starts
var restore_requested: bool = false ## RESTORESCENE
var scene_released: bool = false ## the session sets this when the caller's NEWSCENE / RESTORESCENE may return
var hook: Dictionary = {} ## HOOKSCENE destination, same shape as scene_request: the NEXT NEWSCENE goes here instead
var delayed_scene: Dictionary = {} ## the scene that NEWSCENE asked for while a hook was set; UNHOOKSCENE goes there
var inventory: Dictionary = {1: [], 2: [], 3: []}
var inventory_open: int = 0
var midi_handle: int = 0
var music: TinselMusic
var samples: TinselSampleBank
var sound: TinselSound
var subtitles: bool = true ## show text while a voice speaks (the original made this an option)
var samples_played: Array[int] = []
var _serial: int = 0
var _image_cache: Dictionary = {}

func setup(p_rm: TinselResourceManager, p_info: TinselSceneInfo) -> void:
	rm = p_rm
	info = p_info
	obj_table = TinselObjectTable.load_table(rm)
	scene_label = info.name
	music = TinselMusic.new(rm)
	samples = TinselSampleBank.new(rm)
	sound = TinselSound.new(samples)
	for a in info.tagged_actors:
		actor_masking[a.actor_id] = a.masking
	world = TinselPathWorld.new()
	world.setup(info.polygons, info.scene.def_refer, 320, 200)
	movers = TinselMoverSystem.new(rm, world, objects)
	movers.image_cache = _image_cache
	movers.serial_counter = func() -> int:
		_serial += 1
		return _serial - 1
	movers.log = func(t: String) -> void: log_line("movers: " + t)
	movers.walk_started = func(m: TinselMoverSystem.Mover) -> void: _walk_ends_loop_film(m)
	movers.kill_holder = func(holder) -> void:
		if holder is TinselVmContext:
			holder.killed = true
			holder.state = TinselVmContext.State.HALTED

## Test helper: result value of a value-returning library call by name.
func call_library_name_value(lib_name: String, args: Array) -> int:
	var ctx := TinselVmContext.new(PackedByteArray(), "t")
	var res := call_library(ctx, TinselDw1Library.index_of(lib_name), PackedInt32Array(args))
	return res.value

## The player picked a conversation icon (or -1 to leave): the character's script runs again with CONVERSE.
func conv_select(icon: int) -> void:
	conv_icon = icon
	conv_request = {"icon": icon}
	inventory_open = 0

## Debug: put every object of the table into one box (the real game's debug menu does this).
## Conversation topics (the "UI" rows of the All Object IDs sheet): they live in the conversation window and an object can
## only be in one place, so the debug give-all must leave them out (R59).
const UI_OBJECT_IDS := [327, 328, 329, 330, 331, 504, 334, 335, 336, 503, 339, 340, 341, 337, 343, 342]

var top_window := false ## R60: the panel frame behind TOPPLAY close-ups is showing

var _giving_all := false

func debug_give_all(box: int = 2) -> void:
	_giving_all = true
	for id in obj_table.entries:
		if id > 0 and not UI_OBJECT_IDS.has(id):
			add_to_inventory(box, id)
	_giving_all = false
	# F4 also opens the window out to its largest size, like the scene manager's INV button (the items stay as given)
	if inv_config.has(box) and inv_config[box].has("max"):
		inv_size[box] = inv_config[box]["max"]
		inv_window_pos.erase(box)

## Puts an object into a box (once). Boxes keep their slot order.
func add_to_inventory(box: int, id: int) -> void:
	held_gap = -1
	for b in inventory:
		inventory[b].erase(id)
	if held_object == id:
		held_object = -1
	if box == 2 and id == WHISTLE and not _giving_all and TinselFixes.on(TinselFixes.WHISTLE_CLEARS_POUCH) \
			and not ever_held.has(WHISTLE_CLEARED) and not ever_held.has(WHISTLE):
		# S43 (sheet R92): the first time the Whistle (322, INN) lands in Rincewind's own box, everything in it goes to the Luggage
		# to make room, except the Whistle itself, the Pouch (284, and 285 with sand) and the two "Use" items, Handshake (241) and
		# Pickpocket (274), which never leave Rincewind. Only that first time: putting the Whistle back later moves nothing.
		ever_held[WHISTLE_CLEARED] = true
		for it in inventory[2].duplicate():
			if not WHISTLE_KEEPS.has(it) and it != id:
				inventory[2].erase(it)
				if not inventory[1].has(it):
					inventory[1].append(it)
	if box == 3 and id != CONV_GOODBYE and TinselFixes.on(TinselFixes.GOODBYE_LAST) and inventory[box].has(CONV_GOODBYE):
		# S35 (sheet R74): a topic added later goes before the goodbye hand, which stays the last icon
		inventory[box].insert(inventory[box].find(CONV_GOODBYE), id)
		return
	inventory[box].append(id)

## OBJECTHELD: pick an object up (it leaves its box; INWHICHINV then answers 0) or, with -1, let go.
## Picking up closes the inventory window (unverified, but matches how the original plays).
## Taking an object while holding another puts the first back where it came from (R44: leaving the kitchen window runs
## OBJECTHELD(ladder) with the net in hand, and the net used to vanish). Fix HELD_TO_INVENTORY.
func hold_object(id: int) -> void:
	if id > 0:
		ever_held[id] = true
	if id > 0 and held_object > 0 and held_object != id and TinselFixes.on(TinselFixes.HELD_TO_INVENTORY):
		_stow_held()
	elif id == -1 and held_object > 0 and TinselFixes.on(TinselFixes.RELEASE_TO_LUGGAGE):
		# S32: letting go of an item that is in no box puts it in the Luggage (ScummVM HoldItem), it is not destroyed
		add_to_inventory(1, held_object)
	var from := 0
	held_gap = -1
	if id > 0:
		var keep_open: bool = TinselFixes.on(TinselFixes.INV_PLACE) and inventory_open != 0 and inventory.has(inventory_open) and inventory[inventory_open].has(id) and inventory_open != 3
		for b in inventory:
			if inventory[b].has(id):
				from = b
				if keep_open and b == inventory_open:
					held_gap = inventory[b].find(id) # its slot stays reserved while it is in the hand
					held_gap_box = b
			inventory[b].erase(id)
		if not keep_open:
			inventory_open = 0
	held_object = id
	held_origin = from if id > 0 else 0

## The held object goes back into its own box (else Rincewind's, else the Luggage when that is full).
func _stow_held() -> void:
	var item := held_object
	var box := held_origin if (held_origin == 1 or held_origin == 2) else 2
	var attr := obj_table.attr(item) if obj_table != null else 0
	if (attr & TinselObjectTable.ATTR_ONLY_INV1) != 0:
		box = 1
	elif (attr & TinselObjectTable.ATTR_ONLY_INV2) != 0:
		box = 2
	if box == 2 and inventory[2].size() >= int(inv_config.get(2, {}).get("args", [0, 100])[1]):
		box = 1
	add_to_inventory(box, item)

func tag_text_id(poly: int) -> int:
	return info.polygons[poly].tag_text if poly >= 0 and poly < info.polygons.size() else 0

## Is this TAG/EXIT polygon switched on? (KILLTAG/SETTAG act on TAG ids, KILLEXIT/SETEXIT on EXIT ids.)
func is_tag_enabled(p: TinselSceneTables.Polygon) -> bool:
	if p.type == TinselSceneTables.TYPE_EXIT:
		return exit_enabled.get(p.id, true)
	return tag_enabled.get(p.id, true)

func is_alive(actor: int) -> bool:
	return actor_alive.get(actor, true)

func _new_object(film: TinselStructs.Film, handle: int, column: int) -> TinselFilmObject:
	var pl := TinselReelPlayer.for_film_reel(rm, film, column, _image_cache)
	if pl == null:
		return null
	var o := TinselFilmObject.new()
	o.player = pl
	o.film_handle = handle
	o.column = column
	o.actor_id = pl.multi_init.id
	o.serial = _serial
	_serial += 1
	if bg_palette_handle != 0 and TinselFixes.on(TinselFixes.BG_PALETTE_POKE):
		pl.poke_palette(bg_palette_handle)
	return o

## Z as t1PlayReel assigns it for a non-moving reel (moving actors: step 7).
func _assign_z(o: TinselFilmObject, first_col_z: int) -> int:
	var masking: int = actor_masking.get(o.actor_id, 0)
	if o.column == 0:
		match masking:
			0: return 2
			-1: return o.lowest_initial()
			-2: return 10000
			_:
				var f: int = masking
				f += -1 if f != 0 else 0
				return o.lowest_initial() + (f << TinselFilmObject.ZSHIFT)
	return first_col_z + o.column

## PLAY: one object per reel; returns column 0's object. Follows t1PlayReel
## (play.cpp): a reel already playing for its actor is left alone, a different
## one replaces it, a moving actor is hidden while its reel plays, and z comes
## from the mover's path or the actor's masking.
func play_film(handle: int, x: int, y: int, sf: int = 0, splay: bool = false, top: bool = false) -> TinselFilmObject:
	handle &= 0xFFFFFFFF # a handle with the top bit set (S60's) comes off the VM stack as a negative 32-bit number
	if not _death_busy and info != null and info.name.to_upper() == "ALSHOP.SCN" and TinselFixes.on(TinselFixes.DEATH_KEEPS_BODY):
		if (handle == DEATH_HEAD_TALK or handle == DEATH_HEAD_IDLE) and _death_body == null:
			_spawn_death_body()
		elif _death_body != null and (handle == DEATH_BODY_TALK or handle == DEATH_BODY_HOLD or handle == DEATH_FADE_OUT):
			_drop_death_body()
	# S60: once the bottle has been put back repainted, the actor's own script (re-run by SETACTOR) must not bring the worm back
	if REPAINTED_FILMS.has(handle):
		repaint_latched[handle] = true
	else:
		for vh in REPAINTED_FILMS:
			if REPAINTED_FILMS[vh] == handle and repaint_latched.get(vh, false) and TinselFixes.on(TinselFixes.CACTUS_NO_WORM):
				handle = vh
	var real_handle: int = REPAINTED_FILMS.get(handle, handle)
	var film := TinselStructs.read_film(rm, real_handle)
	if film == null or film.reels.is_empty():
		return null
	var first: TinselFilmObject = null
	var first_z := 2
	var first_zfactor := 0
	for col in film.reels.size():
		var o := _new_object(film, handle, col)
		if o == null:
			continue
		if real_handle != handle:
			o.player.repaint_worm = 2 # S60: put back on the shelf, worm painted out
		elif handle == 0x208353A4 and TinselFixes.on(TinselFixes.CACTUS_PINK_WORM):
			o.player.repaint_worm = 1 # S60: the bottle on the shelf before use, worm as in the barman's frame
		if handle == TinselAdditions.HERO_LEAF_FILM and col == 0 and TinselAdditions.on(TinselAdditions.HERO_LEAF):
			o.player.addition_leaf = true # Addition 5: spell book + sword, no pouch: the fig leaf
		o.player.translucent = TinselAdditions.film_alpha(handle, col) # Addition 15: ALSHOP's smoke is half see-through
		if handle == TinselAdditions.ALCHEMIST_RUN_FILM and TinselAdditions.on(TinselAdditions.ALCHEMIST_RUN):
			o.player.stepper.skip_frames(TinselAdditions.alchemist_run_from) # Addition 16: no extra turn before he runs out
		if handle == TinselAdditions.WORM_FILM and col == 0 and TinselAdditions.on(TinselAdditions.WORM_SPOT):
			# Addition 17: two pictures that swap, in one place, for the wriggling film
			o.player.swap_images = TinselAdditions.worm_images()
			o.player.swap_every = TinselAdditions.WORM_SWAP
			o.player.swap_pos = TinselAdditions.worm_top_left()
			o.player.stepper = TinselAnimStepper.new(TinselCredits.make_script(PackedInt64Array([o.player.multi_init.frame_handle]), 1), o.player.stepper.rate)
		var actor := o.actor_id
		if not is_alive(actor) and actor > 0:
			continue
		# play.cpp PlayFilm/NewestFilm + t1PlayReel: EVERY reel of a film is its actor's latest film (not just reel 0 - THRONE's
		# Chucky is reel 1 of the Fool's film), and while an actor is talking a play of any other film for it is not shown:
		# it is only remembered, and the actor goes back to it when the line is over (R75: Windle Poons' actor script
		# re-plays his horn-to-ear film every tick and used to cut his talk film off after one tick).
		if actor > 0 and movers.get_mover(actor) == null and not o.is_background and not _in_talk_play:
			actor_last_film[actor] = handle
			if talking_actors.has(actor):
				continue
		if actor > 0 and not o.is_background:
			var dup := false
			for old in objects.duplicate():
				if old.actor_id != actor or old.is_mover or old.is_background or old.finished:
					continue
				if old.film_handle == handle:
					if old.column == col:
						dup = true # "already playing for this actor: forget it"
				else:
					# A new film replaces whatever else the actor is showing, whichever reel of the old film it was
					# (INNROOM's pick-up film has the sheet as reel 1 while the sheet sprite is reel 0 of its own film).
					old.replaced = true
					actor_displaced[actor] = true
					old.finished = true
					objects.erase(old)
			if dup:
				continue
		var mi := o.player.multi_init
		# S52: these reels are played at 0,0 but are meant to sit where they say (the soap bubbles of cleaning the bumper)
		var embedded_pos: bool = TinselFixes.on(TinselFixes.BUMPER_BUBBLES) and EMBEDDED_POS_REELS.get(handle, -1) == col
		# Position: explicit, else the actor's own if the reel has none embedded
		if embedded_pos:
			pass
		elif not (col != 0 and (mi.x != 0 or mi.y != 0)):
			if x != -1 or y != -1:
				o.player.anim_override = Vector2i(x, y)
				actor_pos[actor] = Vector2i(x, y)
			elif mi.x == 0 and mi.y == 0 and actor > 0:
				var ap = _actor_position(actor)
				if ap != null:
					o.player.anim_override = ap
			elif (mi.x != 0 or mi.y != 0) and actor > 0 and x == -1 and y == -1 and TinselFixes.on(TinselFixes.REMEMBER_REEL_POS):
				# S38 (sheet R85): the position a reel carries is where the actor now stands: ROOFTOPS' sweep at his new spot is
				# played with a (320,0) film and then talks with (0,0) films that must stay there, not jump to x = 0
				actor_pos[actor] = Vector2i(mi.x, mi.y)
		# A moving actor is hidden while its own reel plays
		var m: TinselMoverSystem.Mover = null
		var new_mover := false
		if actor > 0:
			m = movers.get_mover(actor)
		if m != null:
			movers.hide_mover(m, sf)
			if not m.active:
				movers.stand(m, TinselMoverSystem.MAGICX, TinselMoverSystem.MAGICY, 0)
				new_mover = true
			o.hides_mover = m
			o.splay = splay
		if o.is_background:
			o.z = mi.z
		elif col == 0:
			if m != null and not new_mover:
				first_zfactor = world.z_factor(m.h_cpath if m.h_cpath != TinselPathWorld.NOPOLY else world.first_path_poly())
				first_z = _aset_z(o.lowest_initial(), first_zfactor)
			else:
				var masking: int = actor_masking.get(actor, 0)
				match masking:
					0:
						first_zfactor = 0
						first_z = 2
					-1:
						first_zfactor = 0
						first_z = o.lowest_initial()
					-2:
						first_zfactor = 10
						first_z = 10000
					_:
						first_zfactor = masking
						first_z = _aset_z(o.lowest_initial(), masking)
						if first_z < 2:
							first_z = 2
			o.z = first_z
		else:
			var nn := _no_name_func(actor, new_mover)
			if nn > first_zfactor:
				first_zfactor = nn
				first_z = first_zfactor << TinselFilmObject.ZSHIFT
			o.z = first_z + col
		if top and not o.is_background:
			o.screen_fixed = TinselFixes.on(TinselFixes.TOP_FIXED) # R53
			o.z = TOP_Z + col # TOPPLAY: in front of everything (unverified value; the order is what matters)
		if col == 0:
			first = o
		actor_steps[actor] = 0
		o.tick() # StepAnimScript runs once immediately
		actor_steps[actor] = o.steps
		objects.append(o)
	return first

const TOP_Z := 1000000

## S60 (X11): a handle that is not in the game, as a script's FILM operand, for "this film, drawn without the worm"
var repaint_latched := {} ## virtual film handle -> it has been played in this scene
const REPAINTED_FILMS := {0xA08353A4: 0x208353A4}

## film handle -> the one reel (column) that is placed at the position carried in the reel, whatever x,y the script gives
const EMBEDDED_POS_REELS := {0x1400C450: 0, 0x1400C300: 0}

## actors.cpp AsetZPos()
func _aset_z(y: int, z: int) -> int:
	if z != 0:
		z -= 1
	return y + (z << TinselFilmObject.ZSHIFT)

## play.cpp NoNameFunc()
func _no_name_func(actor: int, new_mover: bool) -> int:
	var m := movers.get_mover(actor) if actor > 0 else null
	if m != null and not new_mover:
		return world.z_factor(m.h_cpath if m.h_cpath != TinselPathWorld.NOPOLY else world.first_path_poly())
	match int(actor_masking.get(actor, 0)):
		0, -1: return 0
		-2: return 10
		var other: return other

## R78 (KITCHEN): the cook's pan hit leaves Rincewind sitting dazed in a film that loops for ever (0x3D018F7C). The script
## never stops it; it just walks Rincewind (WALKTAG) when the conversation is over, and the sitting figure stayed on
## screen beside the standing one. A walk starting for a mover that is hidden behind a never-ending film of its own ends
## that film (the sitting loop is the stand-in for the mover, which now takes over). Unverified against the original.
func _walk_ends_loop_film(m: TinselMoverSystem.Mover) -> void:
	if not TinselFixes.on(TinselFixes.WALK_ENDS_LOOP_FILM):
		return
	for o in objects.duplicate():
		if o.hides_mover == m and not o.finished and not o.replaced and o.player.stepper != null and o.player.stepper.anim_script.loops():
			o.finished = true
			objects.erase(o)
			log_line("R78: walk for actor %d ends its looping film 0x%X" % [m.actor_id, o.film_handle])

## Called when a play's object has finished or been removed: bring a hidden
## moving actor back (not if another reel replaced this one).
func _end_object(o: TinselFilmObject) -> void:
	var m := o.hides_mover
	if m == null or o.replaced:
		return
	movers.unhide_mover(m)
	mover_unhidden_this_tick = true
	if o.splay:
		var p = actor_pos.get(m.actor_id)
		if p != null:
			movers.restore_movement(m, p.x, p.y)

## Script timers (SETTIMER/TIMER). `ticks_per_second` is the game's 24 Hz (ONE_SECOND).
var timers: Dictionary = {}
const TICKS_PER_SECOND := 24

func _tick_timers() -> void:
	for k in timers:
		var t: Dictionary = timers[k]
		if not t["frame"]:
			t["acc"] += 1
			if t["acc"] < TICKS_PER_SECOND:
				continue
			t["acc"] = 0
		if t["up"]:
			t["value"] += 1
		elif t["value"] > 0:
			t["value"] -= 1

var idle_look_obj: TinselFilmObject ## Addition 19: Rincewind's object while he looks back over his shoulder
var idle_look_at := TinselAdditions.IDLE_LOOK_FIRST ## idle count at which he next looks
var idle_look_seen := 0
var idle_look_n := 0
var sound_tail_held := 0 ## addition 21: ticks the hand-off to the next scene has waited for this scene's sound to finish
var book_sparkle_obj: TinselFilmObject ## Addition 18: LIBRARY's sparkles round the magic book, while it can be taken

func tick_objects() -> void:
	TinselAdditions.book_sparkles_tick(self)
	TinselAdditions.cell_tag_tick(self) # addition 1: no third cell in Act 4
	if user_events != _last_user_events or not control_on: # control off: "the system is not idle" (tinlib.cpp IdleTime)
		_last_user_events = user_events
		idle_ticks = 0
	else:
		idle_ticks += 1
	TinselAdditions.idle_look_tick(self) # addition 19
	_tick_timers()
	movers.tick()
	music.tick()
	sound.tick()
	_tick_text()
	for o in objects.duplicate():
		if o.is_mover:
			continue
		# play ends when its script finishes or its actor is killed
		var dead: bool = o.actor_id > 0 and not o.is_background and not is_alive(o.actor_id)
		if dead:
			o.finished = true
		var escaped: bool = o.esc_on and o.esc_my != TinselVmContext.esc_events
		if escaped:
			o.finished = true
		if dead or escaped or o.tick():
			objects.erase(o)
			_end_object(o)
			mover_unhidden_this_tick = true # any film ending: scripts waiting for it carry on this tick (R23/R54)
		else:
			if o.column == 0 and not o.is_background and o.hides_mover == null and not o.screen_fixed \
					and TinselFixes.on(TinselFixes.MASKED_Z_FOLLOWS):
				_follow_z(o)
			var pos = o.player.anim_override
			if pos != null and o.actor_id > 0:
				actor_pos[o.actor_id] = Vector2i(pos.x + o.player.stepper.adjust_x, pos.y + o.player.stepper.adjust_y)
		actor_steps[o.actor_id] = o.steps
	if TinselFixes.on(TinselFixes.FILM_Z_RULES) and info != null:
		TinselFilmZRules.apply(objects, info.name.to_upper())

## R41: an actor with a positive z factor sorts by its feet like a mover does. The film that makes the assassin fall in ALLEY
## starts above Rincewind but ends below him, and must be in front of him from the moment its feet pass his. z only ever goes up.
func _follow_z(o: TinselFilmObject) -> void:
	var masking: int = actor_masking.get(o.actor_id, 0)
	if masking <= 0:
		return
	if o.actor_id == 332 and info.name.to_upper() == "PASTPUB.SCN" and TinselFixes.on(TinselFixes.PUB_DOOR_BEHIND):
		return # S37 (sheet R84): the bouncer's door stays behind the bouncer however far its swinging frames reach down
	var low := -1000000
	for p in o.player.pieces():
		low = maxi(low, p.top_left.y + p.image.get_height() - 1)
	if low == -1000000:
		return
	var z := _aset_z(low, masking)
	if z > o.z:
		o.z = z

## Text on top of everything, as {image, top_left} pieces.
func overlay_pieces() -> Array:
	var out: Array = []
	for t in text_items:
		out.append({"image": t.image, "top_left": t.top_left})
	return out

## S56 (X6): the foreground floor of BAR is only put in front while Rincewind is on his way to or from the cellar door at
## the bottom left (the EXIT poly 24's walk from (15,118) down the steps to (4,153), entrance 2's walk back up from (4,153) to (15,117)), not whenever he is near it.
func _cellar_walk() -> bool:
	if info == null or info.name.to_upper() != "BAR.SCN":
		return true
	var m := movers.get_mover(7)
	if m == null or not m.active:
		return false
	if m.moving:
		for p in [Vector2i(m.target_x, m.target_y), Vector2i(m.utarget_x, m.utarget_y)]:
			if p.x >= 0 and p.x <= 24 and p.y >= 110 and p.y <= 175:
				_cellar_latched = true
	elif m.obj_y < 135:
		_cellar_latched = false # he is up at the door again (the walk back up has ended)
	# Going down, the script's walk ends on the steps and the scene is left a moment later (after the fade starts): the cut
	# stays on until then, so it does not flick away before the picture has faded
	return _cellar_latched

var _cellar_latched := false

## Draw list: Z ascending, ties by top Y, then creation order (InsertObject).
func draw_list() -> Array[TinselFilmObject]:
	var all: Array[TinselFilmObject] = []
	if background != null:
		all.append(background)
	all.append_array(objects)
	if background != null and TinselFixes.on(TinselFixes.FOREGROUND_FLOOR) and info != null and _cellar_walk():
		if _fg_built_for != background:
			_fg_built_for = background
			_fg_overlays = TinselForegroundOverlays.build(background, info.name.to_upper(), 1 << 30)
		all.append_array(_fg_overlays)
	all.sort_custom(func(a: TinselFilmObject, b: TinselFilmObject) -> bool:
		if a.z != b.z:
			return a.z < b.z
		var ay := a.top_y()
		var by := b.top_y()
		if ay != by:
			return ay < by
		return a.serial < b.serial)
	return all

## Play(): "if this actor is dead, call a stop to the calling process".
func _kill_if_actor_dead(ctx: TinselVmContext) -> void:
	if ctx.actor_id != 0 and not is_alive(ctx.actor_id):
		ctx.killed = true
		ctx.state = TinselVmContext.State.HALTED

func _actor_position(actor: int) -> Variant:
	var m := movers.get_mover(actor)
	if m != null and m.active:
		return Vector2i(m.anim_x, m.anim_y)
	return actor_pos.get(actor)

func _is_lead(actor: int) -> bool:
	return actor == TinselMoverSystem.LEAD_ACTOR or actor == movers.lead_id

func _handles(args: PackedInt32Array, from: int, count: int) -> PackedInt64Array:
	var out := PackedInt64Array()
	for i in count:
		out.append(args[from + i] & 0xFFFFFFFF)
	return out

## tinlib.cpp Walk() for Tinsel 1: take the token, start the walk, wait for it
## to end (hold == 2: don't wait), release the token.
func _walk(ctx: TinselVmContext, m: TinselMoverSystem.Mover, x: int, y: int, film: int, hold: int, ig_path: bool) -> Result:
	var res := Result.new()
	if m.h_cpath == TinselPathWorld.NOPOLY and not ig_path:
		log_line("%s: walk for actor %d which is not in a path" % [ctx.name, m.actor_id])
	movers.get_token(m, ctx)
	movers.set_actor_dest(m, x, y, ig_path, film)
	if hold == 2 or not m.moving:
		movers.free_token(m, ctx)
		return res
	res.wait = func() -> bool:
		if m.moving:
			return false
		movers.free_token(m, ctx)
		return true
	return res

func call_library(ctx: TinselVmContext, index: int, args: PackedInt32Array) -> Result:
	var lib_name := TinselDw1Library.name_of(index)
	TinselAchievements.on_library(self, lib_name, args) # RecompLauncher achievements: reports a few moments, changes nothing
	if lib_name == "PLAY" and not args.is_empty() and args[0] == LIVERY_SCRUB_FILM and info != null and info.name.to_upper() == "LIVERY.SCN" \
			and TinselFixes.on(TinselFixes.SOAPY_BRUSH_SWAP):
		# the last film of scrubbing the bumper bar: the soapy brush is used up and the plain one comes back
		var was_held := held_object == SOAPY_BRUSH
		var box := 2
		for b in inventory:
			if inventory[b].has(SOAPY_BRUSH):
				box = b
				inventory[b].erase(SOAPY_BRUSH)
		if was_held:
			held_object = -1
		if not inventory[1].has(PLAIN_BRUSH) and not inventory[2].has(PLAIN_BRUSH):
			add_to_inventory(box if box == 1 or box == 2 else 2, PLAIN_BRUSH)
	if lib_name == "TALK" and args.has(RAMKIN_PATH_TEXT) and info != null and info.name.to_upper() == "RAMKIN.SCN" and TinselFixes.on(TinselFixes.RAMKIN_PATH_FLASH):
		_flash_state = 1
		_flash_seen_talk = false
	match lib_name:
		"DECLEAD":
			# DECLEAD(id, 60 reel handles, text)
			movers.declare_lead(args[0], _handles(args, 1, 60))
			lead_tag_text = args[61] # the lead's name tag ("Rincewind")
			log_line("%s DECLEAD(%d)" % [ctx.name, args[0]])
			return Result.new()
		"WALKINGACTOR":
			movers.declare_walking_actor(args[0], _handles(args, 1, 40))
			log_line("%s WALKINGACTOR(%d)" % [ctx.name, args[0]])
			return Result.new()
		"AUXSCALE":
			# AUXSCALE(actor, scale, 4 walk, 4 stand, 4 talk)
			var m := movers.get_mover(args[0])
			if m != null:
				movers.set_aux_scale(m, args[1], _handles(args, 2, 12))
			return Result.new()
		"SCALINGREELS":
			movers.set_scaling_reels(args[0], args[1], args[2], args[3] & 0xFFFFFFFF, args[4] & 0xFFFFFFFF, args[5] & 0xFFFFFFFF, args[6] & 0xFFFFFFFF)
			return Result.new()
		"NOBLOCKING":
			movers.no_blocking = true
			return Result.new()
		"STAND":
			var m := movers.get_mover(args[0])
			var film := args[3] & 0xFFFFFFFF
			log_line("%s STAND(%d, %d, %d, %d)" % [ctx.name, args[0], args[1], args[2], args[3]])
			if m != null:
				movers.stand(m, args[1], args[2], film)
			elif args[0] != TinselMoverSystem.NULL_ACTOR and film != 0:
				play_film(film, args[1], args[2])
			return Result.new()
		"STANDTAG":
			var m := movers.get_mover(args[0])
			if m != null and ctx.poly >= 0:
				_stand_tag(m, args[0], ctx.poly)
			return Result.new()
		"WALK":
			var m := movers.get_mover(args[0])
			log_line("%s WALK(%d, %d, %d, 0x%X, %d)" % [ctx.name, args[0], args[1], args[2], args[3], args[4]])
			if m == null or not m.active:
				log_line("%s: WALK on actor %d which is not a standing mover" % [ctx.name, args[0]])
				return Result.new()
			return _walk(ctx, m, args[1], args[2], args[3] & 0xFFFFFFFF, args[4], false)
		"SWALK":
			return _swalk(ctx, args)
		"WALKED":
			return _walked(ctx, args)
		"WALKTAG", "WALKPOLY":
			return _walk_tag(ctx, args, lib_name == "WALKPOLY")
		"STOPWALK":
			var m := movers.get_mover(args[0])
			if m != null and m.active:
				movers.stop_walk(m, ctx)
			return Result.new()
		"HIDEACTOR":
			var m := movers.get_mover(args[0])
			if m != null:
				if m.active:
					movers.hide_mover(m, 0)
			else:
				actor_alive[args[0]] = false
			return Result.new()
		"ACTORXPOS", "ACTORYPOS":
			var res := Result.new()
			var p = _actor_position(args[0])
			if p == null:
				p = Vector2i.ZERO
			res.value = p.x if lib_name == "ACTORXPOS" else p.y
			return res
		"ACTORDIRECTION", "ACTORSCALE":
			var res := Result.new()
			var m := movers.get_mover(args[0])
			if m != null:
				res.value = m.direction if lib_name == "ACTORDIRECTION" else m.scale
			return res
		"KILLBLOCK", "SETBLOCK":
			for p in info.polygons:
				if p.type == TinselSceneTables.TYPE_BLOCK and p.id == args[0]:
					if lib_name == "KILLBLOCK":
						world.disabled[p.index] = true
					else:
						world.disabled.erase(p.index)
			log_line("%s %s(%d)" % [ctx.name, lib_name, args[0]])
			return Result.new()
		"BACKGROUND":
			var film := TinselStructs.read_film(rm, args[0])
			if film != null and not film.reels.is_empty():
				bg_palette_handle = 0
				background = _new_object(film, args[0], 0)
				bg_palette_handle = background.player.first_palette_handle() if background != null else 0
				if background != null:
					background.is_background = true
					background.z = background.player.multi_init.z
					background.tick()
					var bps := background.player.pieces()
					if not bps.is_empty():
						# a wide background is several pieces side by side: its size is their bounding box
						var w := 0
						var hgt := 0
						for bp in bps:
							w = maxi(w, bp.top_left.x + bp.image.get_width())
							hgt = maxi(hgt, bp.top_left.y + bp.image.get_height())
						world.bg_width = w
						world.bg_height = hgt
			log_line("%s BACKGROUND(0x%08X)" % [ctx.name, args[0]])
			return Result.new()
		"PLAY":
			# Tinsel 1: PLAY(film, x, y, ?, ?, compit): compit == 1 plays to completion
			if _matches_ctx != null and ctx == _matches_ctx:
				return Result.new() # the handler is being run empty: none of its films play
			var res := Result.new()
			var before := objects.duplicate()
			var o := play_film(args[0], args[1], args[2])
			_mark_escape(ctx, before)
			log_line("%s PLAY(0x%08X, %d, %d, %d, %d, %d)%s" % [ctx.name, args[0], args[1], args[2], args[3], args[4], args[5], "" if o != null else " [no object]"])
			if args[5] == 1 and o != null:
				res.wait = func() -> bool: return o.finished
			_kill_if_actor_dead(ctx)
			return res
		"TOPPLAY":
			# Same arguments as PLAY, but the film is drawn above everything else.
			var res := Result.new()
			var o := play_film(args[0], args[1], args[2], 0, false, true)
			log_line("%s TOPPLAY(0x%08X, %d, %d, %d, %d, %d)%s" % [ctx.name, args[0], args[1], args[2], args[3], args[4], args[5], "" if o != null else " [no object]"])
			if args[5] == 1 and o != null:
				res.wait = func() -> bool: return o.finished
			_kill_if_actor_dead(ctx)
			return res
		"TOPWINDOW":
			# tinlib.cpp TopWindow: KillInventory(), and at TW_START OpenMenu(TOP_WINDOW) - the panel frame behind the TOPPLAY
			# close-ups. NOT drawn yet (needs dialogs.cpp, not available); the films themselves play.
			log_line("%s TOPWINDOW(%d)" % [ctx.name, args[0]])
			top_window = args[0] == 1 and TinselFixes.on(TinselFixes.TOP_WINDOW) # TW_START opens the panel, TW_END (2) closes it
			return Result.new()
		"MOVECURSOR":
			cursor = Vector2i(args[0], args[1])
			cursor_warp = cursor # the front end moves the real pointer
			return Result.new()
		"EFFECTACTOR":
			var res := Result.new()
			res.value = ctx.effect_actor
			return res
		"WAITKEY":
			# Waits for a key press or a click (title / credits / close-up screens).
			var res := Result.new()
			if TinselFixes.on(TinselFixes.WAITKEY_NO_MOVE):
				var q0 := key_events
				res.wait = func() -> bool: return key_events != q0
				return res
			var k0 := user_events # any key, click or pointer movement (tinlib.cpp WaitKey)
			res.wait = func() -> bool: return user_events != k0
			return res
		"IDLETIME":
			# Seconds since the player last did anything (ScummVM's unit is unverified; DW.SCN waits for 300).
			var res := Result.new()
			res.value = idle_ticks / TICKS_PER_SECOND
			return res
		"RESETIDLETIME":
			idle_ticks = 0
			return Result.new()
		"ENABLEMENU":
			menu_enabled = true
			return Result.new()
		"RESTARTGAME":
			restart_requested = true
			return Result.new()
		"SETPALETTE":
			# SETPALETTE(palette): ChangePalette on the background (tinlib.cpp); SPIRE only.
			background_palette = args[0]
			if background != null and background.player != null:
				background.player.set_palette_override(args[0])
			if TinselFixes.on(TinselFixes.BG_PALETTE_FOLLOWS) and bg_palette_handle != 0 and args[0] != 0:
				# S41 (sheet R90): the sprites that took the background's palette (BG_PALETTE_POKE) share its palette slot in the
				# original, so ChangePalette recolours them with the background; SPIRE's bungee jump changes the palette often
				# and the amazon and the donkey kept the old colours (artifacts)
				bg_palette_handle = args[0]
				for o in objects:
					if not o.is_background and o.player != null:
						o.player.poke_palette(args[0])
			return Result.new()
		"SPLAY":
			# SPLAY(sf, film, x, y, ?, ?, complete)
			var res := Result.new()
			var before := objects.duplicate()
			var o := play_film(args[1], args[2], args[3], args[0], true)
			_mark_escape(ctx, before)
			log_line("%s SPLAY(%d, 0x%08X, %d, %d, ..., %d)%s" % [ctx.name, args[0], args[1], args[2], args[3], args[6], "" if o != null else " [no object]"])
			if args[6] == 1 and o != null:
				res.wait = func() -> bool: return o.finished
			_kill_if_actor_dead(ctx)
			return res
		"WAITFRAME":
			var res := Result.new()
			var actor := args[0]
			var frame := args[1]
			log_line("%s WAITFRAME(%d, %d)" % [ctx.name, actor, frame])
			if int(actor_steps.get(actor, 0)) < frame:
				res.wait = func() -> bool: return int(actor_steps.get(actor, 0)) >= frame
			return res
		"KILLACTOR":
			actor_alive[args[0]] = false
			actor_pos.erase(args[0])
			var km := movers.get_mover(args[0])
			if km != null:
				movers.kill_mover(km)
		"SETACTOR":
			# Actor::EnableActor: a dead actor is re-incarnated AND its script for this scene runs again (so a film that
			# KILLACTOR removed comes back, e.g. RINCEROO's wall when Rincewind leaves)
			if not is_alive(args[0]):
				actor_alive[args[0]] = true
				# S60 (X11): BAR's cactus bottle (actor 103) is put back by a PLAY of the repainted film right after this call; its own
				# script would only run later, after the order has set global 240, and then show nothing (the bottle stayed gone)
				if args[0] == 103 and info != null and info.name.to_upper() == "BAR.SCN" and TinselFixes.on(TinselFixes.CACTUS_NO_WORM):
					return Result.new()
				if tagged_actor_script(args[0]) != 0:
					pending_actor_starts.append(args[0])
			elif TinselFixes.on(TinselFixes.SETACTOR_RESTORES) and actor_displaced.get(args[0], false):
				# S34 (sheet R45): DINING's Windle plays a film with the staff as one of its reels, then SETACTOR 162 to
				# put the staff back. The staff's own film had been replaced and was never restarted, so it stayed gone.
				actor_displaced.erase(args[0])
				pending_actor_restores.append(args[0])
		"DECTAGFONT":
			tag_font_handle = args[0]
		"DECTALKFONT":
			talk_font_handle = args[0]
		"ACTORATTR":
			var c := Color8(clampi(args[1], 0, 255), clampi(args[2], 0, 255), clampi(args[3], 0, 255))
			if args[0] == -1:
				default_actor_colour = c
			else:
				actor_colour[args[0]] = c
		"TALKATTR":
			talk_colour = Color8(clampi(args[0], 0, 255), clampi(args[1], 0, 255), clampi(args[2], 0, 255))
		"TALK":
			return _talk(ctx, args[0], args[1])
		"TALKAT", "TALKATS":
			if args[3] == SAFE_LINE and TinselFixes.on(TinselFixes.SAFE_PAPER_HOLD):
				for po in objects:
					po.release_paper() # PASTINNR: the reading picture is let go as Rincewind starts the line about the safe
			talk_colour = colour_of_actor(args[0])
			return _print(ctx, args[1], args[2], args[3], 0, lib_name == "TALKATS" and args[4] == 2)
		"PRINT":
			return _print(ctx, args[0], args[1], args[3], args[4], args[5] == 2)
		"EVENT":
			var res := Result.new()
			res.value = ctx.event
			log_line("%s EVENT() -> %d" % [ctx.name, res.value])
			return res
		"HELDOBJECT":
			if held_object == MATCHES and ctx.poly == OLD_TIMERS_POLY and _old_timers_gone() and TinselFixes.on(TinselFixes.MATCHES_DEAD_OLD_TIMER):
				# From Act II on the green old timer is dead (lying down, then a gravestone): the matches get a reply instead of bringing him back to life.
				_matches_ctx = ctx
				_matches_g137 = globals[137]
				var talk := _talk(ctx, TinselMoverSystem.TF_NONE, MATCHES_DEAD_TEXT)
				talk.value = held_object
				return talk
			var res := Result.new()
			res.value = held_object
			return res
		"OBJECTHELD":
			hold_object(args[0])
		"CURSORXPOS", "CURSORYPOS":
			var res := Result.new()
			res.value = cursor.x if lib_name == "CURSORXPOS" else cursor.y
			return res
		"PRINTTAG":
			if ctx.poly >= 0 and printed_tag.is_empty():
				printed_tag = {"poly": ctx.poly, "text": args[0]}
			return Result.new()
		"ADDINV1", "ADDINV2", "ADDOPENINV":
			# ADDOPENINV adds to whichever inventory window is open (dropcode scripts use it)
			var box := 1 if lib_name == "ADDINV1" else (2 if lib_name == "ADDINV2" else (inventory_open if inventory_open in [1, 2, 3] else 2))
			add_to_inventory(box, args[0])
		"DELINV":
			for box in inventory:
				inventory[box].erase(args[0])
			if held_object == args[0]:
				held_object = -1
		"ININVENTORY":
			var res := Result.new()
			# The item in the hand counts as carried: ScummVM InInventory is InventoryPos(item) != NOOBJECT and InventoryPos answers
			# INV_HELDNOTIN for the held item. BAR's nail-and-mallet script tests both items while one of them is held.
			res.value = 1 if (inventory[1].has(args[0]) or inventory[2].has(args[0]) or (held_object == args[0] and args[0] > 0)) else 0
			return res
		"INWHICHINV":
			var res := Result.new()
			res.value = 0 if held_object == args[0] else (1 if inventory[1].has(args[0]) else (2 if inventory[2].has(args[0]) else -1))
			return res
		"INVENTORY":
			inventory_open = args[0]
		"CLOSEINVENTORY":
			inventory_open = 0
		"WHICHINVENTORY":
			var res := Result.new()
			res.value = inventory_open
			return res
		"DECINVW":
			inv_window_film = args[0]
		"DECCURSOR":
			cursor_film = args[0]
		"DECCSTRINGS":
			# 20 string ids passed as ordinary arguments (ScummVM: pp -= 19, then a pointer to them).
			config_strings = Array(args).slice(0, 20)
		"DECINV1", "DECINV2", "DECCONVW":
			# (title text, a, b, c, d, e, f, g). INV2 (user: a 2x2 box) is 2,2,1,2,1,2,1 and the
			# conversation window 10,10,1,10,1,10,1, so cols = b and rows = d is assumed. UNVERIFIED.
			var box := 1 if lib_name == "DECINV1" else (2 if lib_name == "DECINV2" else 3)
			# DECINV1/2/CONVW(title, MaxContents, MinW, MinH, StartW, StartH, MaxW, MaxH): sizes in icons (tinlib.cpp)
			inv_config[box] = {"title": args[0], "cols": maxi(1, args[4]), "rows": maxi(1, args[5]), "args": Array(args),
				"min": Vector2i(maxi(1, args[2]), maxi(1, args[3])), "start": Vector2i(maxi(1, args[4]), maxi(1, args[5])),
				"max": Vector2i(maxi(1, args[6]), maxi(1, args[7]))}
		"INVDEPICT":
			obj_table.set_icon_film(args[0], args[1]) # swaps an object's picture (the topic icons highlight this way)
		"CONVERSATION":
			# CONV_PARAM (dialogs.h): CONV_DEF 0, CONV_BOTTOM 1, CONV_END 2, CONV_TOP 3. 0, 1 and 3 all start a conversation
			# and differ only in where the window sits; 1 was once taken for "hide" and the Hublanders in BAR/PASTBAR
			# never got their window (R79).
			match args[0]:
				0, 1, 3:
					if not (conv_active and ctx.event == 7):
						var base: Array = conv_perm if not conv_perm.is_empty() else CONV_PERM_DEFAULT
						inventory[3] = base.duplicate()
						conv_origin = {"actor": ctx.actor_id, "poly": ctx.poly}
						conv_icon = -2
						conv_request = {"icon": -2}
					conv_pos = args[0]
					conv_active = true
					log_line("%s CONVERSATION(start, %d) from actor %d poly %d" % [ctx.name, args[0], ctx.actor_id, ctx.poly])
				_:
					conv_active = false
					conv_request = {}
					if inventory_open == 3:
						inventory_open = 0
					log_line("%s CONVERSATION(end)" % ctx.name)
		"SCANICON":
			var res := Result.new()
			res.value = conv_icon
			return res
		"CONVTOPIC":
			if not conv_perm.has(args[0]):
				conv_perm.append(args[0])
			add_to_inventory(3, args[0])
		"ADDTOPIC":
			add_to_inventory(3, args[0])
		"DELICON":
			inventory[3].erase(args[0])
		"SETINVLIMIT", "SETINVSIZE", "GETINVLIMIT":
			var res := Result.new()
			if lib_name == "GETINVLIMIT":
				res.value = int(inv_config.get(args[0], {}).get("args", [0, 100])[1]) if inv_config.has(args[0]) else 0
				return res
			if inv_config.has(args[0]):
				var cfg: Dictionary = inv_config[args[0]]
				if lib_name == "SETINVLIMIT":
					cfg["args"][1] = args[1] # MaxContents
				elif args.size() >= 7 and args[0] == 2 and inv_resized.has(2) and TinselFixes.on(TinselFixes.RESIZE_POUCH_ONCE):
					pass # S43 (sheet R92): Rincewind's own box is set up by a script once; later scenes never resize it again
				elif args.size() >= 7:
					inv_resized[args[0]] = true
					# SETINVSIZE(box, MinW, MinH, StartW, StartH, MaxW, MaxH): the box takes its start size again
					cfg["min"] = Vector2i(maxi(1, args[1]), maxi(1, args[2]))
					cfg["start"] = Vector2i(maxi(1, args[3]), maxi(1, args[4]))
					cfg["max"] = Vector2i(maxi(1, args[5]), maxi(1, args[6]))
					cfg["cols"] = cfg["start"].x
					cfg["rows"] = cfg["start"].y
					inv_size.erase(args[0])
		"TAGACTOR":
			if info != null and info.name.to_upper() == TinselSceneHopper.FILE_NAME:
				return Result.new() # the hopper tags the Luggage on entry; that would tag it in scenes that have not
			actor_tags[args[0]] = {"text": args[1], "where": args[2]}
		"UNTAGACTOR":
			actor_tags.erase(args[0])
		"PRINTOBJ":
			# Pointed at: the object's name as a tag; any other event: the lead actor says it.
			if ctx.event == TinselInteraction.EV_POINTED:
				printed_tag = {"object": ctx.object_id, "text": args[0]}
				return Result.new()
			return _talk(ctx, TinselMoverSystem.TF_NONE, args[0])
		"KILLEXIT", "SETEXIT":
			exit_enabled[args[0]] = lib_name == "SETEXIT"
		"KILLTAG":
			tag_enabled[args[0]] = false
		"SETTAG":
			tag_enabled[args[0]] = true
		"SETTIMER":
			# SETTIMER(timer, value, up, frame): counts down (or up) once per second, or once per tick if `frame`.
			# Timers are game-wide: they keep running across scene changes (ScummVM keeps them in a global table).
			timers[args[0]] = {"value": args[1], "up": args[2] != 0, "frame": args[3] != 0, "acc": 0}
		"TIMER":
			var res := Result.new()
			res.value = int(timers.get(args[0], {}).get("value", 0))
			return res
		"CONTROL":
			control_on = args[0] != 0
		"PLAYMIDI":
			# PLAYMIDI(handle, loop, complete)
			if music_locked:
				return Result.new() # addition 14: the credits keep one tune going
			midi_handle = args[0]
			music.play(args[0], args[1] == 1)
			if args[2] != 0 and music.is_playing():
				var res := Result.new()
				res.wait = func() -> bool: return not music.is_playing()
				log_line("%s PLAYMIDI(%d, %d, %d)" % [ctx.name, args[0], args[1], args[2]])
				return res
		"STOPMIDI":
			if not music_locked:
				music.stop()
		"TRYPLAYSAMPLE":
			# tinlib.cpp TryPlaySample: if a sample is already playing, just sleep a tick (no lock-up) and skip it.
			if sound.any_active():
				var res := Result.new()
				res.sleep_ticks = 1
				return res
			return call_library(ctx, TinselDw1Library.index_of("PLAYSAMPLE"), args)
		"PLAYSAMPLE":
			# PLAYSAMPLE(sample, complete): not while a voice is speaking
			if samples_locked:
				return Result.new()
			if args[0] == DOOR_SAMPLE and info != null and info.name.to_upper() == "TOILET.SCN" and TinselFixes.on(TinselFixes.CUSTARD_SLOP) and _film_running(CUSTARD_POUR_FILM):
				args[0] = SLOP_SAMPLE # pouring the custard into the dunny can: a slop, not the door that the original's data plays
				_custard_watch = true
			samples_played.append(args[0])
			if sound.speech_active():
				return Result.new()
			var res := Result.new()
			var rain_end := TinselAdditions.rain_deadline(scene_label, args[0]) # addition 9: the monk's rain is cut short
			if rain_end >= 0 and tick_now >= rain_end:
				return res
			if sound.sample_exists(args[0], false):
				var v := sound.play(args[0], false, TinselAdditions.sample_skip_ticks(scene_label, args[0]))
				if _custard_watch and args[0] == SLOP_SAMPLE:
					_custard_voice = v
				if args[1] != 0 and rain_end >= 0:
					res.wait = func() -> bool:
						if tick_now >= rain_end:
							sound.stop(v)
							return true
						return not v.active
				elif args[1] != 0:
					res.wait = func() -> bool: return not v.active
			else:
				res.sleep_ticks = 1 # original: "prevent Glitter lock-up"
			log_line("%s PLAYSAMPLE(%d, %d)%s" % [ctx.name, args[0], args[1], "" if sound.sample_exists(args[0], false) else " [no sample]"])
			return res
		"STOPSAMPLE":
			sound.stop_all()
		"SAMPLEPLAYING":
			var res := Result.new()
			res.value = 1 if sound.any_active() else 0
			return res
		"NEWSCENE":
			var ns := _scene_args(ctx, args)
			var tgt = rm.handles.get_entry(TinselHandleTable.handle_index(int(ns["scene"]))) if rm != null else null
			if tgt != null and tgt.name.to_upper() == "CREDITS.SCN":
				var cr := TinselAdditions.credits_redirect(scene_label)
				if cr == "drop": # addition 14: no idle credits on the title screen
					return Result.new()
				if cr == "start":
					credits_requested = true # the session takes over; this scene is thrown away
					var cres := Result.new()
					cres.wait = func() -> bool: return false
					return cres
			return _request_scene(ctx, ns)
		"HOOKSCENE":
			hook = _scene_args(ctx, args)
		"CLEARHOOKSCENE":
			hook = {}
		"UNHOOKSCENE":
			# The hooked scene is over: the scene that was delayed behind it goes now (tinsel.cpp UnHookScene).
			if not delayed_scene.is_empty():
				var dest := delayed_scene
				delayed_scene = {}
				return _request_scene(ctx, dest)
			log_line("%s UNHOOKSCENE with no delayed scene" % ctx.name)
			return Result.new()
		"SAVESCENE":
			if not (TinselAdditions.on(TinselAdditions.CREDITS_SEQ) and scene_label.to_upper() == "TITLE.SCN"):
				save_requested = true # (the title's idle credits are dropped, so nothing is saved for them either)
		"RESTORESCENE":
			restore_requested = true
			var res := Result.new()
			res.wait = func() -> bool: return scene_released
			log_line("%s RESTORESCENE()" % ctx.name)
			return res
		"SCROLL":
			# SCROLL(x, y, speed, wait): ScrollScreen(EX_USEXY, x, y, speed, speed, wait)
			# ScrollScreen: when escaped (or while waiting and ESC is pressed) the screen jumps straight to the target.
			var tx: int = args[0]
			var ty: int = args[1]
			if ctx.escaped() and TinselFixes.on(TinselFixes.ESCAPE_SKIP):
				scroll = Vector2i(tx, ty)
				left_scroll = 0
				down_scroll = 0
				return Result.new()
			scroll_to(tx, ty, args[2], args[2])
			if args[3] != 0:
				var res := Result.new()
				res.wait = func() -> bool:
					if ctx.escaped() and TinselFixes.on(TinselFixes.ESCAPE_SKIP):
						scroll = Vector2i(tx, ty)
						left_scroll = 0
						down_scroll = 0
						return true
					return not is_scrolling()
				return res
			return Result.new()
		"OFFSET":
			left_scroll = 0
			down_scroll = 0
			scroll = Vector2i(args[0], args[1])
			return Result.new()
		"CAMERA":
			scroll_actor = args[0]
			return Result.new()
		"NOSCROLL":
			set_no_scroll(args[0], args[1], args[2], args[3])
			return Result.new()
		"SCREENXPOS", "SCREENYPOS":
			var res := Result.new()
			res.value = scroll.x if lib_name == "SCREENXPOS" else scroll.y
			return res
		"PREPARESCENE":
			pass # preloads the next scene's data in the original; nothing to do here
		"ACTORSON":
			pass
		_:
			return super.call_library(ctx, index, args)
	stubs_hit[lib_name + " (state only)"] = int(stubs_hit.get(lib_name + " (state only)", 0)) + 1
	log_line("%s %s(%s)" % [ctx.name, lib_name, ", ".join(Array(args).map(func(v): return str(v)))])
	return Result.new()


## Persistent game state moves from the previous scene's host to this one.
func carry_from(old: TinselSceneHost) -> void:
	globals = old.globals.duplicate()
	global_log = old.global_log # one continuous log for the whole game (this scene's own start-up writes are dropped)
	log_tick_offset = old.tick_now + old.log_tick_offset
	inventory = old.inventory.duplicate(true)
	held_object = old.held_object
	held_origin = old.held_origin
	ever_held = old.ever_held.duplicate()
	if TinselFixes.on(TinselFixes.LEAD_AUX_CARRIES):
		movers.carry_lead_aux(old.movers.lead_aux)
	inventory_open = 0 # a window never survives a scene change
	actor_tags = old.actor_tags.duplicate(true) # TAGACTOR is called once (RINCEROO tags the Luggage) and lasts
	inv_window_pos = old.inv_window_pos.duplicate()
	conv_active = false # a conversation never survives a scene change
	inv_scroll = old.inv_scroll.duplicate()
	inv_size = old.inv_size.duplicate()
	inv_resized = old.inv_resized.duplicate()
	lead_tag_text = old.lead_tag_text if lead_tag_text == 0 else lead_tag_text
	if not old.inv_config.is_empty():
		inv_config = old.inv_config.duplicate(true)
		inv_window_film = old.inv_window_film
		cursor_film = old.cursor_film
	hook = old.hook.duplicate()
	timers = old.timers.duplicate(true)
	menu_enabled = old.menu_enabled
	idle_ticks = old.idle_ticks
	user_events = old.user_events
	_last_user_events = old.user_events
	delayed_scene = old.delayed_scene.duplicate()
	if config_strings.is_empty():
		config_strings = old.config_strings.duplicate()
	subtitles = old.subtitles
	music = old.music # one player for the whole game: the tune carries on between scenes

## NEWSCENE and friends: record the request; the caller stays blocked until the session
## releases it (it never returns in a scene that is thrown away, and returns after
## RESTORESCENE in a scene that was saved).
## NEWSCENE/HOOKSCENE arguments as a request. In the scene hopper a box may carry a corrected target (TinselSceneHopper.FIXES);
## the call that returns to the hopper itself is never changed.
func _scene_args(ctx: TinselVmContext, args: Array) -> Dictionary:
	var req := {"scene": args[0] & 0xFFFFFFFF, "entrance": args[1], "transition": args[2]}
	if info != null and info.name.to_upper() == TinselSceneHopper.FILE_NAME and ctx.poly >= 0 \
			and TinselHandleTable.handle_index(req["scene"]) != info.file_index:
		var fix := TinselSceneHopper.fix_for(ctx.poly)
		if not fix.is_empty():
			var fi := rm.handles.find_by_name(String(fix[0]).to_upper() + ".SCN")
			if fi >= 0:
				req["scene"] = TinselHandleTable.make_handle(fi, 0)
				req["entrance"] = int(fix[1])
	return req

func _request_scene(ctx: TinselVmContext, req: Dictionary) -> Result:
	if not hook.is_empty():
		# tinsel.cpp NewScene: with a hooked scene set, the HOOKED scene comes next and the requested one is delayed
		# until the hooked scene calls UNHOOKSCENE. (Not done: the original skips the hook while "cutting" a scene.)
		delayed_scene = req
		req = hook
		hook = {}
	scene_request = req
	scene_released = false
	log_line("%s NEWSCENE(0x%X, %d, %d)" % [ctx.name, req["scene"], req["entrance"], req["transition"]])
	var res := Result.new()
	res.wait = func() -> bool: return scene_released
	return res

# --------------------------------------------------------- camera

func is_scrolling() -> bool:
	return left_scroll != 0 or down_scroll != 0

func scroll_to(x: int, y: int, x_iter: int, y_iter: int) -> void:
	scroll_px.x = x_iter if x_iter != 0 else SCROLLPIXELS
	scroll_px.y = y_iter if y_iter != 0 else SCROLLPIXELS
	left_scroll = x - scroll.x
	down_scroll = y - scroll.y

## SetNoScroll(): a vertical line (x1 == x2) blocks horizontal scrolling across it, a horizontal one vertical scrolling.
func set_no_scroll(x1: int, y1: int, x2: int, y2: int) -> void:
	if x1 == x2 and no_h_scroll.size() < 10:
		no_h_scroll.append({"ln": x1, "c1": y1, "c2": y2})
	elif y1 == y2 and no_v_scroll.size() < 10:
		no_v_scroll.append({"ln": y1, "c1": x1, "c2": x2})

func _blocked(list: Array, line: int, lo: int, hi: int) -> bool:
	for e in list:
		if absi(int(e["ln"]) - line) <= 1 and int(e["c1"]) <= hi and int(e["c2"]) >= lo:
			return true
	return false

## ScrollProcess + MonitorScroll + ScrollImage, once per tick.
func tick_scroll() -> void:
	var bg := _bg_size()
	if bg.x > 320 or bg.y > 200:
		_monitor_scroll(bg)
	if is_scrolling():
		_scroll_image(bg)

func _monitor_scroll(bg: Vector2i) -> void:
	var m := movers.get_mover(scroll_actor if scroll_actor != 0 else TinselMoverSystem.LEAD_ACTOR)
	if m == null or not m.active or m.hidden:
		return
	var nx := m.obj_x
	var ny := m.obj_y
	if nx == _scroll_old.x and ny == _scroll_old.y:
		return
	if nx > scroll.x + 320 - RLDISTANCE and scroll.x < bg.x - 320 and nx > _scroll_old.x:
		if not _blocked(no_h_scroll, scroll.x + 319, scroll.y, scroll.y + 199) and left_scroll <= 0:
			scroll_px.x = SCROLLPIXELS
			left_scroll = RLSCROLL
	elif nx < scroll.x + RLDISTANCE and scroll.x != 0 and nx < _scroll_old.x:
		if not _blocked(no_h_scroll, scroll.x, scroll.y, scroll.y + 199) and left_scroll >= 0:
			scroll_px.x = SCROLLPIXELS
			left_scroll = -RLSCROLL
	if ny > scroll.y + 200 - DDISTANCE and scroll.y < bg.y - 200 and ny > _scroll_old.y:
		if not _blocked(no_v_scroll, scroll.y + 199, scroll.x, scroll.x + 319) and down_scroll <= 0:
			scroll_px.y = SCROLLPIXELS
			down_scroll = UDSCROLL
	elif scroll.y != 0 and ny < scroll.y + UDISTANCE + _scroll_actor_height(m) and ny < _scroll_old.y:
		# scroll.cpp MonitorScroll: the upward trigger distance grows by the actor's height (GetActorBottom - GetActorTop)
		if not _blocked(no_v_scroll, scroll.y, scroll.x, scroll.x + 319) and down_scroll >= 0:
			scroll_px.y = SCROLLPIXELS
			down_scroll = -UDSCROLL
	_scroll_old = Vector2i(nx, ny)

func _scroll_actor_height(m: TinselMoverSystem.Mover) -> int:
	if not TinselFixes.on(TinselFixes.SCROLL_ACTOR_HEIGHT):
		return 0
	return _actor_box(m.actor_id).size.y

func _scroll_image(bg: Vector2i) -> void:
	var max_x := maxi(0, bg.x - 320)
	var max_y := maxi(0, bg.y - 200)
	if left_scroll > 0:
		left_scroll -= scroll_px.x
		if left_scroll < 0:
			scroll.x += left_scroll
			left_scroll = 0
		scroll.x = mini(scroll.x + scroll_px.x, max_x)
	elif left_scroll < 0:
		left_scroll += scroll_px.x
		if left_scroll > 0:
			scroll.x += left_scroll
			left_scroll = 0
		scroll.x = maxi(scroll.x - scroll_px.x, 0)
	if down_scroll > 0:
		down_scroll -= scroll_px.y
		if down_scroll < 0:
			scroll.y += down_scroll
			down_scroll = 0
		scroll.y = mini(scroll.y + scroll_px.y, max_y)
	elif down_scroll < 0:
		down_scroll += scroll_px.y
		if down_scroll > 0:
			scroll.y += down_scroll
			down_scroll = 0
		scroll.y = maxi(scroll.y - scroll_px.y, 0)

# --------------------------------------------------------- walking calls

func _stand_tag(m: TinselMoverSystem.Mover, actor: int, poly: int) -> void:
	var node := world.poly_node(poly)
	var film: int = info.polygons[poly].film
	if film != 0 and _is_lead(actor):
		movers.stand(m, node.x, node.y, film)
	else:
		movers.stand(m, node.x, node.y, 0)

func _swalk(ctx: TinselVmContext, args: PackedInt32Array) -> Result:
	var actor := args[0]
	var x1 := args[1]
	var y1 := args[2]
	var x2 := args[3]
	var y2 := args[4]
	var film := args[5] & 0xFFFFFFFF
	log_line("%s SWALK(%d, %d, %d, %d, %d, 0x%X)" % [ctx.name, actor, x1, y1, x2, y2, film])
	var m := movers.get_mover(actor)
	if m == null:
		log_line("%s: SWALK on actor %d which is not a moving actor" % [ctx.name, actor])
		return Result.new()
	# For the lead actor, lock out the user (if not already locked out)
	var took_control := false
	if _is_lead(actor) and control_on:
		control_on = false
		took_control = true
	var P := TinselPathWorld.Group.PATH
	if world.in_polygon(x1, y1, P) != TinselPathWorld.NOPOLY:
		movers.stand(m, x1, y1, 0) # walking out of a path
	else:
		if world.in_polygon(x2, y2, P) == TinselPathWorld.NOPOLY:
			log_line("%s: SWALK with neither end in a path" % ctx.name)
		movers.stand(m, x2, y2, 0) # get the path's characteristics
		movers.stand(m, x1, y1, 0)
	var res := _walk(ctx, m, x2, y2, film, 0, true)
	if took_control:
		if res.wait.is_valid():
			var inner: Callable = res.wait
			res.wait = func() -> bool:
				if inner.call():
					control_on = true
					return true
				return false
		else:
			control_on = true
	return res

func _walked(ctx: TinselVmContext, args: PackedInt32Array) -> Result:
	var m := movers.get_mover(args[0])
	var x := args[1]
	var y := args[2]
	var film := args[3] & 0xFFFFFFFF
	log_line("%s WALKED(%d, %d, %d, 0x%X)" % [ctx.name, args[0], x, y, film])
	var res := Result.new()
	if m == null or not m.active:
		return res
	var st := {"ticks": 0, "started": false, "walk": 0, "ok": false}
	res.value_fn = func() -> int: return 1 if st["ok"] else 0
	# "Pause before starting the walk": CORO_SLEEP(ONE_SECOND)
	res.wait = func() -> bool:
		if not st["started"]:
			st["ticks"] += 1
			if st["ticks"] < TinselAnimStepper.ONE_SECOND:
				return false
			st["started"] = true
			# Briefly acquire the token to kill off any other normal walk
			movers.get_token(m, ctx)
			movers.free_token(m, ctx)
			st["walk"] = movers.set_actor_dest(m, x, y, false, film)
		if m.moving and st["walk"] == m.walk_number:
			return false
		st["ok"] = st["walk"] == m.walk_number and m.obj_x == x and m.obj_y == y
		return true
	return res

func _walk_tag(ctx: TinselVmContext, args: PackedInt32Array, is_poly: bool) -> Result:
	var actor := args[0]
	var film := args[1] & 0xFFFFFFFF
	var m := movers.get_mover(actor)
	var res := Result.new()
	if m == null or not m.active or ctx.poly < 0:
		log_line("%s: %s needs a standing mover and a polygon event" % [ctx.name, "WALKPOLY" if is_poly else "WALKTAG"])
		return res
	var poly := ctx.poly
	var node := world.poly_node(poly)
	movers.get_token(m, ctx)
	# S44: a second click on an exit while the first exit script has walked the lead out of the path (SWALK to the screen edge) left
	# him with no path to walk back on, so he stood still with control off. From outside every path he walks straight back.
	var outside := TinselFixes.on(TinselFixes.WALK_BACK_INTO_PATH) and not is_poly and world.in_polygon(m.obj_x, m.obj_y, TinselPathWorld.Group.PATH) == TinselPathWorld.NOPOLY
	movers.set_actor_dest(m, node.x, node.y, outside, film)
	var finish := func() -> void:
		if not is_poly:
			_adopt_tag_reel(m, actor, poly)
		movers.free_token(m, ctx)
	if is_poly:
		if not m.moving or movers.mover_is_in_polygon(m, poly):
			finish.call()
			return res
		res.wait = func() -> bool:
			if movers.mover_is_in_polygon(m, poly) or not m.moving:
				finish.call()
				return true
			return false
	else:
		if not m.moving:
			finish.call()
			return res
		res.wait = func() -> bool:
			if m.moving:
				return false
			finish.call()
			return true
	return res

## WalkTag's closing switch: adopt the tag's own reel or direction.
func _adopt_tag_reel(m: TinselMoverSystem.Mover, actor: int, poly: int) -> void:
	var film: int = info.polygons[poly].film
	match film:
		TinselMoverSystem.TF_NONE:
			pass
		TinselMoverSystem.TF_UP:
			m.direction = TinselMoverSystem.Dir.AWAY; movers.set_mover_standing(m)
		TinselMoverSystem.TF_DOWN:
			m.direction = TinselMoverSystem.Dir.FORWARD; movers.set_mover_standing(m)
		TinselMoverSystem.TF_LEFT:
			m.direction = TinselMoverSystem.Dir.LEFTREEL; movers.set_mover_standing(m)
		TinselMoverSystem.TF_RIGHT:
			m.direction = TinselMoverSystem.Dir.RIGHTREEL; movers.set_mover_standing(m)
		_:
			if _is_lead(actor):
				movers.alter_mover(m, film, TinselMoverSystem.Ar.NORMAL)
			else:
				movers.set_mover_standing(m)


# ------------------------------------------------------------------ text

func colour_of_actor(actor: int) -> Color:
	var extra: Variant = TinselAdditions.extra_actor_colour(actor) # actors we invented (additions.gd)
	if extra != null:
		return extra
	if actor == 323 and not actor_colour.has(323) and TinselFixes.on(TinselFixes.OVEREDGE_TEXT_COLOUR):
		return colour_of_actor(7) # S54 (bug 7): OVEREDGE's Rincewind-on-the-handkerchief actor talks like Rincewind
	return actor_colour.get(actor, default_actor_colour)

func font_for(handle: int) -> TinselFont:
	if handle == 0:
		return null
	if not _fonts.has(handle):
		_fonts[handle] = TinselFont.load_font(rm, handle)
	return _fonts[handle]

func text_time(bytes: PackedByteArray) -> int:
	return bytes.size() + TEXT_TIME_BASE + (text_speed * 5 * TEXT_TIME_BASE) / 100

func _bg_size() -> Vector2i:
	return Vector2i(world.bg_width if world.bg_width > 0 else 320, world.bg_height if world.bg_height > 0 else 200)

## ObjectTextOut(..., TXT_CENTER): text centred on x, top at y.
func _make_text(bytes: PackedByteArray, font: TinselFont, colour: Color, x: int, y: int, kind: String) -> TinselTextItem:
	if font == null or bytes.is_empty():
		return null
	var lay := TinselTextLayout.layout(font, bytes, colour)
	var t := TinselTextItem.new()
	t.image = lay.image
	t.top_left = Vector2i(x, y) + lay.offset
	t.kind = kind
	return t

## Print()'s "new feature: don't go off the side of the background".
func _keep_in_background(t: TinselTextItem) -> void:
	var bg := _bg_size()
	var shift := t.right() + 2
	if shift >= bg.x:
		t.move_by(bg.x - shift, 0)
	shift = t.top_left.x - 1
	if shift <= 0:
		t.move_by(-shift, 0)
	if t.bottom() > bg.y:
		t.move_by(0, bg.y - t.bottom())

## GetActorMidTop(): centre x and top y of everything the actor is drawn with.
func _actor_box(actor: int) -> Rect2i:
	var box := Rect2i()
	var first := true
	for o in objects:
		if o.actor_id != actor or o.is_background:
			continue
		var m := movers.get_mover(actor)
		if m != null and m.hidden and o == m.obj:
			continue
		for p in o.player.pieces():
			var r := Rect2i(p.top_left, p.image.get_size())
			box = r if first else box.merge(r)
			first = false
	return box

func _actor_mid_top(actor: int) -> Vector2i:
	var minx := 1000000
	var maxx := -1000000
	var miny := 1000000
	for o in objects:
		if o.actor_id != actor or o.is_background:
			continue
		var m := movers.get_mover(actor)
		if m != null and m.hidden and o == m.obj:
			continue
		for p in o.player.pieces():
			minx = mini(minx, p.top_left.x)
			maxx = maxi(maxx, p.top_left.x + p.image.get_width())
			miny = mini(miny, p.top_left.y)
	if minx > maxx:
		var ap = _actor_position(actor)
		return ap if ap != null else Vector2i(160, 100)
	return Vector2i((minx + maxx) / 2, miny)

## Topmost tagged actor with a visible pixel at (x, y) (world coordinates), or 0.
## An actor is clickable when the scene's actor table gives it a script and TAGACTOR has tagged it.
func actor_at(x: int, y: int) -> int:
	var clickable := {}
	for a in info.tagged_actors:
		if a.code_handle != 0 and actor_tag_text(a.actor_id) != 0 and is_alive(a.actor_id):
			clickable[a.actor_id] = a
	if clickable.is_empty():
		return 0
	var list := draw_list()
	for i in range(list.size() - 1, -1, -1):
		var o := list[i]
		if o.is_background or not clickable.has(o.actor_id):
			continue
		var m := movers.get_mover(o.actor_id)
		if m != null and m.hidden and o == m.obj:
			continue
		if TinselFixes.on(TinselFixes.ACTOR_HOTSPOT):
			if _in_hotspot(o, x, y, _tag_type(o.actor_id)):
				return o.actor_id
			continue
		for p in o.player.pieces():
			var lx: int = x - p.top_left.x
			var ly: int = y - p.top_left.y
			if lx >= 0 and ly >= 0 and lx < p.image.get_width() and ly < p.image.get_height() and p.image.get_pixel(lx, ly).a > 0.0:
				return o.actor_id
	return 0

## Tag area type of an actor: TAGACTOR's third argument; the lead (DECLEAD) uses the default.
func _tag_type(actor: int) -> int:
	if actor_tags.has(actor):
		return int(actor_tags[actor]["where"])
	return 0

## ScummVM pdisplay.cpp InHotSpot (Tinsel 1): x strictly between the sprite's left and right edges; y by tag type:
## TAG_DEF (0) from half-way down to a quarter above the bottom, TAG_Q1TO3 (1) the top three quarters, TAG_Q1TO4 (2) all of it.
## Unverified: the numeric values of the TAG_ constants (assumed 0/1/2) and the exact TAG_DEF band (the two readings of the
## source differ by whether the top is cut at half or a quarter); other values here use the whole box.
func _in_hotspot(o: TinselFilmObject, x: int, y: int, tag_type: int) -> bool:
	var box := Rect2i()
	var first := true
	for p in o.player.pieces():
		var r := Rect2i(p.top_left, p.image.get_size())
		box = r if first else box.merge(r)
		first = false
	if first:
		return false
	var left := box.position.x
	var right := box.end.x
	var top := box.position.y
	var bot := box.end.y
	var h := bot - top
	match tag_type:
		0:
			top += h / 2
			bot -= h / 4
		1:
			bot -= h / 4
	return x > left and x < right and y >= top and y <= bot

## Tag text id of an actor, 0 when it cannot be tagged (TAGACTOR'd actors, and the lead via DECLEAD).
func actor_tag_text(actor: int) -> int:
	if actor_tags.has(actor):
		return actor_tags[actor]["text"]
	if actor == movers.lead_id and lead_tag_text != 0:
		return lead_tag_text
	return 0

func tagged_actor_script(actor: int) -> int:
	for a in info.tagged_actors:
		if a.actor_id == actor:
			return a.code_handle
	return 0

func _add_text(t: TinselTextItem) -> void:
	text_items.append(t)

func _remove_text(t: TinselTextItem) -> void:
	text_items.erase(t)

## ALSHOP, Death's visit: his body fades in (0D047E5C), then the talking head films (0D048068, 0D047FC4) replace it, because they are
## the same actor (58), and he is only a head until the body films come back. The body now stays under the head: a copy of his
## hold film (0D047FF8, the last picture of the fade-in) is kept under another actor number until a body film takes over.
const DEATH_HEAD_TALK := 0x0D048068
const DEATH_HEAD_IDLE := 0x0D047FC4
const DEATH_BODY_TALK := 0x0D0480C4
const DEATH_BODY_HOLD := 0x0D047FF8
const DEATH_FADE_OUT := 0x0D047F54
const DEATH_BODY_ACTOR := 9058
var _death_busy := false
var _death_body: TinselFilmObject

func _spawn_death_body() -> void:
	var saved_last = actor_last_film.get(58, null)
	var was_talking := talking_actors.has(58)
	var was_in_talk := _in_talk_play
	talking_actors.erase(58)
	_in_talk_play = false
	_death_busy = true
	var o := play_film(DEATH_BODY_HOLD, -1, -1)
	_death_busy = false
	_in_talk_play = was_in_talk
	if was_talking:
		talking_actors[58] = true
	if saved_last == null:
		actor_last_film.erase(58)
	else:
		actor_last_film[58] = saved_last
	if o != null:
		o.actor_id = DEATH_BODY_ACTOR
		_death_body = o

func _drop_death_body() -> void:
	if _death_body != null:
		_death_body.finished = true
		objects.erase(_death_body)
	_death_body = null

## ARCH: from Act II on the Chancellor is no longer in his chair (the scene simply does not play him), so the room had a gap there.
## His redrawn, empty chair is put where he sat: his own idle film, cut down to its one seated picture, with him painted out.
const CHAIR_ACTOR := 77
var _chair_done := false

func _chair_tick() -> void:
	if _chair_done or info == null or info.name.to_upper() != "ARCH.SCN" or not TinselFixes.on(TinselFixes.ARCH_EMPTY_CHAIR):
		return
	if tick_now < 3 or globals[281] < 2:
		return
	_chair_done = true
	for o in objects:
		if o.actor_id == CHAIR_ACTOR and not o.finished:
			return # he is there after all
	var o := play_film(TinselChairPatch.SEATED_FILM, -1, -1)
	if o == null:
		return
	o.player.chair_empty = true
	o.player.stepper = TinselAnimStepper.new(TinselCredits.make_script(PackedInt64Array([TinselChairPatch.FRAME]), 1), o.player.stepper.rate)

## SQUARE, SQUARE2, SQUARE3: the Matches on the Old Timers (tag 18). The handler has no check for the acts, so in Acts II-IV, with the green old
## timer lying dead or only a gravestone, it still played his startled jump and set his state back to "alive". Now Rincewind says 3656 and
## the handler stops before it changes anything.
const MATCHES := 262
const OLD_TIMERS_POLY := 18
const MATCHES_DEAD_TEXT := 3656 ## "Try again later... or earlier!"
const OLD_TIMER_STATE := 137
var _matches_ctx: TinselVmContext
var _matches_g137 := 0

func _old_timers_gone() -> bool:
	if info == null or not info.name.to_upper() in ["SQUARE.SCN", "SQUARE2.SCN", "SQUARE3.SCN"]:
		return false
	return globals[281] >= 2

## The handler goes on running after the answer (its own jump, the 425 it stores, no films): when it is over the state is put back as it was.
func _matches_tick() -> void:
	if _matches_ctx == null:
		return
	if _matches_ctx.state == TinselVmContext.State.READY or _matches_ctx.state == TinselVmContext.State.SLEEPING:
		if _matches_ctx.ip >= 0 and not _matches_ctx.killed:
			# still running (the answer is on screen)
			return
	globals[OLD_TIMER_STATE] = _matches_g137
	_matches_ctx = null

const DOOR_SAMPLE := 6514
const SLOP_SAMPLE := 6160
const CUSTARD_POUR_FILM := 0x3680B608 ## TOILET: Rincewind pouring the custard pot into the dunny can
var _custard_watch := false
var _custard_voice: TinselSound.Voice

func _film_running(film: int) -> bool:
	for o in objects:
		if o.film_handle == film and not o.finished:
			return true
	return false

## The slop is cut when the pouring film is over.
func _custard_tick() -> void:
	if _custard_voice != null and not _film_running(CUSTARD_POUR_FILM):
		sound.stop(_custard_voice)
		_custard_voice = null
		_custard_watch = false

const SOAPY_BRUSH := 205
const PLAIN_BRUSH := 204
const LIVERY_SCRUB_FILM := 0x1400C6A4 ## LIVERY: Rincewind scrubbing the bumper bar with the soapy brush
const RAMKIN_PATH_TEXT := 2903 ## "come round the back"
const RAMKIN_PATH_EXIT := 396 ## the Path exit (tag text 4988 at 392,123)
const FLASH_HALF_TICKS := 12 ## half a second on, half a second off (24 ticks a second)
const FLASH_COUNT := 4
var _flash_state := 0 ## 0 none, 1 waiting for her line to finish, 2 flashing
var _flash_seen_talk := false
var _flash_t := 0
var _flash_item: TinselTextItem

## Lady Ramkin's pointer to the path: once her line has finished, the Path tag shows for half a second and goes for half a
## second, four times.
func _path_flash_tick() -> void:
	if _flash_state == 0:
		return
	if _flash_state == 1:
		if talk_depth > 0:
			_flash_seen_talk = true
		elif _flash_seen_talk:
			_flash_state = 2
			_flash_t = 0
		return
	var on := (_flash_t / FLASH_HALF_TICKS) % 2 == 0
	if _flash_t >= FLASH_HALF_TICKS * 2 * FLASH_COUNT:
		on = false
		_flash_state = 0
	if on and _flash_item == null:
		for p in info.polygons:
			if p.id == RAMKIN_PATH_EXIT and p.tag_text != 0:
				var t := _make_text(strings.get_bytes(p.tag_text), font_for(tag_font_handle), TAG_COLOUR, p.tag_x, p.tag_y, "tag")
				if t != null:
					_keep_in_background(t)
					_flash_item = t
					text_items.append(t)
				break
	elif not on and _flash_item != null:
		text_items.erase(_flash_item)
		_flash_item = null
	_flash_t += 1

func _tick_text() -> void:
	# a text whose process was killed must still give back what it took
	for t in text_items.duplicate():
		if t.owner != null and t.owner.is_finished():
			text_items.erase(t)
			if t.cleanup.is_valid():
				t.cleanup.call()
	_chair_tick()
	_matches_tick()
	_update_tag_text()
	_path_flash_tick()
	_custard_tick()

func _update_tag_text() -> void:
	var want_key := ""
	if tags_active and not printed_tag.is_empty() and not top_window: # (no tag text over a TOPPLAY close-up, e.g. the book cover swap)
		want_key = "%d/%d/%d/%d" % [printed_tag.get("poly", -1), printed_tag.get("text", 0), printed_tag.get("actor", -1), printed_tag.get("object", -1)]
	if want_key == _tag_key:
		return
	if _tag_item != null:
		text_items.erase(_tag_item)
		_tag_item = null
	_tag_key = want_key
	if want_key == "":
		return
	var text_id: int = printed_tag.get("text", 0)
	var tx := 0
	var ty := 0
	if printed_tag.has("actor"):
		# UNVERIFIED placement: centred above the actor (the original puts it by the actor's tag point)
		var mt := _actor_mid_top(printed_tag["actor"])
		tx = mt.x
		ty = mt.y - 12
		if TinselFixes.on(TinselFixes.ACTOR_HOTSPOT):
			# original (ScummVM InHotSpot): the tag sits at the middle of the sprite's box, x centred; y is the top of the
			# active band: half-way down (TAG_DEF), a quarter down (TAG_Q1TO3, e.g. the Luggage) or the top (TAG_Q1TO4)
			var box := _actor_box(printed_tag["actor"])
			if box.size.y > 0:
				tx = box.position.x + box.size.x / 2
				match _tag_type(printed_tag["actor"]):
					0: ty = box.position.y + box.size.y / 2
					1: ty = box.position.y + box.size.y / 4
					_: ty = box.position.y
	elif printed_tag.has("object"):
		tx = printed_tag.get("x", scroll.x + 160)
		ty = printed_tag.get("y", scroll.y + 20)
	else:
		var poly: TinselSceneTables.Polygon = info.polygons[printed_tag["poly"]]
		if text_id == 0:
			text_id = poly.tag_text
		tx = poly.tag_x
		ty = poly.tag_y
	var bytes := strings.get_bytes(text_id) if strings != null else PackedByteArray()
	var t := _make_text(bytes, font_for(tag_font_handle), TAG_COLOUR, tx, ty, "tag")
	if t == null:
		return # some tags have no text (original comment: e.g. the "equals" button)
	_keep_in_background(t)
	_tag_item = t
	text_items.append(t)

## tinlib Print(): put text up for a time (0 = "talky": length-based, a left click cuts it short).
## PLR_ESCAPE: bumps both counters (events.cpp: g_escEvents++ and g_leftEvents++). Every ESCON stretch that is running ends.
func press_escape() -> void:
	TinselVmContext.esc_events += 1
	left_events += 1

## True while some script is inside an ESCON..ESCOFF stretch (a cutscene or conversation that Escape can skip).
func escapable_running() -> bool:
	if scheduler_ref == null:
		return false
	for c in scheduler_ref.contexts:
		if not c.is_finished() and c.esc_on:
			return true
	return false

## Called by the VM when a stretch is escaped: a walk ends with the actor standing at its destination (tinlib Walk).
func _mark_escape(ctx: TinselVmContext, before: Array) -> void:
	if not ctx.esc_on or not TinselFixes.on(TinselFixes.ESCAPE_SKIP):
		return
	for o in objects:
		if not before.has(o):
			o.esc_on = true
			o.esc_my = ctx.my_escape

func escape_skip(ctx: TinselVmContext, lib_name: String, args: PackedInt32Array) -> void:
	if args.size() >= 4 and lib_name == "WALK":
		var m := movers.get_mover(args[0])
		if m != null and m.active:
			movers.stop_walk(m, ctx)
			movers.stand(m, args[1], args[2], args[3] & 0xFFFFFFFF)
	elif lib_name == "WALKTAG" and ctx.poly >= 0 and args.size() >= 1:
		var m := movers.get_mover(args[0])
		if m != null and m.active:
			movers.stop_walk(m, ctx)
			_stand_tag(m, args[0], ctx.poly)

func _print(ctx: TinselVmContext, x: int, y: int, text_id: int, time: int, sustain: bool) -> Result:
	var res := Result.new()
	var bytes := strings.get_bytes(text_id) if strings != null else PackedByteArray()
	var voice: TinselSound.Voice = sound.play(text_id, true) if sound.sample_exists(text_id, true) else null
	var t := _make_text(bytes, font_for(talk_font_handle), talk_colour, x, y, "print") if (subtitles or voice == null) else null
	log_line("%s PRINT(%d, %d, text %d \"%s\", time %d)" % [ctx.name, x, y, text_id, strings.get_text(text_id) if strings != null else "", time])
	if t == null and voice == null:
		return res
	if t != null:
		_keep_in_background(t)
		t.owner = ctx
		_add_text(t)
	# A one-element array, not a plain int: a lambda copies plain variables, so the countdown would never go down and a line with no
	# recording would stay up until a click (found while adding the third dungeon cell).
	var ticks := [text_time(bytes) if time == 0 else time * TinselAnimStepper.ONE_SECOND]
	var left0 := left_events
	var cut_short := time == 0 and not sustain
	var early := [text_id == SAFE_LINE_UNSURE and info != null and info.name.to_upper() == "PASTINNR.SCN" and TinselFixes.on(TinselFixes.SAFE_BOX_EARLY)]
	res.wait = func() -> bool:
		var over: bool = (not voice.active) if voice != null else ticks[0] <= 0
		if early[0] and ((voice.ticks_left if voice != null else ticks[0]) <= SAFE_BOX_EARLY_TICKS):
			early[0] = false # PASTINNR: the safe and the box come back half a second before Rincewind finishes the line
			play_film(0x3582B4D4, 0, 0)
			play_film(0x3582B46C, 0, 0)
		if (cut_short and left_events != left0) or over or (ctx.escaped() and TinselFixes.on(TinselFixes.ESCAPE_SKIP)):
			sound.stop(voice)
			if t != null:
				_remove_text(t)
			return true
		ticks[0] -= 1
		return false
	return res

## Can the player act (walk, click things, open the inventory)? Not while a character is talking: a click then only skips
## the line (see interaction.click, which still counts it in left_events).
func input_on() -> bool:
	return control_on and talk_depth == 0

## tinlib TalkOrSay(IS_TALK) for Tinsel 1: TALK(film, text). film 0-4 means "the
## lead actor, facing none/up/down/left/right"; otherwise it is a talk film
## whose actor is the speaker. Takes control and switches tags off meanwhile.
func _talk(ctx: TinselVmContext, hfilm: int, text_id: int) -> Result:
	var res := Result.new()
	var speaker := 0
	var dir_arg := hfilm
	var lead := movers.get_mover(TinselMoverSystem.LEAD_ACTOR)
	if hfilm >= TinselMoverSystem.TF_NONE and hfilm <= TinselMoverSystem.TF_RIGHT:
		speaker = lead.actor_id if lead != null else 0
	else:
		var film := TinselStructs.read_film(rm, hfilm)
		if film == null or film.reels.is_empty():
			log_line("%s TALK: bad film 0x%X" % [ctx.name, hfilm])
			return res
		var pl := TinselReelPlayer.for_film_reel(rm, film, 0, _image_cache)
		speaker = pl.multi_init.id if pl != null else 0
		dir_arg = -1
	if speaker == 0:
		return res
	if not is_alive(speaker):
		ctx.killed = true
		ctx.state = TinselVmContext.State.HALTED
		return res
	var bytes := strings.get_bytes(text_id) if strings != null else PackedByteArray()
	log_line("%s TALK(%d, text %d \"%s\") speaker %d" % [ctx.name, hfilm, text_id, strings.get_text(text_id) if strings != null else "", speaker])
	var took_control := speaker == (lead.actor_id if lead != null else -999) and control_on
	if took_control:
		control_on = false
	var took_tags := tags_active
	tags_active = false
	var m := movers.get_mover(speaker)
	var played_film := 0
	var prev_film := 0
	if m != null:
		var film_to_play := hfilm
		if dir_arg != -1:
			film_to_play = movers.talk_reel(m, dir_arg)
		movers.alter_mover(m, film_to_play, TinselMoverSystem.Ar.PUSHREEL)
	else:
		played_film = hfilm
		prev_film = int(actor_last_film.get(speaker, 0))
		talking_actors[speaker] = true # ScummVM SetActorTalking: the talk film must not become the actor's "latest film"
		_in_talk_play = true
		play_film(hfilm, -1, -1)
		_in_talk_play = false
	var colour := colour_of_actor(speaker)
	var left0 := left_events
	var voice: TinselSound.Voice = sound.play(text_id, true) if sound.sample_exists(text_id, true) else null
	var state := {"ticks": text_time(bytes), "item": null, "first": true, "done": false}
	talk_depth += 1
	var finish := func() -> void:
		if not state["done"]:
			state["done"] = true
			talk_depth = maxi(0, talk_depth - 1)
		sound.stop(voice)
		var item = state["item"]
		if item != null:
			text_items.erase(item)
			state["item"] = null
		if m != null:
			movers.set_mover_standing(m)
			movers.alter_mover(m, 0, TinselMoverSystem.Ar.POPREEL)
		elif played_film != 0:
			talking_actors.erase(speaker)
			prev_film = int(actor_last_film.get(speaker, 0)) # a play during the line only updated this (not shown)
			if prev_film != 0 and text_id == STRANGE_LAST_LINE and STRANGE_TALK_FILMS.has(played_film) and TinselFixes.on(TinselFixes.STRANGE_MAN_NOTE):
				# SQUARE*: after "...", the Strange Man keeps the note in his hands (the talk film frozen on its first picture)
				# until the film of the librarian hitting him starts, instead of flashing back to his note-less idle
				for old in objects:
					if old.actor_id == speaker and old.film_handle == played_film and not old.finished:
						old.player.stepper = TinselAnimStepper.new(old.player.stepper.anim_script, old.player.stepper.rate)
						old.player.stepper.advance_tick()
						old.linger = true
			elif prev_film != 0:
				play_film(prev_film, -1, -1) # back to what the actor was doing before it spoke (or was told to meanwhile)
			else:
				# it had no film of its own: the talk film must not carry on (lips moving after the line)
				for old in objects.duplicate():
					if old.actor_id == speaker and old.film_handle == played_film:
						old.finished = true
						objects.erase(old)
		if took_control:
			control_on = true
		if took_tags:
			tags_active = true
	res.wait = func() -> bool:
		if state["first"]:
			# "allow the play to come in", then put the words over the head
			state["first"] = false
			var at := _actor_mid_top(speaker)
			var t := _make_text(bytes, font_for(talk_font_handle), colour, at.x, at.y, "talk") if (subtitles or voice == null) else null
			if t != null:
				# bottom just above the head, not off the top, not off the sides
				t.move_by(0, at.y - t.bottom() - 2)
				if t.top_left.y < 4:
					t.move_by(0, 4 - t.top_left.y)
				if TinselFixes.on(TinselFixes.TEXT_ON_SCREEN): # R17: keep the whole line inside the visible screen horizontally
					var w: int = t.image.get_width()
					var lo := scroll.x + 2
					var hi := scroll.x + 320 - 2 - w
					var nx := clampi(t.top_left.x, lo, maxi(lo, hi))
					if nx != t.top_left.x:
						t.move_by(nx - t.top_left.x, 0)
				_keep_in_background(t)
				t.owner = ctx
				t.cleanup = finish
				text_items.append(t)
				state["item"] = t
			return false
		# with a voice the line lasts as long as the sample; otherwise by length
		var over: bool = (not voice.active) if voice != null else state["ticks"] <= 0
		if left_events != left0 or over or (ctx.escaped() and TinselFixes.on(TinselFixes.ESCAPE_SKIP)):
			finish.call()
			return true
		state["ticks"] -= 1
		return false
	return res
