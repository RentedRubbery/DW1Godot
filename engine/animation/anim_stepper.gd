class_name TinselAnimStepper
extends RefCounted

## Single-steps one reel's animation script, mirroring InitStepAnimScript /
## StepAnimScript / DoNextFrame (anim.cpp, Tinsel 1 behaviour).
##
## advance_tick() is called once per game tick (24 per second). Every
## `rate` ticks the script executes up to the next frame or HIDE. Ops that
## don't show anything (flips, ADJUST, NOSLEEP) run in the same step.
##
## Rate: ScummVM sets background reel speed from the film frame rate; the
## tick count per frame is ONE_SECOND / frate (24 / frate), not yet checked
## against the player-reel case.

const ONE_SECOND := 24

var anim_script: TinselAnimScript
var rate: int = 1
var finished: bool = false

var _index: int = 0
var _delta: int = 1

## Visible state after the last executed step
var frame_handle: int = 0
var hidden: bool = false
var flip_h: bool = false
var flip_v: bool = false
var adjust_x: int = 0 ## accumulated ADJUST ops (animation point shift)
var adjust_y: int = 0

static func rate_for_film(frame_rate: int) -> int:
	if frame_rate <= 0:
		return 1
	return maxi(1, ONE_SECOND / frame_rate)

func _init(p_script: TinselAnimScript, p_rate: int) -> void:
	anim_script = p_script
	rate = maxi(1, p_rate)
	_delta = 1 # animates on first call

## Returns true when the visible state changed this tick.
func advance_tick() -> bool:
	if finished:
		return false
	_delta -= 1
	if _delta != 0:
		return false
	_delta = rate
	return _do_next_frame()

## anim.cpp SkipFrames() (Tinsel 1): run the script forward past `n` frames
## without showing them, so the next step shows frame n. Used to keep walking
## reels in step with the walker's step count.
func skip_frames(n: int) -> void:
	if n <= 0:
		return
	var guard := 0
	while guard < 10000:
		guard += 1
		var ins: TinselAnimScript.Instr = anim_script.instrs.get(_index)
		if ins == null:
			return
		match ins.op:
			TinselAnimScript.Op.END:
				return # the original treats this as an error
			TinselAnimScript.Op.JUMP:
				_index = ins.next
			TinselAnimScript.Op.HFLIP:
				flip_h = not flip_h; _index = ins.next
			TinselAnimScript.Op.VFLIP:
				flip_v = not flip_v; _index = ins.next
			TinselAnimScript.Op.HVFLIP:
				flip_h = not flip_h; flip_v = not flip_v; _index = ins.next
			TinselAnimScript.Op.ADJUSTX:
				adjust_x += ins.arg_x; _index = ins.next
			TinselAnimScript.Op.ADJUSTY:
				adjust_y += ins.arg_x; _index = ins.next
			TinselAnimScript.Op.ADJUSTXY:
				adjust_x += ins.arg_x; adjust_y += ins.arg_y; _index = ins.next
			TinselAnimScript.Op.NOSLEEP, TinselAnimScript.Op.STOP, TinselAnimScript.Op.HIDE, TinselAnimScript.Op.CALL:
				_index = ins.next
			_:
				if n == 0:
					return
				n -= 1
				_index = ins.next

func _do_next_frame() -> bool:
	var guard := 0
	while guard < 10000:
		guard += 1
		var ins: TinselAnimScript.Instr = anim_script.instrs.get(_index)
		if ins == null:
			finished = true
			return false
		match ins.op:
			TinselAnimScript.Op.END:
				finished = true
				return false
			TinselAnimScript.Op.JUMP:
				_index = ins.next
			TinselAnimScript.Op.HFLIP:
				flip_h = not flip_h; _index = ins.next
			TinselAnimScript.Op.VFLIP:
				flip_v = not flip_v; _index = ins.next
			TinselAnimScript.Op.HVFLIP:
				flip_h = not flip_h; flip_v = not flip_v; _index = ins.next
			TinselAnimScript.Op.ADJUSTX:
				adjust_x += ins.arg_x; _index = ins.next
			TinselAnimScript.Op.ADJUSTY:
				adjust_y += ins.arg_x; _index = ins.next
			TinselAnimScript.Op.ADJUSTXY:
				adjust_x += ins.arg_x; adjust_y += ins.arg_y; _index = ins.next
			TinselAnimScript.Op.NOSLEEP, TinselAnimScript.Op.STOP:
				_index = ins.next
			TinselAnimScript.Op.CALL:
				# ScummVM errors out here; no known script uses it.
				finished = true
				return false
			TinselAnimScript.Op.HIDE:
				hidden = true; _index = ins.next
				return true
			_:
				frame_handle = ins.frame_handle
				hidden = false
				_index = ins.next
				return true
	finished = true
	return false
