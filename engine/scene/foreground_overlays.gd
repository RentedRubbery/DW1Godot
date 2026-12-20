class_name TinselForegroundOverlays
extends RefCounted

## Pieces of a scene's own background drawn again in front of the actors (fix S56, TinselFixes.FOREGROUND_FLOOR), for places
## where the original has no film for the foreground and so lets an actor walk over it. Nothing is stored: the pixels are cut
## from the background picture when the scene starts. Each entry is a polygon in scene coordinates.

static func table() -> Array:
	return [
		# bug 6: BAR, the cellar entrance at the bottom left: Rincewind should walk out from behind this bit of floor and rail
		{"scene": "BAR.SCN", "z": 50000, "polygon": [Vector2i(0, 140), Vector2i(49, 141), Vector2i(48, 170), Vector2i(0, 173)]},
	]

class StaticPlayer extends TinselReelPlayer:
	var piece: TinselReelPlayer.Piece
	func pieces() -> Array[TinselReelPlayer.Piece]:
		var out: Array[TinselReelPlayer.Piece] = [piece]
		return out
	func is_visible() -> bool:
		return true
	func initial_pieces() -> Array[TinselReelPlayer.Piece]:
		return pieces()

static func _inside(poly: Array, x: float, y: float) -> bool:
	var c := false
	var j := poly.size() - 1
	for i in poly.size():
		var a: Vector2i = poly[i]
		var b: Vector2i = poly[j]
		if (a.y > y) != (b.y > y) and x < float(b.x - a.x) * (y - a.y) / float(b.y - a.y) + a.x:
			c = not c
		j = i
	return c

## The overlays for `scene_name`, cut from `background`'s current pieces.
static func build(background: TinselFilmObject, scene_name: String, first_serial: int) -> Array[TinselFilmObject]:
	var out: Array[TinselFilmObject] = []
	if background == null:
		return out
	var bps := background.player.pieces()
	if bps.is_empty():
		return out
	for e in table():
		if e["scene"] != scene_name:
			continue
		var poly: Array = e["polygon"]
		var minx := 100000; var miny := 100000; var maxx := -100000; var maxy := -100000
		for p in poly:
			minx = mini(minx, p.x); miny = mini(miny, p.y); maxx = maxi(maxx, p.x); maxy = maxi(maxy, p.y)
		var w := maxx - minx + 1
		var h := maxy - miny + 1
		var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
		img.fill(Color(0, 0, 0, 0))
		for bp in bps:
			for yy in h:
				for xx in w:
					if not _inside(poly, minx + xx + 0.5, miny + yy + 0.5):
						continue
					var lx: int = minx + xx - bp.top_left.x
					var ly: int = miny + yy - bp.top_left.y
					if lx >= 0 and ly >= 0 and lx < bp.image.get_width() and ly < bp.image.get_height():
						var c := bp.image.get_pixel(lx, ly)
						if c.a > 0.0:
							img.set_pixel(xx, yy, c)
		var pc := TinselReelPlayer.Piece.new()
		pc.image = img
		pc.top_left = Vector2i(minx, miny)
		var pl := StaticPlayer.new()
		pl.piece = pc
		var o := TinselFilmObject.new()
		o.player = pl
		o.z = int(e["z"])
		o.serial = first_serial + out.size()
		out.append(o)
	return out
