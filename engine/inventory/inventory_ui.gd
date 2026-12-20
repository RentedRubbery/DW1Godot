class_name TinselInventoryUI
extends RefCounted

## The inventory windows and the held item.
##
## What is verified (real data): the object table and icons, the window art
## (DECINVW: 26 px cells, gold border pieces), the event numbers (POINTED 0,
## WALKTO 1, ACTION 2, LOOK 3 and PUTDOWN 9: the pouch's script handles event 9 and
## nothing else uses it), the attribute bit for "has drop code", that OBJECTHELD(id)
## picks an object up and OBJECTHELD(-1) lets go, and that the actor click scripts
## call INVENTORY(1)/(2).
##
## UNVERIFIED (dialogs.cpp / inventory.cpp not available): window position and
## exact size rules, the drawing order of frame pieces, that picking an item up
## closes the window, that a click outside closes it, what happens when you drop
## an item on an occupied slot (here: ACTION on the item under it, as scripts expect),
## and right-click-with-item behaviour. Marked "unverified" in docs/INVENTORY.md.

const CELL := 26
const BORDER := 3
const TITLE_H := 15 ## title bar height (measured from a screenshot of the original)
const SCROLL_W := 11 ## scroll-arrow column on the right
const BODY_FILL := Color(0.0, 0.02, 0.12, 0.9) ## looks navy and slightly see-through in the original; eyeballed
const PICKUP_GUARD_TICKS := 10 ## ignore the second click of a double click after picking up

var rt: TinselSceneRuntime
var host: TinselSceneHost
var _pointed_obj: int = -1
var _pointed_ctx: TinselVmContext
var _last_pickup_tick: int = -1000
var _last_pickup_id: int = -1
var _last_pickup_box: int = 0
var _win_cache: Dictionary = {} ## reel index -> Image
var events_sent: Array[Dictionary] = [] ## {tick, event, object}, for tests

func _init(p_rt: TinselSceneRuntime) -> void:
	rt = p_rt
	host = rt.host

func is_open() -> bool:
	return host.inventory_open > 0 and host.inv_config.has(host.inventory_open)

func items() -> Array:
	if not is_open():
		return []
	var l: Array = host.inventory[host.inventory_open]
	if host.held_gap >= 0 and host.held_object > 0 and host.held_gap_box == host.inventory_open:
		l = l.duplicate()
		l.insert(clampi(host.held_gap, 0, l.size()), -1)
	return l

## Width of one cell (the original's icon pitch is 26 px in the conversation strip too: measured from a recording).
func cw() -> int:
	return CELL

func _cfg() -> Dictionary:
	return host.inv_config.get(host.inventory_open, {"cols": 2, "rows": 2})

## DECINV1/2/CONVW(title, MaxContents, MinW, MinH, StartW, StartH, MaxW, MaxH) in icons (tinlib.cpp). Verified against the
## data (the Luggage is 3x2 to start, 2x1 at least, 10x6 at most) and the user's recording of the original, where the
## Luggage opens 3 wide and 2 high and the conversation strip is a fixed 10x1.
func min_size() -> Vector2i:
	return _cfg().get("min", Vector2i(1, 1))

func max_size() -> Vector2i:
	return _cfg().get("max", Vector2i(10, 6))

## The window's size in icons: what the player dragged it to, else the start size.
## The window keeps its size whatever it holds: items beyond it scroll.
func grid() -> Vector2i:
	var c := _cfg()
	var start: Vector2i = c.get("start", Vector2i(c.get("cols", 2), c.get("rows", 2)))
	var sz: Vector2i = host.inv_size.get(host.inventory_open, start)
	var mn := min_size()
	var mx := max_size()
	return Vector2i(clampi(sz.x, mn.x, maxi(mn.x, mx.x)), clampi(sz.y, mn.y, maxi(mn.y, mx.y)))

func resizable() -> bool:
	return min_size() != max_size()

func total_rows() -> int:
	return ceili(float(items().size()) / grid().x)

func scroll_row() -> int:
	var maxrow := maxi(0, total_rows() - grid().y)
	var r := clampi(int(host.inv_scroll.get(host.inventory_open, 0)), 0, maxrow)
	host.inv_scroll[host.inventory_open] = r
	return r

func scroll_by(rows: int) -> void:
	if is_open():
		host.inv_scroll[host.inventory_open] = scroll_row() + rows
		scroll_row()

## Window rectangle in SCREEN coordinates. Default position inferred from one screenshot of the original
## (Rincewind's window sits left of him, top level with his head); others are centred. UNVERIFIED.
## A window the player has dragged stays where it was put.
func window_rect() -> Rect2i:
	var g := grid()
	var w := g.x * cw() + 2 * BORDER + SCROLL_W
	var h := TITLE_H + g.y * CELL + 2 * BORDER
	var x := (320 - w) / 2
	var y := maxi(8, (200 - h) / 2 - 10)
	if host.inventory_open == 3:
		y = 10 # the conversation strip: centred along the top of the screen (measured from a recording of the original)
		if host.conv_pos == 1:
			y = 200 - h - 10 # CONV_BOTTOM (BAR, PASTBAR): the same margin from the bottom edge (unverified)
	if host.inventory_open == 2:
		var mt := host._actor_mid_top(host.movers.lead_id) - host.scroll
		if TinselFixes.on(TinselFixes.INV_STAYS_PUT): # R65: placed beside him when opened, then it stays where it was put
			if _anchor == null:
				_anchor = mt
			mt = _anchor
		x = mt.x - 30 - w
		if x < 2:
			x = mt.x + 8 # no room on his left (the original puts it on his right then; inferred from one screenshot)
		y = mt.y
	if host.inv_window_pos.has(host.inventory_open):
		x = host.inv_window_pos[host.inventory_open].x
		y = host.inv_window_pos[host.inventory_open].y
	return Rect2i(clampi(x, 2, 318 - w), clampi(y, 2, 198 - h), w, h)

func slot_rect(index: int) -> Rect2i:
	var g := grid()
	var wr := window_rect()
	return Rect2i(wr.position.x + BORDER + (index % g.x) * cw(), wr.position.y + TITLE_H + BORDER + (index / g.x) * CELL, cw(), CELL)

func title_rect() -> Rect2i:
	var wr := window_rect()
	return Rect2i(wr.position, Vector2i(wr.size.x, TITLE_H))

func arrow_rect(up: bool) -> Rect2i:
	var wr := window_rect()
	var sx := wr.position.x + wr.size.x - BORDER - SCROLL_W
	var y := wr.position.y + TITLE_H + BORDER if up else wr.position.y + wr.size.y - BORDER - 13
	return Rect2i(sx, y, SCROLL_W + 1, 13)

## The scroll ball (R66): DECINVW reel 0, riding the groove between the two arrows in proportion to the scroll position.
func ball_track() -> Vector2i: # y range of the ball's top-left
	var wr := window_rect()
	return Vector2i(wr.position.y + 27, wr.end.y - 20) # bottom measured from the original: at the last page the ball sits at the very bottom, over the foot of the groove

func ball_pos() -> Vector2i:
	var wr := window_rect()
	var tr := ball_track()
	var maxrow := maxi(1, total_rows() - grid().y)
	return Vector2i(wr.end.x - 12 + (2 if TinselFixes.on(TinselFixes.SCROLL_BALL_CENTRED) else -2), tr.x + (tr.y - tr.x) * scroll_row() / maxrow)

func ball_rect() -> Rect2i:
	return Rect2i(ball_pos() - Vector2i(2, 2), Vector2i(10, 9))

var _ball_drag := false
var _anchor: Variant = null ## Rincewind's position when his window opened

# ---- dragging by the title bar, resizing by the edges
var _drag_offset: Variant = null ## Vector2i while dragging
var _rs: Variant = null ## while resizing: {h, grid, rect, cursor}
const EDGE := 3 ## grab band of the frame, px

## Which frame edges are under the point: (-1/0/1, -1/0/1) = (left/none/right, top/none/bottom); (0,0) = none.
func resize_handle_at(screen: Vector2i) -> Vector2i:
	if not is_open() or not resizable():
		return Vector2i.ZERO
	var wr := window_rect()
	if not wr.grow(EDGE - 1).has_point(screen):
		return Vector2i.ZERO
	var dx := 0
	var dy := 0
	if screen.x <= wr.position.x + EDGE - 1 and min_size().x != max_size().x:
		dx = -1
	elif screen.x >= wr.end.x - EDGE and min_size().x != max_size().x:
		dx = 1
	if screen.y <= wr.position.y + EDGE - 1 and min_size().y != max_size().y:
		dy = -1
	elif screen.y >= wr.end.y - EDGE and min_size().y != max_size().y:
		dy = 1
	return Vector2i(dx, dy)

## Reel of DECINVW to use as the pointer over a frame edge: 24 <->, 25 up-down, 26 and 27 the two diagonals.
func resize_cursor_reel(h: Vector2i) -> int:
	if h == Vector2i.ZERO:
		return -1
	if h.y == 0:
		return 24
	if h.x == 0:
		return 25
	return 27 if h.x == h.y else 26

## The reel to draw instead of the pointer right now (-1: the normal pointer).
func cursor_reel(screen: Vector2i) -> int:
	if _rs != null:
		return resize_cursor_reel(_rs["h"])
	if _drag_offset != null or not host.input_on():
		return -1
	return resize_cursor_reel(resize_handle_at(screen))

func begin_drag(screen: Vector2i) -> bool:
	if not is_open():
		return false
	if total_rows() > grid().y and has_scroll_column() and TinselFixes.on(TinselFixes.SCROLL_BALL) and ball_rect().has_point(screen):
		_ball_drag = true
		return true
	var h := resize_handle_at(screen)
	if h != Vector2i.ZERO:
		_rs = {"h": h, "grid": grid(), "rect": window_rect(), "cursor": screen}
		return true
	if host.inventory_open == 3 or not title_rect().has_point(screen):
		return false # the conversation strip stays where it is
	_drag_offset = screen - window_rect().position
	return true

func drag_to(screen: Vector2i) -> void:
	if _ball_drag:
		var tr := ball_track()
		var maxrow := maxi(0, total_rows() - grid().y)
		var f := clampf(float(screen.y - 2 - tr.x) / maxf(1.0, float(tr.y - tr.x)), 0.0, 1.0)
		host.inv_scroll[host.inventory_open] = roundi(f * maxrow)
		scroll_row()
		return
	if _rs != null:
		_resize_to(screen)
	elif _drag_offset != null:
		var p: Vector2i = screen - _drag_offset
		var wr := window_rect()
		host.inv_window_pos[host.inventory_open] = Vector2i(clampi(p.x, 2, 318 - wr.size.x), clampi(p.y, 2, 198 - wr.size.y))

func _resize_to(screen: Vector2i) -> void:
	var h: Vector2i = _rs["h"]
	var g0: Vector2i = _rs["grid"]
	var r0: Rect2i = _rs["rect"]
	var d: Vector2i = screen - _rs["cursor"]
	var n := g0
	if h.x != 0:
		n.x = g0.x + roundi(float(d.x * h.x) / CELL)
	if h.y != 0:
		n.y = g0.y + roundi(float(d.y * h.y) / CELL)
	var mn := min_size()
	var mx := max_size()
	n = Vector2i(clampi(n.x, mn.x, mx.x), clampi(n.y, mn.y, mx.y))
	if TinselFixes.on(TinselFixes.RESIZE_OUTLINE):
		# R67: the original shows a rubber-band outline that follows the pointer and only snaps to whole icons on release
		var wmin := mn.x * cw() + 2 * BORDER + SCROLL_W
		var wmax := mx.x * cw() + 2 * BORDER + SCROLL_W
		var hmin := TITLE_H + mn.y * CELL + 2 * BORDER
		var hmax := TITLE_H + mx.y * CELL + 2 * BORDER
		var w := clampi(r0.size.x + d.x * h.x, wmin, wmax) if h.x != 0 else r0.size.x
		var hh := clampi(r0.size.y + d.y * h.y, hmin, hmax) if h.y != 0 else r0.size.y
		var px := r0.end.x - w if h.x < 0 else r0.position.x
		var py := r0.end.y - hh if h.y < 0 else r0.position.y
		_rs["outline"] = Rect2i(px, py, w, hh)
		_rs["pending"] = n
		return
	_apply_grid(n)

func _apply_grid(n: Vector2i) -> void:
	var box := host.inventory_open
	var h: Vector2i = _rs["h"]
	var r0: Rect2i = _rs["rect"]
	host.inv_size[box] = n
	var w := n.x * cw() + 2 * BORDER + SCROLL_W
	var hh := TITLE_H + n.y * CELL + 2 * BORDER
	var pos := r0.position
	if h.x < 0:
		pos.x = r0.end.x - w # the far edge stays put
	if h.y < 0:
		pos.y = r0.end.y - hh
	host.inv_window_pos[box] = pos
	scroll_row() # re-clamp

func _px(img: Image, x: int, y: int, c: Color) -> void:
	if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height():
		img.set_pixel(x, y, c)

func end_drag() -> void:
	if _rs != null and _rs.has("pending"):
		_apply_grid(_rs["pending"])
	_drag_offset = null
	_rs = null
	_ball_drag = false

func is_dragging() -> bool:
	return _drag_offset != null or _rs != null or _ball_drag

func contains(screen: Vector2i) -> bool:
	return is_open() and window_rect().has_point(screen)

## Index of the slot under the screen point, or -1 (empty slots count: index >= items().size()).
func slot_at(screen: Vector2i) -> int:
	if not contains(screen):
		return -1
	var g := grid()
	var wr := window_rect()
	var cx := (screen.x - wr.position.x - BORDER) / cw()
	var cy := (screen.y - wr.position.y - TITLE_H - BORDER) / CELL
	if screen.x < wr.position.x + BORDER or screen.y < wr.position.y + TITLE_H + BORDER or cx >= g.x or cy >= g.y:
		return -1
	return (cy + scroll_row()) * g.x + cx

func object_at(screen: Vector2i) -> int:
	var i := slot_at(screen)
	var list := items()
	return list[i] if i >= 0 and i < list.size() else -1

# ------------------------------------------------------------ events

func run_object_script(id: int, event: int) -> TinselVmContext:
	var h := host.obj_table.script_of(id) if host.obj_table != null else 0
	if h == 0:
		return null
	var ctx := rt.spawn_context(h, "object %d event %d" % [id, event], 0)
	if ctx == null:
		return null
	ctx.event = event
	ctx.object_id = id
	events_sent.append({"tick": rt.scheduler.tick_count, "event": event, "object": id})
	return ctx

## Pointer moved: point at the object under it (its script prints its name on POINTED).
func point(screen: Vector2i) -> void:
	var id := object_at(screen) if is_open() else -1
	if id == _pointed_obj:
		return
	if _pointed_ctx != null and not _pointed_ctx.is_finished():
		_pointed_ctx.state = TinselVmContext.State.HALTED
	_pointed_ctx = null
	if _pointed_obj != -1 and host.printed_tag.has("object"):
		host.printed_tag = {}
	if _pointed_obj != -1 and host.obj_table.has_object(_pointed_obj):
		run_object_script(_pointed_obj, 8) # UNPOINTED: the topic icons switch back to their normal picture
	_pointed_obj = id
	if id != -1:
		_pointed_ctx = run_object_script(id, TinselInteraction.EV_POINTED)
		_place_tag()

## R12: the object's own script prints its name a little later (it runs after the pointer moved), so the tag is
## put over its icon every tick, not just when the pointer moves.
func tick() -> void:
	if is_open() and _pointed_obj != -1:
		_place_tag()

func _place_tag() -> void:
	var id := _pointed_obj
	if id == -1 or not host.printed_tag.has("object"):
		return
	# the name sits just above the icon it belongs to (a screenshot of the original: "Book" over the book)
	var idx := items().find(id)
	if idx < 0:
		return
	var sr := slot_rect(idx - scroll_row() * grid().x)
	var wr := window_rect()
	var icon := host.obj_table.icon(id)
	var top := sr.position.y + (CELL - (icon.get_height() if icon != null else CELL)) / 2
	host.printed_tag["x"] = host.scroll.x + clampi(sr.position.x + sr.size.x / 2, wr.position.x + 14, wr.end.x - 14)
	if TinselFixes.on(TinselFixes.INV_PLACE):
		# R12: measured against the original: the name's top is ~6 px below the row's top, over the icon (not above the window)
		host.printed_tag["y"] = host.scroll.y + sr.position.y + 6
	else:
		host.printed_tag["y"] = host.scroll.y + maxi(wr.position.y + 2, top - 12)

## Handle a click while a window is open. Returns true if the click was used up.
func click(kind: int, screen: Vector2i) -> bool:
	if not is_open():
		return false
	if not contains(screen):
		if kind == TinselInteraction.Click.LEFT or kind == TinselInteraction.Click.RIGHT:
			if host.inventory_open == 3 and host.conv_active:
				host.conv_select(-1) # leaving a conversation: the script says goodbye and ends it
			else:
				host.inventory_open = 0 # unverified: a click outside shuts the window
				host.held_gap = -1
		return true
	if title_rect().has_point(screen):
		return true # the label: only dragging does anything
	for up in [true, false]:
		if total_rows() > grid().y and arrow_rect(up).has_point(screen): # arrows only act when there is something to scroll
			if kind == TinselInteraction.Click.LEFT or kind == TinselInteraction.Click.DOUBLE:
				scroll_by(-1 if up else 1)
			return true
	var id := object_at(screen)
	var held := host.held_object
	if host.inventory_open == 3:
		# conversation strip: an icon is "said", right click looks at it
		if kind == TinselInteraction.Click.RIGHT:
			if id != -1:
				run_object_script(id, TinselInteraction.EV_LOOK)
		elif id != -1 and kind != TinselInteraction.Click.DOUBLE:
			host.conv_select(id)
		return true
	if kind == TinselInteraction.Click.RIGHT:
		if id != -1:
			run_object_script(id, TinselInteraction.EV_LOOK)
		return true
	if kind == TinselInteraction.Click.DOUBLE and TinselFixes.on(TinselFixes.CLICK_DELAY):
		# PLR_DLEFT = ACTION, straight on the item (the book opens BOOK.SCN, the rat plays its animation)
		if id != -1:
			run_object_script(id, TinselInteraction.EV_ACTION)
		return true
	if held <= 0:
		if id != -1 and kind != TinselInteraction.Click.DOUBLE:
			run_object_script(id, TinselInteraction.EV_WALKTO) # the script calls OBJECTHELD(id)
			_last_pickup_tick = rt.scheduler.tick_count
			_last_pickup_id = id
			_last_pickup_box = host.inventory_open
		return true
	if TinselFixes.on(TinselFixes.INV_PLACE) and kind == TinselInteraction.Click.LEFT:
		drop_held(slot_at(screen)) # the original puts it in the slot under the pointer
		return true
	if id != -1:
		run_object_script(id, TinselInteraction.EV_ACTION) # use the held item on this one
	else:
		drop_held()
	return true

## Drop the held object into the open window.
func drop_held(at: int = -1) -> bool:
	var held := host.held_object
	if held <= 0 or not is_open():
		return false
	var attr := host.obj_table.attr(held)
	var box := host.inventory_open
	if (attr & TinselObjectTable.ATTR_ONLY_INV1) != 0 and box != 1:
		return false
	if (attr & TinselObjectTable.ATTR_ONLY_INV2) != 0 and box != 2:
		return false
	if (attr & TinselObjectTable.ATTR_DROPCODE) != 0:
		run_object_script(held, 9) # PUTDOWN: the script decides (ADDOPENINV + OBJECTHELD(-1), or a refusal)
		return true
	host.add_to_inventory(box, held)
	if at >= 0:
		var l: Array = host.inventory[box]
		l.erase(held)
		l.insert(clampi(at, 0, l.size()), held)
	host.held_object = -1
	return true

## True when a click should be swallowed because it is the tail of a double-click that just picked an item up.
func guard_double_click() -> bool:
	return rt.scheduler.tick_count - _last_pickup_tick <= PICKUP_GUARD_TICKS

## R56: a double click on an item in a window means "use it" (the book opens BOOK.SCN). The first click of the pair has
## already picked the item up, so put it back and run its ACTION script. Returns true when it did.
func double_click_use() -> bool:
	if not TinselFixes.on(TinselFixes.INV_DOUBLE_USE):
		return false
	var id := _last_pickup_id
	if id <= 0 or host.held_object != id or rt.scheduler.tick_count - _last_pickup_tick > PICKUP_GUARD_TICKS:
		return false
	if host.obj_table == null or host.obj_table.script_of(id) == 0:
		return false
	_last_pickup_id = -1
	host.add_to_inventory(_last_pickup_box if host.inventory.has(_last_pickup_box) else 2, id)
	host.held_object = -1
	run_object_script(id, TinselInteraction.EV_ACTION)
	return true

# ------------------------------------------------------------ drawing

func _win_piece(reel: int) -> Image:
	if _win_cache.has(reel):
		return _win_cache[reel]
	var img: Image = null
	if host.inv_window_film != 0:
		var film := TinselStructs.read_film(host.rm, host.inv_window_film)
		if film != null:
			var pl := TinselReelPlayer.for_film_reel(host.rm, film, reel)
			if pl != null:
				pl.tick()
				var ps := pl.pieces()
				if not ps.is_empty():
					img = ps[0].image
	_win_cache[reel] = img
	return img

const TOP_WINDOW_SIZE := Vector2i(173, 151) ## measured from the original narration screenshot (R60)

## The panel behind TOPPLAY close-ups (Twoflower's narration), centred on the 320x200 screen.
func draw_top_window(img: Image) -> void:
	var wr := Rect2i((320 - TOP_WINDOW_SIZE.x) / 2, (200 - TOP_WINDOW_SIZE.y) / 2, TOP_WINDOW_SIZE.x, TOP_WINDOW_SIZE.y)
	translucent_panel(img, wr, rt.scheduler.tick_count)
	_draw_border(img, wr)
	_draw_corners(img, wr, true)

var _panel_cache: Dictionary = {} # rect -> {tick, image}

## The original's panel background (R62): the scene behind goes almost black with a blue cast. Fitted to screenshots
## (blue channel about a third of the scene's luminance, green a fiftieth, red nothing); unverified against the palette
## code. Recomputed at most every 12 ticks per rectangle, since it is a per-pixel loop.
func translucent_panel(img: Image, wr: Rect2i, tick: int) -> void:
	if not TinselFixes.on(TinselFixes.ORIGINAL_PANELS):
		var plain := Image.create(wr.size.x, wr.size.y, false, Image.FORMAT_RGBA8)
		plain.fill(BODY_FILL)
		img.blend_rect(plain, Rect2i(Vector2i.ZERO, wr.size), wr.position)
		return
	var c: Variant = _panel_cache.get(wr)
	if c == null or tick - c["tick"] >= 12 or tick < c["tick"]:
		var clip := wr.intersection(Rect2i(Vector2i.ZERO, img.get_size()))
		if clip.size.x <= 0 or clip.size.y <= 0:
			return
		var region := img.get_region(clip)
		region.convert(Image.FORMAT_RGBA8)
		var d := region.get_data()
		var n := d.size()
		var i := 0
		while i < n:
			var l := (d[i] * 77 + d[i + 1] * 150 + d[i + 2] * 29) >> 8 # luminance
			d[i] = 0
			d[i + 1] = (l * 5) >> 8
			d[i + 2] = (l * 85) >> 8
			d[i + 3] = 255
			i += 4
		var out := Image.create_from_data(clip.size.x, clip.size.y, false, Image.FORMAT_RGBA8, d)
		c = {"tick": tick, "image": out, "pos": clip.position}
		_panel_cache[wr] = c
	img.blit_rect(c["image"], Rect2i(Vector2i.ZERO, c["image"].get_size()), c["pos"])

## Draws the open window (and the held item at the cursor) onto a 320x200 screen image.
func compose(img: Image, cursor_screen: Vector2i) -> void:
	var tick := rt.scheduler.tick_count
	if not is_open():
		_anchor = null
	if is_open():
		var wr := window_rect()
		var fill := Image.create(wr.size.x, wr.size.y, false, Image.FORMAT_RGBA8)
		fill.fill(BODY_FILL)
		img.blend_rect(fill, Rect2i(Vector2i.ZERO, wr.size), wr.position)
		_draw_border(img, wr)
		# title bar: divider line + the box's name in the tag font
		_line_h(img, wr.position.x, wr.position.y + TITLE_H, wr.size.x)
		var title := _title_image()
		if title != null:
			img.blend_rect(title, Rect2i(Vector2i.ZERO, title.get_size()), Vector2i(wr.position.x + (wr.size.x - title.get_width()) / 2, wr.position.y + (TITLE_H - title.get_height()) / 2 + 1))
		# The scroll column down the right (reels 16/18 carry the small ^ and v caps, the groove between them is a plain
		# line). The conversation strip has none (the original shows no arrows on it).
		if has_scroll_column():
			var top_y := wr.position.y + 26 # below the top-right piece (reel 16 is 26 high) ...
			var bot_y := wr.end.y - 23 # ... down to the bottom-right one (reel 18 is 23 high)
			_line_v(img, wr.end.x - 12, top_y, bot_y - top_y)
		_draw_corners(img, wr)
		if has_scroll_column() and total_rows() > grid().y and TinselFixes.on(TinselFixes.SCROLL_BALL):
			var bi := _win_piece(0) # drawn over the corner pieces: at the last page it rests on the foot of the groove
			if bi != null:
				img.blend_rect(bi, Rect2i(Vector2i.ZERO, bi.get_size()), ball_pos())
		var list := items()
		var first := scroll_row() * grid().x
		for i in range(first, mini(list.size(), first + grid().x * grid().y)):
			var f := host.obj_table.icon_frame(list[i], tick)
			if not f.is_empty():
				var sr := slot_rect(i - first)
				var im: Image = f["image"]
				img.blend_rect(im, Rect2i(Vector2i.ZERO, im.get_size()), sr.position + (sr.size - f["size"]) / 2 + f["offset"])
	if host.held_object > 0 and host.obj_table != null and cursor_screen.x > -500:
		var hf := host.obj_table.icon_frame(host.held_object, tick)
		if not hf.is_empty():
			var him: Image = hf["image"]
			img.blend_rect(him, Rect2i(Vector2i.ZERO, him.get_size()), cursor_screen - hf["size"] / 2 + hf["offset"])
	if _rs != null and _rs.has("outline"):
		var o: Rect2i = _rs["outline"]
		var gold := Color8(191, 140, 0)
		for x in range(o.position.x, o.end.x):
			_px(img, x, o.position.y, gold)
			_px(img, x, o.end.y - 1, gold)
		for y in range(o.position.y, o.end.y):
			_px(img, o.position.x, y, gold)
			_px(img, o.end.x - 1, y, gold)
	# the resize pointer over a frame edge
	var reel := cursor_reel(cursor_screen) if is_open() else -1
	if reel >= 0:
		var cim := _win_piece(reel)
		if cim != null:
			img.blend_rect(cim, Rect2i(Vector2i.ZERO, cim.get_size()), cursor_screen - cim.get_size() / 2)

func has_scroll_column() -> bool:
	return host.inventory_open != 3

var _title_cache: Dictionary = {}
func _title_image() -> Image:
	var tid: int = host.inv_config.get(host.inventory_open, {}).get("title", 0)
	if tid == 0 or host.strings == null:
		return null
	if not _title_cache.has(tid):
		var t := host._make_text(host.strings.get_bytes(tid), host.font_for(host.tag_font_handle), TinselSceneHost.TAG_COLOUR, 0, 0, "tag")
		_title_cache[tid] = t.image if t != null else null
	return _title_cache[tid]

## Corner pieces of DECINVW, read off a contact sheet and checked against the recording of the original: with the scroll
## column reels 15 (top-left), 16 (top-right, with the ^ cap), 17 (bottom-left), 18 (bottom-right, with the v cap); the
## conversation strip uses 21, 22, 17, 23 (the same corners without the column).
func _draw_corners(img: Image, wr: Rect2i, plain: bool = false) -> void:
	var x1 := wr.position.x + wr.size.x
	var y1 := wr.position.y + wr.size.y
	var col := has_scroll_column() and not plain # plain: no title bar / scroll column (the pause menu, R58)
	var tl := _win_piece(15 if col else 21)
	var tr := _win_piece(16 if col else 22)
	var br := _win_piece(18 if col else 23)
	var bl := _win_piece(17)
	if tl != null:
		img.blend_rect(tl, Rect2i(Vector2i.ZERO, tl.get_size()), wr.position)
	if tr != null:
		img.blend_rect(tr, Rect2i(Vector2i.ZERO, tr.get_size()), Vector2i(x1 - tr.get_width(), wr.position.y))
	if br != null:
		img.blend_rect(br, Rect2i(Vector2i.ZERO, br.get_size()), Vector2i(x1 - br.get_width(), y1 - br.get_height()))
	if bl != null:
		img.blend_rect(bl, Rect2i(Vector2i.ZERO, bl.get_size()), Vector2i(wr.position.x, y1 - bl.get_height()))

## Straight gold lines from the DECINVW pieces (reels 6..14 horizontal 26..234 px, 1..5 vertical 26..130 px).
func _draw_border(img: Image, wr: Rect2i) -> void:
	_line_h(img, wr.position.x, wr.position.y, wr.size.x)
	_line_h(img, wr.position.x, wr.position.y + wr.size.y - BORDER, wr.size.x)
	_line_v(img, wr.position.x, wr.position.y, wr.size.y)
	_line_v(img, wr.position.x + wr.size.x - BORDER, wr.position.y, wr.size.y)

func _line_h(img: Image, x: int, y: int, length: int) -> void:
	var done := 0
	while done < length:
		var n := mini(9, maxi(1, ceili(float(length - done) / CELL)))
		var piece := _win_piece(5 + n)
		if piece == null:
			return
		var w := piece.get_width()
		var take := mini(w, length - done)
		img.blend_rect(piece, Rect2i(0, 0, take, piece.get_height()), Vector2i(x + done, y))
		done += take

func _line_v(img: Image, x: int, y: int, length: int) -> void:
	var done := 0
	while done < length:
		var n := mini(5, maxi(1, ceili(float(length - done) / CELL)))
		var piece := _win_piece(n)
		if piece == null:
			return
		var take := mini(piece.get_height(), length - done)
		img.blend_rect(piece, Rect2i(0, 0, piece.get_width(), take), Vector2i(x, y + done))
		done += take
