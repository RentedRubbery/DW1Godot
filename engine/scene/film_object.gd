class_name TinselFilmObject
extends RefCounted

## One playing reel of a film (ScummVM: the object + ANIM that t1PlayReel
## drives). Removed from the display list when its script finishes.

const ZSHIFT := 10 ## actors.h; z factor is shifted by this in AsetZPos

var player: TinselReelPlayer
var film_handle: int = 0
var column: int = 0
var actor_id: int = 0 ## MULTI_INIT id of the reel
var z: int = 0
var finished: bool = false
var steps: int = 0 ## film frames elapsed (ScummVM StoreActorSteps)
var is_background: bool = false
var is_mover: bool = false ## driven by TinselMoverSystem, not by tick()
var hides_mover: TinselMoverSystem.Mover ## set when this play hides a moving actor
var splay: bool = false ## from SPLAY: restore the mover's walk afterwards
## Escape (ScummVM play.cpp t1PlayReel): a film started inside ESCON stops and is removed as soon as Escape is pressed.
var esc_on: bool = false
var esc_my: int = 0
var screen_fixed: bool = false ## TOPPLAY: lives in the status playfield, which does not scroll
var replaced: bool = false ## another reel took over this actor
var serial: int = 0 ## insertion order, breaks Z/Y ties
## PASTINNR 3582BC98 reel 0 (Rincewind reading the paper, then the safe opens): the reading picture (frame 75) is held, the
## film's step count running on so the script still gets to its next line, until text 4908 starts.
const SAFE_FILM := 0x3582BC98
const SAFE_HOLD_STEP := 76 ## steps = frame index + 1
var paper_held := false
var _paper_steps := 0 ## the step count to carry on from when the hold is let go
var _paper_done := false
var linger := false ## frozen on its current picture until another film takes the actor over
var _tick_in_frame: int = 0

func top_y() -> int:
	var ps := player.pieces()
	return ps[0].top_left.y if not ps.is_empty() else 0

func lowest_initial() -> int:
	## MultiLowest of the freshly initialised object
	var low := -1000000
	for p in player.initial_pieces():
		low = maxi(low, p.top_left.y + p.image.get_height())
	if low == -1000000 and TinselFixes.on(TinselFixes.EMPTY_FRAME_Z):
		# ScummVM MultiLowest starts from MultiHighest, i.e. the object's own y position, so an empty first frame still
		# sorts where the object is (play.cpp then adds the actor's z factor)
		var oy := 0
		if player.anim_override != null:
			oy = player.anim_override.y
		else:
			oy = player.multi_init.y
		return oy - 1
	return low - 1

## Let the reading picture go: the film carries on from frame 76 and its step count is put back in line with the picture.
func release_paper() -> void:
	if paper_held:
		paper_held = false
		_paper_done = true
		steps = _paper_steps

## Advance one tick; returns true if the script finished this tick.
func tick() -> bool:
	if finished:
		return true
	if linger:
		return false
	if player.stepper.finished and _holds_at_end():
		return false # the reel is over but its picture stays up until another film takes the actor over (or the scene ends)
	# t1PlayReel: stepCount cycles 0..speed-1; frameCount++ when it wraps to 0
	if _tick_in_frame == 0:
		steps += 1
	_tick_in_frame += 1
	if _tick_in_frame == player.stepper.rate:
		_tick_in_frame = 0
	if film_handle == SAFE_FILM and column == 0 and not _paper_done and TinselFixes.on(TinselFixes.SAFE_PAPER_HOLD):
		if paper_held:
			return false # picture and tick count stand still apart from the steps below
		if steps == SAFE_HOLD_STEP:
			paper_held = true # this tick still shows frame 75; the ones after it do not move on
			_paper_steps = steps
	var hold := hold_range()
	if not hold.is_empty():
		if steps > hold["from"] and steps <= hold["to"]:
			return false # S55: the reel stays on the frame it reached
		if steps == int(hold["to"]) + 1:
			for _skip in int(hold["to"]) - int(hold["from"]):
				player.tick() # S55: jump over the repeated faces, on to the scream
	player.tick()
	if player.stepper.finished and not _holds_at_end():
		finished = true
	return finished

## Films whose last picture stays on screen when they end (the original drops the sprite for a moment before the next film starts).
## DUNGEON 31839894: the Fool being stretched on the rack; he vanished until his next film started.
const HOLD_AT_END := {0x31839894: true}

func _holds_at_end() -> bool:
	if film_handle == SAFE_FILM:
		return TinselFixes.on(TinselFixes.SAFE_PAPER_HOLD) # its last picture stays until the hammer films replace it
	return HOLD_AT_END.has(film_handle) and TinselFixes.on(TinselFixes.FOOL_HOLDS_AFTER_STRETCH)

## S55 (bug 5, X5): CUTPUB's troll (actor 310, reel 0 of film 3B80A5F8) is one 116-frame reel: a 12-frame cycle of faces repeats
## through frames 0-53, then frames 54-66 are the scream (the troll cowering, mouth open), frames 67-85 the door going off, and
## the cycle comes back. He should stay on the scared face (frame 11, counting from 0) through the repeats and then play the
## scream: the reel holds after step 12 and, at step 55, jumps over frames 12-53 to frame 54. The film's step count keeps
## running so the script's WAITFRAME(310, 116) still ends at the same time.
const HOLDS := {0x3B80A5F8: {"column": 0, "from": 12, "to": 54}}

func hold_range() -> Dictionary:
	if not HOLDS.has(film_handle) or column != HOLDS[film_handle]["column"] or not TinselFixes.on(TinselFixes.TROLL_HOLDS_SCARED):
		return {}
	return HOLDS[film_handle]
