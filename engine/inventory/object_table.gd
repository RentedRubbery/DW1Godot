class_name TinselObjectTable
extends RefCounted

## The inventory object table: chunk 0x33340012 of OBJECTS.SCN, 16 bytes per
## object {id, icon film handle, script handle, attributes}; the entry count is
## in chunk 0x33340011. Verified against the user's workbook (id 327 -> icon
## 0x0080C61C) and against real data (all icons are single-reel films).
##
## Attribute bits (ScummVM InvObjAttr, recalled, consistent with the data: the
## pouch 284 and Pickpocket 274 both have 4 and both have drop handlers in their
## scripts): 1 = only in inventory 1, 2 = only in inventory 2, 4 = has drop code
## (the object's script is run with PUTDOWN when it is dropped into a window).

const ATTR_ONLY_INV1 := 1
const ATTR_ONLY_INV2 := 2
const ATTR_DROPCODE := 4

class Entry extends RefCounted:
	var id: int = 0
	var icon_film: int = 0
	var script_handle: int = 0
	var attr: int = 0

var entries: Dictionary = {} ## id -> Entry
var rm: TinselResourceManager
var _icons: Dictionary = {} ## id -> Image (or null)
var _anim: Dictionary = {} ## id -> {film, player, tick, base, size, last}: running icon animations

static func load_table(p_rm: TinselResourceManager) -> TinselObjectTable:
	var t := TinselObjectTable.new()
	t.rm = p_rm
	var fi := p_rm.handles.find_by_name("OBJECTS.SCN")
	if fi < 0:
		p_rm.errors.append("no OBJECTS.SCN")
		return t
	var cf := p_rm.get_chunk_file(fi)
	var tot := cf.find_chunk(0x33340011)
	var ch := cf.find_chunk(0x33340012)
	if tot == null or ch == null:
		p_rm.errors.append("OBJECTS.SCN has no object table")
		return t
	var n := cf.payload(tot).decode_u32(0)
	var b := cf.payload(ch)
	for i in mini(n, b.size() / 16):
		var e := Entry.new()
		e.id = b.decode_s32(i * 16)
		e.icon_film = b.decode_u32(i * 16 + 4)
		e.script_handle = b.decode_u32(i * 16 + 8)
		e.attr = b.decode_u32(i * 16 + 12)
		t.entries[e.id] = e
	return t

func has_object(id: int) -> bool:
	return entries.has(id)

func attr(id: int) -> int:
	return entries[id].attr if entries.has(id) else 0

func script_of(id: int) -> int:
	return entries[id].script_handle if entries.has(id) else 0

## First frame of the object's icon film, as drawn at the icon's own origin
## (the top-left is the frame's first piece position; icons are one image).
func icon(id: int) -> Image:
	if _icons.has(id):
		return _icons[id]
	var img: Image = null
	if entries.has(id) and entries[id].icon_film != 0:
		var film := TinselStructs.read_film(rm, entries[id].icon_film)
		if film != null and not film.reels.is_empty():
			var pl := TinselReelPlayer.for_film_reel(rm, film, 0)
			if pl != null:
				pl.tick()
				var ps := pl.pieces()
				if ps.is_empty():
					ps = pl.initial_pieces()
				if not ps.is_empty():
					img = ps[0].image
	_icons[id] = img
	return img

## The icon as it looks at game tick `tick`: icons are animated (the book flutters, the conversation icons come alive when
## pointed at). {image, size (of the first frame, used for centring), offset (this frame's top-left relative to the first's)};
## empty when the object has no picture.
func icon_frame(id: int, tick: int) -> Dictionary:
	if not entries.has(id) or entries[id].icon_film == 0:
		return {}
	var film_h: int = entries[id].icon_film
	var st: Dictionary = _anim.get(id, {})
	if st.is_empty() or st["film"] != film_h:
		var film := TinselStructs.read_film(rm, film_h)
		if film == null or film.reels.is_empty():
			return {}
		var pl := TinselReelPlayer.for_film_reel(rm, film, 0)
		if pl == null:
			return {}
		pl.tick()
		var ps := pl.pieces()
		if ps.is_empty():
			ps = pl.initial_pieces()
		if ps.is_empty():
			return {}
		st = {"film": film_h, "player": pl, "tick": tick, "base": ps[0].top_left, "size": ps[0].image.get_size(), "last": ps[0]}
		_anim[id] = st
	var pl2: TinselReelPlayer = st["player"]
	var n := clampi(tick - int(st["tick"]), 0, 48)
	for i in n:
		pl2.tick()
	st["tick"] = tick
	if n > 0:
		var ps2 := pl2.pieces()
		if not ps2.is_empty():
			st["last"] = ps2[0]
	var p = st["last"]
	return {"image": p.image, "size": st["size"], "offset": p.top_left - st["base"]}

## INVDEPICT: give an object another icon film (used to highlight conversation icons while pointed at).
func set_icon_film(id: int, film: int) -> void:
	if entries.has(id):
		entries[id].icon_film = film
		_icons.erase(id)
		_anim.erase(id)
