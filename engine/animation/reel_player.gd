class_name TinselReelPlayer
extends RefCounted

## Plays one reel of a film: a MULTI_INIT (position, z, flags) plus an
## animation script. Produces the list of image pieces to draw for the
## current frame.
##
## Piece model (multiobj.cpp, object.cpp): one piece per image in the frame
## list; a piece's top-left is the object's animation point minus that
## image's animation offset. The animation point starts at MULTI_INIT x/y and
## moves with ADJUST ops. Flips are not rendered yet (none occur in the data).
##
## Palettes: every image is decoded with its own palette (verified on all
## 65,899 film images: pixel values never exceed the image's own palette
## size), so no shared-DAC emulation is needed for display.

class Piece extends RefCounted:
	var image: Image
	var top_left: Vector2i = Vector2i.ZERO
	var image_handle: int = 0

var rm: TinselResourceManager
var multi_init: TinselStructs.MultiInit
var stepper: TinselAnimStepper
var z: int = 0
## Set by PLAY(x, y): replaces the MULTI_INIT animation point (MultiSetAniXY).
var anim_override: Variant = null ## Vector2i or null
var errors: PackedStringArray = PackedStringArray()

var repaint_worm := 0 ## S60 (X11): the cactus-juice bottle's worm: 0 as drawn, 1 pink (before use), 2 painted out (put back)
var swap_images: Array = [] ## Addition 17: pictures drawn in place of the film's own, one after the other (SQUARE's worm)
var swap_every := 24
var swap_pos := Vector2i.ZERO
var _swap_ticks := 0
var translucent := 1.0 ## Addition 15: how solid this reel is drawn (ALSHOP's smoke); below 1 its pictures get see-through
var addition_leaf := false ## Addition 5: draw the hero-calculator fig leaf into this reel's picture
var _image_cache: Dictionary = {} ## image handle -> {image, ani_x, ani_y}
var _frame_cache: Dictionary = {} ## frame handle -> PackedInt64Array

static func for_film_reel(p_rm: TinselResourceManager, film: TinselStructs.Film, reel_index: int, shared_cache: Dictionary = {}) -> TinselReelPlayer:
	if reel_index < 0 or reel_index >= film.reels.size():
		return null
	var p := TinselReelPlayer.new()
	p.rm = p_rm
	var reel := film.reels[reel_index]
	p.multi_init = TinselStructs.read_multi_init(p_rm, reel.mobj_handle)
	if p.multi_init == null:
		return null
	p.z = p.multi_init.z
	var sc := TinselAnimScript.decode(p_rm, reel.script_handle)
	p.errors.append_array(sc.errors)
	p.stepper = TinselAnimStepper.new(sc, TinselAnimStepper.rate_for_film(film.frame_rate))
	if not shared_cache.is_empty():
		p._image_cache = shared_cache
	return p

## Advance one game tick (24/s). Returns true when the picture changed.
func tick() -> bool:
	_swap_ticks += 1
	return stepper.advance_tick()

func is_visible() -> bool:
	if not swap_images.is_empty():
		return true
	return stepper.frame_handle != 0 and not stepper.hidden

## Pieces of the current frame (empty before the first tick or when hidden).
func pieces() -> Array[Piece]:
	var out: Array[Piece] = []
	if not swap_images.is_empty():
		var sp := Piece.new()
		sp.image = swap_images[(_swap_ticks / swap_every) % swap_images.size()]
		sp.top_left = swap_pos
		out.append(sp)
		return out
	if not is_visible():
		return out
	var fh := stepper.frame_handle
	if not _frame_cache.has(fh):
		_frame_cache[fh] = TinselStructs.read_frame(rm, fh)
	return _pieces_for(fh)

## Pieces of the MULTI_INIT's own first frame (what MultiInitObject builds
## before any script step); used to compute the initial Z.
func initial_pieces() -> Array[Piece]:
	return _pieces_for(multi_init.frame_handle)

func _pieces_for(fh: int) -> Array[Piece]:
	var out: Array[Piece] = []
	if fh == 0:
		return out
	if not _frame_cache.has(fh):
		_frame_cache[fh] = TinselStructs.read_frame(rm, fh)
	var base_x: int = multi_init.x
	var base_y: int = multi_init.y
	if anim_override != null:
		base_x = anim_override.x
		base_y = anim_override.y
	var anim_x: int = base_x + stepper.adjust_x
	var anim_y: int = base_y + stepper.adjust_y
	for ih in _frame_cache[fh]:
		var entry = _image_for(ih)
		if entry == null:
			continue
		var p := Piece.new()
		p.image = entry.image
		p.image_handle = ih
		p.top_left = Vector2i(anim_x - entry.ani_x, anim_y - entry.ani_y)
		if fh == 0x1D00F378 and TinselFixes.on(TinselFixes.PASTHIDE_JUMP_FRAME):
			p.top_left.y += 688 # the data says -764; every other frame of the reel sits at -76
		out.append(p)
	return out

## SETPALETTE: draw this player's pictures with another palette (the background's, in the original).
var reel_palette: int = 0 ## S45: palette poked into this reel's first image, used for every frame
var _reel_cache := {}
var palette_override: int = 0
var _override_cache := {}

func set_palette_override(handle: int) -> void:
	palette_override = handle
	_override_cache.clear()

## play.cpp PokeInPalette: the reel's first image is drawn with the background palette from now on.
func poke_palette(pal_handle: int) -> void:
	if multi_init.frame_handle == 0 or pal_handle == 0:
		return
	if TinselFixes.on(TinselFixes.OBJECT_PALETTE_FROM_FIRST):
		# S45 (sheet R90): the original's object takes its palette from its first image and keeps it for every later frame,
		# so a poked reel shows ALL its frames in the background palette, not just the first one
		reel_palette = pal_handle
		_reel_cache.clear()
	if not _frame_cache.has(multi_init.frame_handle):
		_frame_cache[multi_init.frame_handle] = TinselStructs.read_frame(rm, multi_init.frame_handle)
	var imgs = _frame_cache[multi_init.frame_handle]
	if imgs.is_empty():
		return
	var ih: int = imgs[0]
	var hd := TinselStructs.read_image(rm, ih)
	var pal := TinselStructs.read_palette(rm, pal_handle)
	if hd == null or pal == null:
		return
	var r := TinselImageDecoder.decode(rm, hd, pal)
	if r != null:
		_image_cache[ih] = {"image": r.image, "ani_x": hd.ani_x, "ani_y": hd.ani_y}

## Palette handle of this reel's first image (the background film's gives BgPal()).
func first_palette_handle() -> int:
	if multi_init.frame_handle == 0:
		return 0
	var imgs = TinselStructs.read_frame(rm, multi_init.frame_handle)
	if imgs.is_empty():
		return 0
	var hd := TinselStructs.read_image(rm, imgs[0])
	return hd.palette_handle if hd != null else 0

func _image_for(ih: int):
	if translucent < 1.0:
		var tkey := -ih - 1 - 0x400000000
		if not _repaint_cache.has(tkey):
			var tb = _image_for_base(ih)
			var tent = null
			if tb != null:
				var tim: Image = tb["image"].duplicate()
				tim.convert(Image.FORMAT_RGBA8)
				for y in tim.get_height():
					for x in tim.get_width():
						var c := tim.get_pixel(x, y)
						if c.a > 0.0:
							tim.set_pixel(x, y, Color(c.r, c.g, c.b, c.a * translucent))
				tent = {"image": tim, "ani_x": tb["ani_x"], "ani_y": tb["ani_y"]}
			_repaint_cache[tkey] = tent
		return _repaint_cache[tkey]
	if addition_leaf:
		var lkey := -ih - 1 - 0x200000000
		if not _repaint_cache.has(lkey):
			var base = _image_for_base(ih)
			var lent = null
			if base != null:
				var lim: Image = base["image"].duplicate()
				lim.convert(Image.FORMAT_RGBA8)
				var icon := _hero_pouch_icon() if TinselAdditions.hero_cover == "pouch" else null
				if icon != null:
					TinselAdditions.paint_hero_pouch(lim, icon)
				else:
					TinselAdditions.paint_hero_leaf(lim)
				lent = {"image": lim, "ani_x": base["ani_x"], "ani_y": base["ani_y"]}
			_repaint_cache[lkey] = lent
		return _repaint_cache[lkey]
	if repaint_worm != 0:
		var key := -ih - 1 - 0x100000000 * (repaint_worm - 1) # a different entry in the shared cache from the original picture
		if not _repaint_cache.has(key):
			var orig = _image_for_base(ih)
			var ent = null
			if orig != null:
				var im: Image = orig["image"].duplicate()
				im.convert(Image.FORMAT_RGBA8)
				var src: Image = im.duplicate()
				# The worm: black (000000) pixels and the near-black (00001f) one at its foot that is inside the bottle (the bottle's own
				# outline touches the edge or transparency and is kept). Pink: the top two pixels #ff5bb7, the rest #83005b, as in the
				# barman's frame of him picking the bottle up.
				var worm: Array = []
				for y in im.get_height():
					for x in im.get_width():
						var c := src.get_pixel(x, y)
						if c.a > 0.5 and c.r < 0.02 and c.g < 0.02 and (c.b < 0.02 or (c.b < 0.2 and _inside(src, x, y))):
							worm.append(Vector2i(x, y))
				for n in worm.size():
					var col := Color8(0x7f, 0xff, 0x7f) # painted out: the bottle's own light green
					if repaint_worm == 1:
						col = Color8(0xff, 0x5b, 0xb7) if n < 2 else Color8(0x83, 0x00, 0x5b) # as in the barman's frame
					im.set_pixel(worm[n].x, worm[n].y, col)
				ent = {"image": im, "ani_x": orig["ani_x"], "ani_y": orig["ani_y"]}
			_repaint_cache[key] = ent
		return _repaint_cache[key]
	if chair_empty and ih == TinselChairPatch.IMAGE:
		var hkey := -ih - 1 - 0x400000000
		if not _repaint_cache.has(hkey):
			var hb = _image_for_base(ih)
			var hent = null
			if hb != null:
				var him: Image = hb["image"].duplicate()
				him.convert(Image.FORMAT_RGBA8)
				TinselChairPatch.paint(him)
				hent = {"image": him, "ani_x": hb["ani_x"], "ani_y": hb["ani_y"]}
			_repaint_cache[hkey] = hent
		return _repaint_cache[hkey]
	if TinselFixes.on(TinselFixes.CUP_SEE_THROUGH) and TinselCupPatch.applies_to(rm, ih):
		var ckey := -ih - 1 - 0x300000000
		if not _repaint_cache.has(ckey):
			var cb = _image_for_base(ih)
			var cent = null
			if cb != null:
				var cim: Image = cb["image"].duplicate()
				cim.convert(Image.FORMAT_RGBA8)
				TinselCupPatch.paint(cim)
				cent = {"image": cim, "ani_x": cb["ani_x"], "ani_y": cb["ani_y"]}
			_repaint_cache[ckey] = cent
		return _repaint_cache[ckey]
	return _image_for_base(ih)

var chair_empty := false ## ARCH: the Chancellor taken out of his seated picture (TinselChairPatch)
var _repaint_cache := {}

## Rincewind's money pouch: the picture of inventory object 284's icon film, decoded here from the game's own data (nothing is stored).
func _hero_pouch_icon() -> Image:
	var film := TinselStructs.read_film(rm, TinselAdditions.HERO_POUCH_ICON_FILM)
	if film == null or film.reels.is_empty():
		return null
	var mi := TinselStructs.read_multi_init(rm, film.reels[0].mobj_handle)
	if mi == null:
		return null
	var imgs := TinselStructs.read_frame(rm, mi.frame_handle)
	if imgs.is_empty():
		return null
	var e = _image_for_plain(imgs[0])
	return e["image"] if e != null else null

static func _inside(im: Image, x: int, y: int) -> bool:
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var q: Vector2i = Vector2i(x, y) + d
		if q.x < 0 or q.y < 0 or q.x >= im.get_width() or q.y >= im.get_height() or im.get_pixel(q.x, q.y).a < 0.5:
			return false
	return true

func _image_for_base(ih: int):
	if palette_override != 0:
		if _override_cache.has(ih):
			return _override_cache[ih]
		var e = null
		var h0 := TinselStructs.read_image(rm, ih)
		var p0 := TinselStructs.read_palette(rm, palette_override)
		if h0 != null and p0 != null:
			var r0 := TinselImageDecoder.decode(rm, h0, p0)
			if r0 != null:
				e = {"image": r0.image, "ani_x": h0.ani_x, "ani_y": h0.ani_y}
		_override_cache[ih] = e
		return e
	if reel_palette != 0:
		if _reel_cache.has(ih):
			return _reel_cache[ih]
		var e2 = null
		var h1 := TinselStructs.read_image(rm, ih)
		var p1 := TinselStructs.read_palette(rm, reel_palette)
		if h1 != null and p1 != null:
			var r1 := TinselImageDecoder.decode(rm, h1, p1)
			if r1 != null:
				e2 = {"image": r1.image, "ani_x": h1.ani_x, "ani_y": h1.ani_y}
		_reel_cache[ih] = e2
		return e2
	return _image_for_plain(ih)

func _image_for_plain(ih: int):
	if _image_cache.has(ih):
		return _image_cache[ih]
	var entry = null
	var hd := TinselStructs.read_image(rm, ih)
	if hd != null:
		var pal := TinselStructs.read_palette(rm, hd.palette_handle)
		if pal != null:
			var r := TinselImageDecoder.decode(rm, hd, pal)
			if r != null:
				entry = {"image": r.image, "ani_x": hd.ani_x, "ani_y": hd.ani_y}
	_image_cache[ih] = entry
	return entry
