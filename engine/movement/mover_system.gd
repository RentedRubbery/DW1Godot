class_name TinselMoverSystem
extends RefCounted

## Moving actors ("movers"): registration, reels, standing, walking along the
## scene's path polygons. A port of ScummVM movers.cpp, move.cpp and the
## mover-facing parts of tinlib.cpp (Stand, DecLead, WalkingActor), Tinsel 1
## behaviour only.
##
## Two things differ structurally from the original and nothing else:
##  * The original runs one coroutine per mover (T1MoverProcess). Here tick()
##    runs the same body once per mover per game tick.
##  * Blocking library calls (Walk, Walked...) are expressed by the scene host
##    as "wait until" callables; the token rules (tinlib GetToken) are kept in
##    this class so a newer walk kills an older one's script, as it does there.
##
## Direction numbering is movers.h: LEFTREEL 0, RIGHTREEL 1, FORWARD 2, AWAY 3,
## and the reel tables are indexed [scale - 1][direction].

const LEAD_ACTOR := -2
const NULL_ACTOR := -1
const MAX_MOVERS := 6
const NUM_MAINSCALES := 5
const NUM_AUXSCALES := 5
const TOTAL_SCALES := 10
const STEPS_MAX := 6
const XMDIST := 4
const YMDIST := 2

enum Dir { LEFTREEL, RIGHTREEL, FORWARD, AWAY }
enum Nps { NOT_IN, GOING_UP, GOING_DOWN, LEAVING, ENTERING }
enum Indiff { NO_PROB, TRY_CENTER, TRY_CORNER, TRY_NEXTCORNER }
enum Ar { NORMAL, PUSHREEL, POPREEL, WALKREEL }

## scene.h TFTYPE: values a "film" argument may take instead of a handle
const TF_NONE := 0
const TF_UP := 1
const TF_DOWN := 2
const TF_LEFT := 3
const TF_RIGHT := 4

# NewCoOrdinates status bits
const XTHERE := 1
const XRESTRICT := 2
const YTHERE := 4
const YRESTRICT := 8
const STUCK := 16
const LEAVING_PATH := 0x100
const ENTERING_BLOCK := 0x200
const ENTERING_MBLOCK := 0x400

const NOPOLY := TinselPathWorld.NOPOLY
## "No real position yet": a play() over a mover that is not in the scene yet
## starts it up here, hidden (movers.h MAGICX / MAGICY).
const MAGICX := -101
const MAGICY := -102

class Mover extends RefCounted:
	var slot: int = 0
	var actor_id: int = 0
	var active: bool = false
	var obj: TinselFilmObject

	var obj_x: int = 0
	var obj_y: int = 0
	var anim_x: int = 0 ## where the object's animation point is (MultiSetAniXY)
	var anim_y: int = 0

	var target_x: int = -1
	var target_y: int = -1
	var itarget_x: int = -1
	var itarget_y: int = -1
	var utarget_x: int = -1
	var utarget_y: int = -1
	var h_ipath: int = NOPOLY
	var h_upath: int = NOPOLY
	var h_cpath: int = NOPOLY
	var h_fnpath: int = NOPOLY

	var direction: int = Dir.LEFTREEL ## zeroed struct in the original
	var scale: int = 0
	var step_count: int = 0
	var walk_number: int = 0
	var walked_from_x: int = 0
	var walked_from_y: int = 0

	var moving: bool = false
	var hidden: bool = false
	var slow_factor: int = 0
	var spec_reel: bool = false
	var walk_reel: bool = false
	var no_path: bool = false
	var ig_path: bool = false
	var stop: bool = false
	var over: bool = false
	var in_difficulty: int = Indiff.NO_PROB
	var npstatus: int = Nps.NOT_IN
	var line: int = 0
	var tline: int = 0

	var last_film: int = 0
	var pushed_film: int = 0

	var walk_reels: Array = [] ## [scale-1] -> Array of 4 film handles
	var stand_reels: Array = []
	var talk_reels: Array = []

	func _init() -> void:
		for s in TinselMoverSystem.TOTAL_SCALES:
			walk_reels.append([0, 0, 0, 0])
			stand_reels.append([0, 0, 0, 0])
			talk_reels.append([0, 0, 0, 0])

var rm: TinselResourceManager
var world: TinselPathWorld
var objects: Array[TinselFilmObject] ## the host's display objects
var movers: Array[Mover] = []
var lead_id: int = 0
var no_blocking: bool = false
var cursor_xy: Vector2i = Vector2i(-1, -1)
var image_cache: Dictionary = {}
var serial_counter: Callable = Callable() ## returns the next object serial
var lead_aux: Dictionary = {} ## scale -> the 12 reels of the lead's latest AUXSCALE for it (S36)
var scaling_reels: Array = [] ## {actor, scale, direction, reels[4]}
var tokens: Dictionary = {} ## slot -> holder (an arbitrary object, normally a VM context)
var kill_holder: Callable = Callable() ## called with a holder that lost its token
var log: Callable = Callable()
var walk_started: Callable = Callable() ## called with the mover when a walk/stand-to-destination begins while it is hidden (R78)
var _slow_var: int = 0 ## move.cpp g_hSlowVar

func _init(p_rm: TinselResourceManager, p_world: TinselPathWorld, p_objects: Array[TinselFilmObject]) -> void:
	rm = p_rm
	world = p_world
	objects = p_objects
	for i in MAX_MOVERS:
		var m := Mover.new()
		m.slot = i
		movers.append(m)

func _log(text: String) -> void:
	if log.is_valid():
		log.call(text)

# ----------------------------------------------------------- registration

func get_mover(ano: int) -> Mover:
	if ano == lead_id or ano == LEAD_ACTOR:
		return movers[0]
	for i in range(1, MAX_MOVERS):
		if movers[i].actor_id == ano:
			return movers[i]
	return null

func register_mover(ano: int) -> Mover:
	if ano == lead_id or ano == LEAD_ACTOR:
		movers[0].actor_id = lead_id
		return movers[0]
	for i in range(1, MAX_MOVERS):
		if movers[i].actor_id == ano:
			return movers[i]
	for i in range(1, MAX_MOVERS):
		if movers[i].actor_id == 0:
			movers[i].actor_id = ano
			return movers[i]
	push_error("Too many moving actors")
	return null

## tinlib.cpp DecLead(): 60 reel handles = 5 scales x (4 walk, 4 stand, 4 talk).
func declare_lead(id: int, reels: PackedInt64Array) -> void:
	lead_id = id
	var m := register_mover(id)
	var k := 0
	for s in 5:
		for j in 4:
			m.walk_reels[s][j] = reels[k]; k += 1
		for j in 4:
			m.stand_reels[s][j] = reels[k]; k += 1
		for j in 4:
			m.talk_reels[s][j] = reels[k]; k += 1
	for s in range(NUM_MAINSCALES, TOTAL_SCALES):
		for j in 4:
			m.walk_reels[s][j] = m.walk_reels[4][j]
			m.stand_reels[s][j] = m.stand_reels[2][j]
			m.talk_reels[s][j] = m.talk_reels[4][j]

## tinlib.cpp WalkingActor(): 40 reel handles = 5 scales x (4 walk, 4 stand).
func declare_walking_actor(id: int, reels: PackedInt64Array) -> void:
	var m := register_mover(id)
	var k := 0
	for s in 5:
		for j in 4:
			m.walk_reels[s][j] = reels[k]; k += 1
		for j in 4:
			m.stand_reels[s][j] = reels[k]; k += 1
	for s in range(NUM_MAINSCALES, TOTAL_SCALES):
		for j in 4:
			m.walk_reels[s][j] = m.walk_reels[4][j]
			m.stand_reels[s][j] = m.stand_reels[2][j]

## tinlib.cpp AuxScale(): walk, stand and talk reels for one auxiliary scale.
func set_aux_scale(m: Mover, scale: int, reels: PackedInt64Array) -> void:
	if scale < 1 or scale > TOTAL_SCALES:
		return
	if m.actor_id == lead_id:
		lead_aux[scale] = reels.duplicate() # S36: the lead's reels outlive the scene (see carry_lead_aux)
	for j in 4:
		m.walk_reels[scale - 1][j] = reels[j]
		m.stand_reels[scale - 1][j] = reels[4 + j]
		m.talk_reels[scale - 1][j] = reels[8 + j]

## S36 (sheet R83): in the original the lead's reel tables belong to the mover and DECLEAD runs once, so the sheet reels
## PASTINNR gives Rincewind at scale 6 are still there in PASTENSU. We re-run DW.SCN's DECLEAD in every scene, so the
## previous scene's AUXSCALE reels are put back (a scene's own AUXSCALE call replaces them again). Unverified.
func carry_lead_aux(old_aux: Dictionary) -> void:
	var m := get_mover(lead_id)
	if m == null:
		return
	for sc in old_aux:
		set_aux_scale(m, sc, old_aux[sc])

func set_scaling_reels(actor: int, scale: int, direction: int, left: int, right: int, forward: int, away: int) -> void:
	scaling_reels.append({"actor": actor, "scale": scale, "direction": direction, "reels": [left, right, forward, away]})

## mareels.cpp ScalingReel() (D_UP = 1, D_DOWN = 0)
func scaling_reel(ano: int, scale1: int, scale2: int, reel: int) -> int:
	var d := 0 if scale1 < scale2 else 1
	for e in scaling_reels:
		if e["actor"] == ano and e["scale"] == scale1 and e["direction"] == d:
			return int(e["reels"][reel])
	return 0

# ------------------------------------------------------------ accessors

func mover_is(m: Mover) -> bool:
	return m.active

func mover_hidden(m: Mover) -> bool:
	return m != null and m.hidden

func mover_moving(m: Mover) -> bool:
	return m.moving

func mover_is_swalking(m: Mover) -> bool:
	return m.moving and m.ig_path

func mover_left(m: Mover) -> int:
	var left := m.anim_x
	var first := true
	for p in m.obj.player.pieces():
		left = p.top_left.x if first else mini(left, p.top_left.x)
		first = false
	return left

func mover_right(m: Mover) -> int:
	var right := -1000000
	for p in m.obj.player.pieces():
		right = maxi(right, p.top_left.x + p.image.get_width())
	if right == -1000000:
		right = m.anim_x
	return right - 1

func mover_is_in_polygon(m: Mover, h: int) -> bool:
	return world.is_in_polygon(m.anim_x, m.anim_y, h)

## tinlib GetToken(): taking a mover's token kills whoever held it.
func get_token(m: Mover, holder: Variant) -> void:
	if tokens.has(m.slot) and tokens[m.slot] != holder:
		var old = tokens[m.slot]
		_release_all(old)
		if kill_holder.is_valid():
			kill_holder.call(old)
	tokens[m.slot] = holder

func free_token(m: Mover, holder: Variant) -> void:
	if tokens.get(m.slot) == holder:
		tokens.erase(m.slot)

func _release_all(holder: Variant) -> void:
	for k in tokens.keys():
		if tokens[k] == holder:
			tokens.erase(k)

# ---------------------------------------------------------------- objects

func _make_player(film_handle: int, speed: int) -> TinselReelPlayer:
	var film := TinselStructs.read_film(rm, film_handle)
	if film == null or film.reels.is_empty():
		return null
	var pl := TinselReelPlayer.for_film_reel(rm, film, 0, image_cache)
	if pl == null:
		return null
	# InitStepAnimScript(anim, obj, script, speed)
	var sp := speed if speed > 0 else TinselAnimStepper.rate_for_film(film.frame_rate)
	pl.stepper = TinselAnimStepper.new(pl.stepper.anim_script, sp)
	return pl

## InitStepAnimScript on the mover's object: swap in a new script, keeping the
## object's current picture until the new script first steps.
func _init_anim(m: Mover, film_handle: int, speed: int) -> bool:
	if m.obj == null:
		_log("mover %d: not on screen yet, film 0x%08X ignored" % [m.actor_id, film_handle]) # e.g. TALK before the actor is placed
		return false
	var pl := _make_player(film_handle, speed)
	if pl == null:
		_log("mover %d: no film 0x%08X" % [m.actor_id, film_handle])
		return false
	var old := m.obj.player
	pl.stepper.frame_handle = old.stepper.frame_handle
	pl.stepper.hidden = old.stepper.hidden
	pl.anim_override = Vector2i(m.anim_x, m.anim_y)
	m.obj.player = pl
	return true

func _set_anim_xy(m: Mover, x: int, y: int) -> void:
	m.anim_x = x
	m.anim_y = y
	m.obj.player.anim_override = Vector2i(x, y)
	m.obj.player.stepper.adjust_x = 0
	m.obj.player.stepper.adjust_y = 0

## actors.cpp AsetZPos()
func _aset_z(m: Mover, y: int, z: int) -> void:
	if z != 0:
		z -= 1
	m.obj.z = y + (z << TinselFilmObject.ZSHIFT)

func set_mover_z(m: Mover, y: int, z_factor: int) -> void:
	if not m.hidden:
		_aset_z(m, y, z_factor)

func _path_z(m: Mover) -> int:
	if m.h_cpath != NOPOLY:
		return world.z_factor(m.h_cpath)
	return world.z_factor(world.first_path_poly())

func hide_mover(m: Mover, sf: int) -> void:
	m.hidden = true
	m.slow_factor = sf
	if m.obj != null:
		m.obj.z = -1

func unhide_mover(m: Mover) -> void:
	m.hidden = false
	if m.obj != null:
		set_mover_z(m, m.obj_y, _path_z(m))

# ------------------------------------------------------- reel management

func set_mover_standing(m: Mover) -> void:
	if m.scale < 1 or m.scale > TOTAL_SCALES:
		_log("mover %d: standing with scale %d" % [m.actor_id, m.scale])
		return
	alter_mover(m, m.stand_reels[m.scale - 1][m.direction], Ar.NORMAL)

## movers.cpp AlterMover()
func alter_mover(m: Mover, film: int, fn: int) -> void:
	if fn == Ar.POPREEL:
		film = m.pushed_film
	if fn == Ar.PUSHREEL:
		m.pushed_film = m.last_film if m.spec_reel else 0
	if film == 0:
		if m.spec_reel:
			set_mover_walk_reel(m, m.direction, m.scale, true)
			m.spec_reel = false
		return
	m.last_film = film
	var rate := 0 # film's own rate
	if not _init_anim(m, film, rate):
		return
	m.step_count = 0
	set_mover_z(m, m.obj_y, _path_z(m))
	if fn == Ar.WALKREEL:
		m.spec_reel = false
		m.walk_reel = true
	else:
		m.spec_reel = true
		m.walk_reel = false
		m.obj.player.stepper.advance_tick()
	if m.hidden:
		m.obj.z = -1

## movers.cpp SetMoverWalkReel()
func set_mover_walk_reel(m: Mover, reel: int, scale: int, force: bool) -> void:
	unhide_mover(m)
	if m.walk_reel:
		return
	if scale < 1 or scale > TOTAL_SCALES:
		scale = 1
	if force or m.scale != scale or m.direction != reel:
		var which := 0
		if m.scale != scale and scale <= NUM_MAINSCALES and m.scale <= NUM_MAINSCALES:
			which = scaling_reel(m.actor_id, m.scale, scale, reel)
		if which == 0:
			which = m.walk_reels[scale - 1][reel]
		if which == 0:
			_log("mover %d: no walk reel (scale %d, dir %d)" % [m.actor_id, scale, reel])
			return
		if m.obj != null and _init_anim(m, which, 1):
			# Synchronised walking reels
			m.obj.player.stepper.skip_frames(m.step_count)
		m.scale = scale
		m.direction = reel

func set_mover_direction(m: Mover, d: int) -> void:
	m.direction = d

# ------------------------------------------------- creation and standing

func _initial_path_checks(m: Mover, x: int, y: int) -> void:
	m.obj_x = x
	m.obj_y = y
	var h := world.in_polygon(x, y, TinselPathWorld.Group.PATH)
	var z: int
	if h != NOPOLY:
		m.h_cpath = h
		if world.is_node_path(h):
			var node := world.nearest_node_within(h, x, y)
			var n := world.npath_node(h, node)
			m.obj_x = n.x
			m.obj_y = n.y
			m.h_fnpath = h
			m.line = node
			m.npstatus = Nps.GOING_UP
		z = world.get_scale(h, m.obj_y)
	else:
		m.no_path = true
		z = world.get_scale(world.first_path_poly(), m.obj_y)
	set_mover_walk_reel(m, Dir.FORWARD, z, false)

## movers.cpp InitMover()
func _init_mover(m: Mover) -> void:
	m.active = false
	m.obj = null
	m.obj_x = 0
	m.obj_y = 0
	m.target_x = -1; m.target_y = -1
	m.itarget_x = -1; m.itarget_y = -1
	m.utarget_x = -1; m.utarget_y = -1
	m.h_ipath = NOPOLY
	m.h_upath = NOPOLY
	m.h_cpath = NOPOLY
	m.over = false
	m.in_difficulty = Indiff.NO_PROB
	m.h_fnpath = NOPOLY
	m.npstatus = Nps.NOT_IN
	m.line = 0
	m.tline = 0
	if m.direction < 0 or m.direction > 3:
		m.direction = Dir.FORWARD
	if m.scale < 0 or m.scale > TOTAL_SCALES:
		m.scale = 1
	m.no_path = false
	m.ig_path = false
	m.hidden = false
	m.stop = false
	m.walk_number = 0
	m.step_count = 0
	m.walk_reel = false
	m.spec_reel = false
	m.last_film = 0
	m.pushed_film = 0
	m.walked_from_x = 0
	m.walked_from_y = 0

## movers.cpp MoverProcessHelper() + MoverProcessCreate()
func create_mover(m: Mover, x: int, y: int) -> bool:
	var first_film: int = m.walk_reels[0][Dir.FORWARD]
	if first_film == 0:
		_log("mover %d: no walk reels declared" % m.actor_id)
		return false
	_init_mover(m)
	# With no object yet, this only settles scale and direction.
	_initial_path_checks(m, x, y)
	var pl := _make_player(first_film, 0)
	if pl == null:
		return false
	pl.stepper.frame_handle = pl.multi_init.frame_handle # the object as MultiInitObject builds it
	var o := TinselFilmObject.new()
	o.player = pl
	o.film_handle = first_film
	o.actor_id = m.actor_id
	o.is_mover = true
	if serial_counter.is_valid():
		o.serial = serial_counter.call()
	m.obj = o
	objects.append(o)
	m.anim_x = m.obj_x
	m.anim_y = m.obj_y
	pl.anim_override = Vector2i(m.obj_x, m.obj_y)
	m.step_count = 0
	set_mover_z(m, m.obj_y, _path_z(m))
	set_mover_standing(m)
	if x != MAGICX and y != MAGICY:
		hide_mover(m, 0) # "allows a play to come in before this appears"
		m.hidden = false
	m.active = true
	return true

## GetMoverTalkReel(): TF_NONE keeps the current facing.
func talk_reel(m: Mover, tf: int) -> int:
	var d := m.direction
	match tf:
		TF_UP: d = Dir.AWAY
		TF_DOWN: d = Dir.FORWARD
		TF_LEFT: d = Dir.LEFTREEL
		TF_RIGHT: d = Dir.RIGHTREEL
	var sc := clampi(m.scale, 1, TOTAL_SCALES)
	return m.talk_reels[sc - 1][d]

## movers.cpp KillMover()
func kill_mover(m: Mover) -> void:
	if m.active:
		m.active = false
		if m.obj != null:
			objects.erase(m.obj)
			m.obj.finished = true
		m.obj = null

## actors.cpp restoreMovement(): after an splay, carry on from where it left off.
func restore_movement(m: Mover, x: int, y: int) -> void:
	if m.obj_x == x and m.obj_y == y:
		return
	m.obj_x = x
	m.obj_y = y
	if m.obj != null:
		# SSetActorDest
		if m.utarget_x != -1 and m.utarget_y != -1:
			var ux := m.utarget_x
			var uy := m.utarget_y
			var ig := m.ig_path
			stand(m, m.obj_x, m.obj_y, 0)
			set_actor_dest(m, ux, uy, ig, 0)
		else:
			stand(m, m.obj_x, m.obj_y, 0)

## tinlib.cpp Stand() for a mover.
func stand(m: Mover, x: int, y: int, film: int) -> void:
	if not m.active:
		if not create_mover(m, x, y):
			return
		match film:
			TF_NONE:
				set_mover_standing(m)
			TF_UP:
				m.direction = Dir.AWAY; set_mover_standing(m)
			TF_DOWN:
				m.direction = Dir.FORWARD; set_mover_standing(m)
			TF_LEFT:
				m.direction = Dir.LEFTREEL; set_mover_standing(m)
			TF_RIGHT:
				m.direction = Dir.RIGHTREEL; set_mover_standing(m)
			_:
				alter_mover(m, film, Ar.NORMAL)
		return
	match film:
		TF_NONE:
			if x != -1 and y != -1:
				position_mover(m, x, y)
		TF_UP, TF_DOWN, TF_LEFT, TF_RIGHT:
			m.direction = {TF_UP: Dir.AWAY, TF_DOWN: Dir.FORWARD, TF_LEFT: Dir.LEFTREEL, TF_RIGHT: Dir.RIGHTREEL}[film]
			if x != -1 and y != -1:
				position_mover(m, x, y)
			set_mover_standing(m)
		_:
			if x != -1 and y != -1:
				position_mover(m, x, y)
			alter_mover(m, film, Ar.NORMAL)

## movers.cpp PositionMover()
func position_mover(m: Mover, x: int, y: int) -> void:
	m.obj_x = x
	m.obj_y = y
	_set_anim_xy(m, x, y)
	var h := world.in_polygon(x, y, TinselPathWorld.Group.PATH)
	if h != NOPOLY:
		m.h_cpath = h
		if world.is_node_path(h):
			var node := world.nearest_node_within(h, x, y)
			var n := world.npath_node(h, node)
			m.obj_x = n.x
			m.obj_y = n.y
			m.h_fnpath = h
			m.line = node
			m.npstatus = Nps.GOING_UP
		else:
			m.h_fnpath = NOPOLY
			m.npstatus = Nps.NOT_IN
		m.scale = world.get_scale(h, m.obj_y)
		set_mover_standing(m)
	else:
		m.no_path = true
		m.h_fnpath = NOPOLY
		m.npstatus = Nps.NOT_IN
		if m.direction < 0 or m.direction > 3:
			m.direction = Dir.FORWARD
		if m.scale < 0 or m.scale > TOTAL_SCALES:
			m.scale = 1

## tinlib StopWalk (Tinsel 1): the walk ends where it is.
func stop_walk(m: Mover, holder: Variant) -> void:
	get_token(m, holder)
	m.stop = true
	free_token(m, holder)

# ------------------------------------------------------------ per tick

## T1MoverProcess body for every active mover.
func tick() -> void:
	for m in movers:
		if not m.active:
			continue
		if m.spec_reel:
			if not m.hidden:
				m.obj.player.stepper.advance_tick()
		else:
			do_move_actor(m)

# ------------------------------------------------------------ directions

## move.cpp GetDirection() with the default YB_X2 bias.
func get_direction(fromx: int, fromy: int, tox: int, toy: int, lastreel: int, h_path: int) -> int:
	var xchange := 0
	var ychange := 0
	var xdir := "none" # none, left, right, no
	var ydir := "none" # none, up, down, no
	var reel := lastreel
	if h_path != NOPOLY and world.reel_type(h_path) == TinselPathWorld.REEL_VERT:
		xdir = "no"
	elif tox == -1:
		xdir = "none"
	else:
		xchange = tox - fromx
		if xchange > 0:
			xdir = "right"
		elif xchange < 0:
			xchange = -xchange
			xdir = "left"
	if h_path != NOPOLY and world.reel_type(h_path) == TinselPathWorld.REEL_HORIZ:
		ydir = "no"
	elif toy == -1:
		ydir = "none"
	else:
		ychange = toy - fromy
		if ychange > 0:
			ydir = "down"
		elif ychange < 0:
			ychange = -ychange
			ydir = "up"
	ychange += ychange # YB_X2

	if xdir == "no":
		match ydir:
			"down": reel = Dir.FORWARD
			"up": reel = Dir.AWAY
			_:
				if reel != Dir.AWAY:
					reel = Dir.FORWARD
	elif ydir == "no":
		match xdir:
			"left": reel = Dir.LEFTREEL
			"right": reel = Dir.RIGHTREEL
			_:
				if reel != Dir.LEFTREEL:
					reel = Dir.RIGHTREEL
	elif xdir != "none" or ydir != "none":
		if xdir == "none":
			reel = Dir.FORWARD if ydir == "down" else Dir.AWAY
		elif ydir == "none":
			reel = Dir.LEFTREEL if xdir == "left" else Dir.RIGHTREEL
		else:
			var dont_bother := false
			if xchange <= 4 and ychange <= 4:
				match reel:
					Dir.LEFTREEL:
						if xdir == "left": dont_bother = true
					Dir.RIGHTREEL:
						if xdir == "right": dont_bother = true
					Dir.FORWARD:
						if ydir == "down": dont_bother = true
					Dir.AWAY:
						if ydir == "up": dont_bother = true
			if not dont_bother:
				if xchange > ychange:
					reel = Dir.LEFTREEL if xdir == "left" else Dir.RIGHTREEL
				else:
					reel = Dir.FORWARD if ydir == "down" else Dir.AWAY
	return reel

# ----------------------------------------------------- mover collision

## movers.cpp InMoverBlock()
func in_mover_block(m: Mover, x: int, y: int) -> Mover:
	var ca_x := m.obj_x
	if m.h_fnpath != NOPOLY or no_blocking:
		return null
	var ca_l := mover_left(m) + x - ca_x
	var ca_r := mover_right(m) + x - ca_x
	for t in movers:
		if t == m or not t.active:
			continue
		if t.h_fnpath != NOPOLY:
			continue
		if absi(y - t.anim_y) > 2:
			continue
		if ca_r <= mover_left(t):
			continue
		if ca_l >= mover_right(t):
			continue
		return t
	return null

# --------------------------------------------------------- the stepping

## move.cpp NewCoOrdinates()
func new_coordinates(fromx: int, fromy: int, target_x: int, target_y: int, over: bool, bodge: bool, m: Mover) -> Dictionary:
	var r := {"target_x": target_x, "target_y": target_y, "newx": fromx, "newy": fromy, "s1": 0, "s2": 0, "hs2p": NOPOLY, "collision": null}
	var s1 := 0
	var tx := target_x
	var ty := target_y
	if (tx == m.utarget_x and (ty == -1 or ty == m.utarget_y)) or (ty == m.utarget_y and (tx == -1 or tx == m.utarget_x)):
		over = false

	var sidesteps := 0 if tx == -1 else tx - fromx
	sidesteps = absi(sidesteps)
	var depthsteps := 0 if ty == -1 else ty - fromy
	depthsteps = absi(depthsteps)
	var sidem := 0
	var depthm := 0
	if sidesteps != 0 and depthsteps > sidesteps:
		depthm = YMDIST
		sidem = depthm * sidesteps / depthsteps
		if sidem == 0:
			sidem = 1
	elif depthsteps != 0 and sidesteps > depthsteps:
		sidem = XMDIST
		depthm = sidem * depthsteps / sidesteps
		if depthm == 0:
			if bodge:
				depthm = 1
		elif depthm > YMDIST:
			depthm = YMDIST
	else:
		sidem = XMDIST if sidesteps != 0 else 0
		depthm = YMDIST if depthsteps != 0 else 0

	var newx := fromx
	var newy := fromy
	if tx == -1:
		s1 |= XTHERE
	else:
		if tx > fromx:
			newx += sidem
			if newx == tx:
				s1 |= XTHERE
			elif newx > tx:
				if not over:
					newx = tx
				else:
					tx = newx
				s1 |= XTHERE
		elif tx < fromx:
			newx -= sidem
			if newx == tx:
				s1 |= XTHERE
			elif newx < tx:
				if not over:
					newx = tx
				else:
					tx = newx
				s1 |= XTHERE
		else:
			tx = -1
			s1 |= XTHERE
	if ty == -1:
		s1 |= YTHERE
	else:
		if ty > fromy:
			newy += depthm
			if newy == ty:
				s1 |= YTHERE
			elif newy > ty:
				if not over:
					newy = ty
				else:
					ty = newy
				s1 |= YTHERE
		elif ty < fromy:
			newy -= depthm
			if newy == ty:
				s1 |= YTHERE
			elif newy < ty:
				if not over:
					newy = ty
				else:
					ty = newy
				s1 |= YTHERE
		else:
			ty = -1
			s1 |= YTHERE

	r["target_x"] = tx
	r["target_y"] = ty
	r["newx"] = newx
	r["newy"] = newy
	r["s1"] = s1
	if s1 == (XTHERE | YTHERE):
		return r

	var s2 := 0
	var hs2p := NOPOLY
	if not m.no_path and not m.ig_path:
		var P := TinselPathWorld.Group.PATH
		var B := TinselPathWorld.Group.BLOCK
		# Must stay in a path polygon.
		if world.in_polygon(newx, newy, P) == NOPOLY:
			s2 = LEAVING_PATH
			if newx != fromx and world.in_polygon(newx, fromy, P) != NOPOLY and world.in_polygon(newx, fromy, B) == NOPOLY:
				newy = fromy
				s1 |= YRESTRICT
			elif newy != fromy and world.in_polygon(fromx, newy, P) != NOPOLY and world.in_polygon(fromx, newy, B) == NOPOLY:
				newx = fromx
				s1 |= XRESTRICT
			else:
				newx = fromx
				newy = fromy
				r["target_x"] = -1
				r["target_y"] = -1
				s1 |= STUCK
				r.merge({"newx": newx, "newy": newy, "s1": s1, "s2": s2, "hs2p": hs2p}, true)
				return r
		# Must stay out of blocking polygons.
		var hb := world.in_polygon(newx, newy, B)
		if hb != NOPOLY:
			s2 = ENTERING_BLOCK
			hs2p = hb
			if newx != fromx and world.in_polygon(newx, fromy, B) == NOPOLY and world.in_polygon(newx, fromy, P) != NOPOLY:
				newy = fromy
				s1 |= YRESTRICT
			elif newy != fromy and world.in_polygon(fromx, newy, B) == NOPOLY and world.in_polygon(fromx, newy, P) != NOPOLY:
				newx = fromx
				s1 |= XRESTRICT
			else:
				newx = fromx
				newy = fromy
				r["target_x"] = -1
				r["target_y"] = -1
				s1 |= STUCK
		# Must stay out of moving actors' blocking polygons.
		var ma := in_mover_block(m, newx, newy)
		if ma != null:
			if in_mover_block(m, m.obj_x, m.obj_y) == null:
				s2 = ENTERING_MBLOCK
				hs2p = -1
				r["collision"] = ma
				if newx != fromx and in_mover_block(m, newx, fromy) == null \
						and world.in_polygon(newx, fromy, B) == NOPOLY and world.in_polygon(newx, fromy, P) != NOPOLY:
					newy = fromy
					s1 |= YRESTRICT
				elif newy != fromy and in_mover_block(m, fromx, newy) == null \
						and world.in_polygon(fromx, newy, B) == NOPOLY and world.in_polygon(fromx, newy, P) != NOPOLY:
					newx = fromx
					s1 |= XRESTRICT
				else:
					newx = fromx
					newy = fromy
					r["target_x"] = -1
					r["target_y"] = -1
					s1 |= STUCK
	r["newx"] = newx
	r["newy"] = newy
	r["s1"] = s1
	r["s2"] = s2
	r["hs2p"] = hs2p
	return r

enum Cgt { NOTL, NOTB, NOT2, OK, MAY }

## move.cpp CanGetThere()
func _can_get_there(m: Mover, tx: int, ty: int) -> int:
	var target_x := tx
	var target_y := ty
	var x := m.obj_x
	var y := m.obj_y
	var guard := 0
	while target_x != -1 or target_y != -1:
		guard += 1
		if guard > 5000:
			return Cgt.NOT2
		var r := new_coordinates(x, y, target_x, target_y, m.over, false, m)
		target_x = r["target_x"]
		target_y = r["target_y"]
		var s1: int = r["s1"]
		var s2: int = r["s2"]
		if s1 == (XTHERE | YTHERE):
			return Cgt.OK
		elif s1 == (XTHERE | YRESTRICT) or s1 == (YTHERE | XRESTRICT):
			return Cgt.MAY
		elif s1 & STUCK:
			if s2 == LEAVING_PATH:
				return Cgt.NOTL
			return Cgt.NOTB
		elif x == r["newx"] and y == r["newy"]:
			return Cgt.NOT2
		x = r["newx"]
		y = r["newy"]
	return Cgt.MAY

func _set_mover_ult_dest(m: Mover, x: int, y: int) -> void:
	m.utarget_x = x
	m.utarget_y = y
	m.h_upath = world.in_polygon(x, y, TinselPathWorld.Group.PATH)

## move.cpp SetMoverIntDest()
func _set_mover_int_dest(m: Mover, x: int, y: int) -> void:
	var h_tpath := world.in_polygon(x, y, TinselPathWorld.Group.PATH)
	if m.h_cpath == h_tpath or m.ig_path or (h_tpath != NOPOLY and world.is_in_polygon(m.obj_x, m.obj_y, h_tpath)):
		m.itarget_x = x
		m.itarget_y = y
		m.h_ipath = h_tpath
	elif world.is_adjacent_path(m.h_cpath, h_tpath):
		if not world.is_node_path(h_tpath):
			if _can_get_there(m, x, y) == Cgt.NOTL:
				var c := world.nearest_corner(x, y, m.h_cpath, h_tpath)
				x = c.x
				y = c.y
			m.itarget_x = x
			m.itarget_y = y
		else:
			var node := world.nearest_end_node(h_tpath, m.obj_x, m.obj_y)
			var n := world.npath_node(h_tpath, node)
			m.itarget_x = n.x
			m.itarget_y = n.y
		m.h_ipath = h_tpath
	else:
		var h_ipath := world.get_path_on_the_way(m.h_cpath, h_tpath)
		if h_ipath == NOPOLY and (m.h_cpath == NOPOLY or h_tpath == NOPOLY):
			# Off every path (or aiming off every path): no route exists, so head straight for the target
			# and let the normal stepping code stop at the path edge. Unverified against the original.
			m.itarget_x = x
			m.itarget_y = y
			m.h_ipath = h_tpath
		elif h_ipath != NOPOLY:
			if not world.is_node_path(h_ipath):
				if _can_get_there(m, x, y) == Cgt.OK:
					m.itarget_x = x
					m.itarget_y = y
				else:
					var c := world.poly_center(h_ipath)
					m.itarget_x = c.x
					m.itarget_y = c.y
			else:
				var node := world.nearest_end_node(h_ipath, m.obj_x, m.obj_y)
				var n := world.npath_node(h_ipath, node)
				m.itarget_x = n.x
				m.itarget_y = n.y
			m.h_ipath = h_ipath
	m.in_difficulty = Indiff.NO_PROB

## move.cpp SetMoverDest(): short-term destination and the reel for it.
func _set_mover_dest(m: Mover, x: int, y: int) -> void:
	m.target_x = x
	m.target_y = y
	m.in_difficulty = Indiff.NO_PROB
	var reel := get_direction(m.obj_x, m.obj_y, x, y, m.direction, m.h_cpath)
	var scale := world.get_scale(m.h_cpath, m.obj_y)
	if scale != m.scale or reel != m.direction:
		set_mover_walk_reel(m, reel, scale, false)

func _got_there(m: Mover) -> void:
	m.target_x = -1; m.target_y = -1
	m.itarget_x = -1; m.itarget_y = -1
	m.utarget_x = -1; m.utarget_y = -1
	if m.obj_x == m.walked_from_x and m.obj_y == m.walked_from_y:
		# GotThereWithoutMoving: look towards the cursor
		if not m.spec_reel:
			var reel := get_direction(m.obj_x, m.obj_y, cursor_xy.x, cursor_xy.y, m.direction, m.h_cpath)
			if reel != m.direction:
				set_mover_walk_reel(m, reel, m.scale, false)
	# (ReTagActor: tags are not simulated yet)
	set_mover_standing(m)
	m.moving = false

## move.cpp SetNextDest()
func _set_next_dest(m: Mover) -> void:
	var x := m.obj_x
	var y := m.obj_y
	var target_x := m.itarget_x
	var target_y := m.itarget_y
	var lstatus := 0

	if absi(x - target_x) < XMDIST and absi(y - target_y) < YMDIST:
		if target_x == m.utarget_x and target_y == m.utarget_y:
			_got_there(m)
			return
		else:
			_set_mover_int_dest(m, m.utarget_x, m.utarget_y)

	if m.no_path or m.ig_path:
		_set_mover_dest(m, target_x, target_y)
		m.over = false
		return

	var h_npoly := m.h_fnpath
	var fall_to_leaving := false
	match m.npstatus:
		Nps.ENTERING:
			var znode := world.nearest_end_node(h_npoly, x, y)
			var nn: Vector2i
			if znode != 0:
				m.npstatus = Nps.GOING_DOWN
				m.line = znode - 1
				nn = world.npath_node(h_npoly, znode - 1)
			else:
				m.npstatus = Nps.GOING_UP
				m.line = znode
				nn = world.npath_node(h_npoly, 1)
			_set_mover_dest(m, nn.x, nn.y)
			if world.num_nodes(h_npoly) == 2 and absi(m.obj_x - m.target_x) < XMDIST and absi(m.obj_y - m.target_y) < YMDIST:
				m.npstatus = Nps.LEAVING
				fall_to_leaving = true
			else:
				m.over = true
				return
		Nps.LEAVING:
			fall_to_leaving = true
		Nps.GOING_UP:
			var i := m.line
			if i + 1 == m.tline and h_npoly == m.h_upath:
				m.line = i + 1
				_set_mover_dest(m, m.utarget_x, m.utarget_y)
				m.over = false
				return
			else:
				i += 1
				i += 1
				if i < world.num_nodes(h_npoly):
					var nn := world.npath_node(h_npoly, i)
					_set_mover_dest(m, nn.x, nn.y)
					m.line = i - 1
					m.over = not (absi(m.utarget_x - m.target_x) < XMDIST and absi(m.utarget_y - m.target_y) < YMDIST)
					return
				else:
					m.npstatus = Nps.LEAVING
					_set_mover_int_dest(m, m.utarget_x, m.utarget_y)
					target_x = m.itarget_x
					target_y = m.itarget_y
		Nps.GOING_DOWN:
			var i := m.line
			if i - 1 == m.tline and h_npoly == m.h_upath:
				_set_mover_dest(m, m.utarget_x, m.utarget_y)
				m.line = i - 1
				m.over = false
				return
			else:
				i -= 1
				if i >= 0:
					var nn := world.npath_node(h_npoly, i)
					_set_mover_dest(m, nn.x, nn.y)
					m.line -= 1
					m.over = not (absi(m.utarget_x - m.target_x) < XMDIST and absi(m.utarget_y - m.target_y) < YMDIST)
					return
				else:
					m.npstatus = Nps.LEAVING
					_set_mover_int_dest(m, m.utarget_x, m.utarget_y)
					target_x = m.itarget_x
					target_y = m.itarget_y
		_:
			pass
	if fall_to_leaving:
		_set_mover_int_dest(m, m.utarget_x, m.utarget_y)
		target_x = m.itarget_x
		target_y = m.itarget_y

	# See if it can get there directly. There may be an intermediate
	# destination to head for.
	var guard := 0
	while target_x != -1 or target_y != -1:
		guard += 1
		if guard > 5000:
			_log("mover %d: SetNextDest loop guard" % m.actor_id)
			break
		var s_tx := target_x
		var s_ty := target_y
		var r := new_coordinates(x, y, target_x, target_y, m.over, false, m)
		target_x = r["target_x"]
		target_y = r["target_y"]
		var s1: int = r["s1"]
		var s2: int = r["s2"]
		var hs2p: int = r["hs2p"]
		var nextx: int = r["newx"]
		var nexty: int = r["newy"]
		var collision = r["collision"]

		if s1 != (XTHERE | YTHERE) and x == nextx and y == nexty:
			var ss1 := s1
			var ss2 := s2
			var shs2p := hs2p
			target_x = s_tx
			target_y = s_ty
			r = new_coordinates(x, y, target_x, target_y, m.over, true, m)
			target_x = r["target_x"]
			target_y = r["target_y"]
			s1 = r["s1"]
			s2 = r["s2"]
			hs2p = r["hs2p"]
			nextx = r["newx"]
			nexty = r["newy"]
			if r["collision"] != null:
				collision = r["collision"]
			if x == nextx and y == nexty:
				s1 = ss1
				s2 = ss2
				hs2p = shs2p

		if s1 == (XTHERE | YTHERE):
			_set_mover_dest(m, nextx, nexty)
			m.over = false
			break
		elif (s1 & STUCK) or s1 == (XRESTRICT + YRESTRICT) or s1 == (XTHERE | YRESTRICT) or s1 == (YTHERE | XRESTRICT):
			if s2 & ENTERING_BLOCK:
				var c := world.blocking_corner(hs2p, m.obj_x, m.obj_y, m.itarget_x, m.itarget_y)
				_set_mover_dest(m, c.x, c.y)
				m.over = false
			elif s2 & ENTERING_MBLOCK:
				if in_mover_block(m, m.utarget_x, m.utarget_y) != null:
					_set_mover_ult_dest(m, x, y)
					_set_mover_dest(m, x, y)
				elif collision != null:
					var eb := _init_extra_block(m, collision)
					var c := world.blocking_corner(eb, m.obj_x, m.obj_y, m.itarget_x, m.itarget_y)
					_set_mover_dest(m, c.x, c.y)
					m.over = false
			else:
				# Currently, this is as far as we can go.
				var h_path := world.in_polygon(m.itarget_x, m.itarget_y, TinselPathWorld.Group.PATH)
				if h_path != m.h_ipath:
					if m.h_ipath != NOPOLY and world.is_in_polygon(m.itarget_x, m.itarget_y, m.h_ipath):
						h_path = m.h_ipath
				if m.in_difficulty == Indiff.NO_PROB:
					var pc := world.poly_center(h_path)
					_set_mover_dest(m, pc.x, pc.y)
					m.in_difficulty = Indiff.TRY_CENTER
					m.over = false
				elif m.in_difficulty == Indiff.TRY_CENTER:
					var c := world.nearest_corner(x, y, m.h_cpath, m.h_ipath)
					_set_mover_dest(m, c.x, c.y)
					m.in_difficulty = Indiff.TRY_CORNER
					m.over = false
				elif m.in_difficulty == Indiff.TRY_CORNER:
					var c := world.nearest_corner(x, y, m.h_cpath, m.h_ipath)
					_set_mover_dest(m, c.x, c.y)
					m.in_difficulty = Indiff.TRY_NEXTCORNER
					m.over = false
			break
		elif ((lstatus & YRESTRICT) and not (s1 & YRESTRICT)) or ((lstatus & XRESTRICT) and not (s1 & XRESTRICT)):
			_set_mover_dest(m, nextx, nexty)
			m.over = false
			break

		x = nextx
		y = nexty

		# Change of path polygon?
		var h_path2 := world.in_polygon(x, y, TinselPathWorld.Group.PATH)
		if m.h_cpath != h_path2 and (m.h_cpath == NOPOLY or not world.is_in_polygon(x, y, m.h_cpath)) \
				and not world.is_adjacent_path(m.h_cpath, m.h_ipath):
			if h_path2 != NOPOLY and world.is_node_path(h_path2) and m.h_fnpath != h_path2 and m.npstatus != Nps.LEAVING:
				var node := world.nearest_end_node(h_path2, x, y)
				var n := world.npath_node(h_path2, node)
				_set_mover_dest(m, n.x, n.y)
				m.over = true
			elif h_path2 != NOPOLY and not world.is_in_polygon(m.itarget_x, m.itarget_y, h_path2) \
					and (m.h_cpath == NOPOLY or not world.is_in_polygon(m.itarget_x, m.itarget_y, m.h_cpath)):
				var pc2 := world.poly_center(h_path2)
				_set_mover_dest(m, pc2.x, pc2.y)
				m.over = true
			else:
				_set_mover_dest(m, m.itarget_x, m.itarget_y)
			break
		lstatus = s1

func _init_extra_block(m: Mover, ta: Mover) -> int:
	return world.init_extra_block(m.obj_x, mover_left(m), mover_right(m), ta.anim_y, mover_left(ta), mover_right(ta))

## move.cpp SetOffWithinNodePath()
func _set_off_within_node_path(m: Mover, start_path: int, dest_path: int, tx: int, ty: int) -> void:
	if start_path == dest_path:
		if m.line == m.tline:
			_set_mover_dest(m, m.utarget_x, m.utarget_y)
			m.over = false
		elif m.line < m.tline:
			var n := world.npath_node(start_path, m.line + 1)
			_set_mover_dest(m, n.x, n.y)
			m.npstatus = Nps.GOING_UP
		else:
			var n := world.npath_node(start_path, m.line)
			_set_mover_dest(m, n.x, n.y)
			m.npstatus = Nps.GOING_DOWN
	else:
		var h_ipath := world.get_path_on_the_way(start_path, dest_path)
		var endnode: int
		if h_ipath == NOPOLY:
			endnode = world.nearest_end_node(start_path, tx, ty)
		elif not world.is_node_path(h_ipath):
			var c := world.poly_center(h_ipath)
			endnode = world.nearest_end_node(start_path, c.x, c.y)
		else:
			endnode = world.near_end_node(start_path, h_ipath)
		if m.npstatus == Nps.LEAVING and endnode == world.nearest_end_node(start_path, m.obj_x, m.obj_y):
			pass # leave it be
		elif endnode != 0:
			var n := world.npath_node(start_path, m.line + 1)
			_set_mover_dest(m, n.x, n.y)
			m.npstatus = Nps.GOING_UP
		else:
			var n := world.npath_node(start_path, m.line)
			_set_mover_dest(m, n.x, n.y)
			m.npstatus = Nps.GOING_DOWN

## move.cpp SetActorDest(): start a walk. Returns the walk number, 0 if the
## walk was over before it began.
func set_actor_dest(m: Mover, click_x: int, click_y: int, ig_path: bool, film: int) -> int:
	if m.hidden and walk_started.is_valid():
		walk_started.call(m)
	m.walk_number += 1
	m.stop = false
	m.over = false
	m.walked_from_x = m.obj_x
	m.walked_from_y = m.obj_y
	m.moving = true
	m.ig_path = ig_path
	# (Tinsel 1: the lead's tag is switched off while it walks - not simulated)
	if film != 0:
		alter_mover(m, film, Ar.WALKREEL)
	else:
		alter_mover(m, 0, Ar.NORMAL)

	var tx: int
	var ty: int
	if ig_path:
		tx = click_x
		ty = click_y
	else:
		var dest = world.work_out_destination(click_x, click_y)
		if dest == null:
			_got_there(m)
			return 0
		tx = dest.x
		ty = dest.y

	if absi(tx - m.obj_x) < XMDIST and absi(ty - m.obj_y) < YMDIST:
		_got_there(m)
		return 0

	var dest_path := NOPOLY
	if not ig_path:
		dest_path = world.in_polygon(tx, ty, TinselPathWorld.Group.PATH)
		if world.is_node_path(dest_path):
			var best := world.find_best_point(dest_path, tx, ty)
			tx = best["x"]
			ty = best["y"]
			m.tline = best["line"]

	_set_mover_ult_dest(m, tx, ty)
	_set_mover_int_dest(m, tx, ty)

	var start_path := m.h_fnpath
	if start_path != NOPOLY and not ig_path:
		_set_off_within_node_path(m, start_path, dest_path, tx, ty)
	else:
		_set_next_dest(m)
	return m.walk_number

func _check_scale(m: Mover, h_path: int, ypos: int) -> void:
	var scale := world.get_scale(h_path, ypos)
	if scale != m.scale:
		set_mover_walk_reel(m, m.direction, scale, false)

func _not_moving(m: Mover, x: int, y: int) -> void:
	m.target_x = -1
	m.target_y = -1
	if absi(x - m.utarget_x) < XMDIST and absi(y - m.utarget_y) < YMDIST:
		_got_there(m)
		return
	if m.itarget_x != -1 or m.itarget_y != -1:
		_set_next_dest(m)
	elif m.utarget_x != -1 or m.utarget_y != -1:
		_set_mover_int_dest(m, m.utarget_x, m.utarget_y)
		_set_next_dest(m)

## move.cpp EnteringNewPath()
func _entering_new_path(m: Mover, h_path: int, x: int, y: int) -> void:
	m.h_cpath = h_path
	if h_path == NOPOLY:
		m.h_fnpath = NOPOLY
		m.npstatus = Nps.NOT_IN
		return
	if world.is_node_path(h_path):
		var firstnode := world.nearest_end_node(h_path, x, y)
		var lastnode := -1
		if h_path != m.h_upath:
			if m.ig_path:
				lastnode = world.nearest_end_node(h_path, m.utarget_x, m.utarget_y)
			else:
				var h_ipath := world.get_path_on_the_way(h_path, m.h_upath)
				if not world.is_node_path(h_ipath):
					var c := world.poly_center(h_ipath)
					lastnode = world.nearest_end_node(h_path, c.x, c.y)
				else:
					lastnode = world.near_end_node(h_path, h_ipath)
		if lastnode != -1 and world.num_nodes(h_path) == 2:
			var n1 := world.npath_node(h_path, firstnode)
			var n2 := world.npath_node(h_path, lastnode)
			if n1 == n2:
				firstnode = lastnode
		if lastnode == firstnode:
			m.h_fnpath = NOPOLY
			m.npstatus = Nps.NOT_IN
			_set_mover_int_dest(m, m.utarget_x, m.utarget_y)
			_set_next_dest(m)
		else:
			m.over = true
			m.npstatus = Nps.ENTERING
			m.h_fnpath = h_path
			m.line = firstnode - 1 if firstnode != 0 else firstnode
			if m.line == m.tline and h_path == m.h_upath:
				_set_mover_int_dest(m, m.utarget_x, m.utarget_y)
				_set_mover_dest(m, m.utarget_x, m.utarget_y)
			else:
				var n := world.npath_node(h_path, firstnode)
				if absi(m.obj_x - n.x) < XMDIST and absi(m.obj_y - n.y) < YMDIST:
					m.npstatus = Nps.ENTERING
					m.h_fnpath = h_path
					_set_next_dest(m)
				else:
					_set_mover_dest(m, n.x, n.y)
		return
	m.h_fnpath = NOPOLY
	m.npstatus = Nps.NOT_IN
	if world.is_poly_corner(h_path, m.itarget_x, m.itarget_y):
		return
	_set_mover_int_dest(m, m.utarget_x, m.utarget_y)
	_set_next_dest(m)

## move.cpp Move()
func _move(m: Mover, newx: int, newy: int, h_path: int) -> void:
	m.obj_x = newx
	m.obj_y = newy
	_set_anim_xy(m, newx, newy)
	set_mover_z(m, newy, world.z_factor(h_path) if h_path != NOPOLY else 0)
	m.obj.player.stepper.advance_tick()
	if m.obj.player.stepper.finished:
		# The end of a scale-change reel: revert to the normal walking reel
		m.walk_reel = false
		m.step_count = 0
		set_mover_walk_reel(m, m.direction, m.scale, true)
	m.step_count += 1
	if m.step_count >= STEPS_MAX:
		m.step_count = 0

## move.cpp MoveActor()
func move_actor(m: Mover) -> void:
	if m.target_x == -1 and m.target_y == -1:
		return
	if m.stop:
		_got_there(m)
		m.stop = false
		m.walk_number += 1
		set_mover_standing(m)
		return
	if m.hidden:
		# During swalk()s, movement while hidden may be slowed down.
		_slow_var += 1
		if _slow_var < m.slow_factor:
			return
		_slow_var = 0
	var s_tx := m.target_x
	var s_ty := m.target_y
	var r := new_coordinates(m.obj_x, m.obj_y, m.target_x, m.target_y, m.over, false, m)
	m.target_x = r["target_x"]
	m.target_y = r["target_y"]
	var newx: int = r["newx"]
	var newy: int = r["newy"]
	if newx == m.obj_x and newy == m.obj_y:
		m.target_x = s_tx
		m.target_y = s_ty
		r = new_coordinates(m.obj_x, m.obj_y, m.target_x, m.target_y, m.over, true, m)
		m.target_x = r["target_x"]
		m.target_y = r["target_y"]
		newx = r["newx"]
		newy = r["newy"]
		if newx == m.obj_x and newy == m.obj_y:
			_not_moving(m, newx, newy)
			return

	var new_path := false
	var h_path := world.in_polygon(newx, newy, TinselPathWorld.Group.PATH)
	if h_path == NOPOLY:
		if m.no_path:
			_move(m, newx, newy, m.h_cpath)
			return
		h_path = m.h_cpath # marginally outside, or ig_path
	elif m.no_path:
		m.no_path = false
		new_path = true
	elif h_path != m.h_cpath:
		if m.h_cpath != NOPOLY and world.is_in_polygon(newx, newy, m.h_cpath):
			h_path = m.h_cpath

	_check_scale(m, h_path, newy)

	var ma := in_mover_block(m, newx, newy)
	if ma != null:
		if in_mover_block(m, m.utarget_x, m.utarget_y) != null:
			_got_there(m)
			return
		if in_mover_block(m, m.obj_x, m.obj_y) == null:
			var eb := _init_extra_block(m, ma)
			var c := world.blocking_corner(eb, m.obj_x, m.obj_y, m.itarget_x, m.itarget_y)
			_set_mover_dest(m, c.x, c.y)
			return

	_move(m, newx, newy, h_path)
	if h_path != m.h_cpath or new_path:
		_entering_new_path(m, h_path, newx, newy)

## move.cpp DoMoveActor()
func do_move_actor(m: Mover) -> void:
	var wasx := m.obj_x
	var wasy := m.obj_y
	move_actor(m)
	if (m.target_x != -1 or m.target_y != -1) and wasx == m.obj_x and wasy == m.obj_y:
		move_actor(m)
