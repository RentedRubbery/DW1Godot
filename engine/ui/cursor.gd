class_name TinselCursor
extends RefCounted

## The original pointer (DECCURSOR film): reel 0 is the shining cross, looping; reels 1..N-1 are the sparkle trail.
## ScummVM tinsel/cursor.cpp: when the mouse position changed since the last frame a trail object is created at the
## previous position, round-robin over the trail slots (slot i plays reel i+1); each plays its reel once and is deleted
## when its script finishes. Everything lives in the status playfield (unscrolled) above the scene.
## Frame timing comes from the film's frame rate through the same stepper the scene objects use (24 ticks/s).
## Unverified: ScummVM's exact Z order against the held item, and whether the original keeps the cross while an item is held.

var rm: TinselResourceManager
var film: TinselStructs.Film
var main: TinselReelPlayer
var trails: Array = [] ## slot -> {player, pos} or null
var _next := 0
var _last := Vector2i(-1000, -1000)
var _shared: Dictionary = {}

static func create(p_rm: TinselResourceManager, film_handle: int) -> TinselCursor:
	if film_handle == 0:
		return null
	var f := TinselStructs.read_film(p_rm, film_handle)
	if f == null or f.reels.is_empty():
		return null
	var c := TinselCursor.new()
	c.rm = p_rm
	c.film = f
	c.main = TinselReelPlayer.for_film_reel(p_rm, f, 0, c._shared)
	if c.main == null:
		return null
	for i in f.reels.size() - 1:
		c.trails.append(null)
	return c

## One 24 Hz step with the pointer at `mouse` (screen coordinates); `visible` false removes the trails like DwHideCursor.
func tick(mouse: Vector2i, visible: bool) -> void:
	if not visible:
		for i in trails.size():
			trails[i] = null
		_last = mouse
		return
	if _last != mouse and not trails.is_empty():
		var i := _next
		_next = (_next + 1) % trails.size()
		var pl := TinselReelPlayer.for_film_reel(rm, film, i + 1, _shared)
		if pl != null:
			pl.tick() # "steps it once"
			trails[i] = {"player": pl, "pos": _last}
	_last = mouse
	main.tick()
	for i in trails.size():
		var t: Variant = trails[i]
		if t == null:
			continue
		t["player"].tick()
		if t["player"].stepper.finished:
			trails[i] = null

func _blit(img: Image, pl: TinselReelPlayer, at: Vector2i) -> void:
	for p in pl.pieces():
		img.blend_rect(p.image, Rect2i(Vector2i.ZERO, p.image.get_size()), at + p.top_left)

func compose(img: Image, mouse: Vector2i) -> void:
	for t in trails:
		if t != null:
			_blit(img, t["player"], t["pos"])
	_blit(img, main, mouse)
