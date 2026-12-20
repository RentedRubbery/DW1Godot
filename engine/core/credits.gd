class_name TinselCredits
extends RefCounted

## Addition 14: the improved credits. After ENDGAME the old scrolling picture is replaced by a short film of the game:
## the "Discworld" lettering on black, then 24 scenes, each with one credit (cut out of CREDITS.SCN's own scroll picture)
## fading in over it, then a last look at ENDGAME. The idle credits that used to start on the title screen are gone.
##
## Nothing is stored in the project: the credit cards are cut from the scroll picture, the lettering from TITLE's picture,
## when the sequence starts. Each scene is started WITHOUT its entrance script (entrance -1: the scene script and the
## tagged actors only), with fresh start-of-game globals, and the films the list below names are played on it.
##
## The director is driven by TinselSession.tick() while `active`; PlayScene blends `compose()` over the picture.

const FADE := 12 ## ticks to fade a picture or a credit in or out
const CREDIT_AT := 48 ## ticks after the scene appears until its credit starts to fade in (2.5 s)
const CREDIT_HOLD := 60 ## ticks a credit stays fully visible (4 s)
const TAIL := 60 ## ticks of the scene after its credit has gone, before the fade to black
const LOGO_LEN := 96
const LOGO_MIN_PIECE := 50 ## the lettering's pieces are at least this many pixels; the sparkles under it are smaller
const LOGO_SMALL_ROWS := 38 ## but a small piece above this row is kept (the (R) mark)
const POST_PAN_AT := 60 ## post-credit scene: ticks of stillness before the camera starts to move
const POST_SAY_GAP := 48 ## ticks between the camera arriving and Chucky speaking
const POST_END_GAP := 98 ## ticks after the line starts before the cut to black (a line is about 2.1 s)

const CREDITS_FILM := 0x06013EF8 ## CREDITS.SCN's 320x1700 scroll picture
const RINCEROO := "RINCEROO.SCN"
const STOCKS_FILM := 0x01853AFC ## FINALE's stocks (the film is at x=640)
const FROZEN_FILM := 0x33817894 ## ENDGAME's last film
const CHUCKY_ACTOR := 204
const CHUCKY_TEXT := 1051

var s: TinselSession
var rm: TinselResourceManager
var active := false
var blank := false ## PlayScene draws black instead of the scene (the lettering step)
var music: TinselMusic
var music_gain := 1.0

var steps: Array = []
var si := -1
var t := 0
var _len := 0
var _actions: Array = []
var _credit := -1 ## 0-based index of the credit being shown, -1 none
var _top := false ## this step's credit goes at the top
var _credit_at := CREDIT_AT
var _blocks: Array[Image] = []
var _logo: Image
var _cache := {} ## "block:alpha" -> Image
var _alpha := 0.0
var _block := -1
var _post := false
var _post_state := 0
var _post_t := 0
var errors: PackedStringArray = PackedStringArray()

# ------------------------------------------------------------------------------------------ the list

## One entry per credit, in the order of the scroll. Plan ops (all times are ticks, the cursor starts at 0 when the scene
## appears): ["film", h] start a film (loops go on until the fade) / ["run", h] start it and move the cursor to its end /
## ["reel", h, col, dx, dy] only that reel, shifted / ["wait", n] / ["scroll", x] / ["custom", base, parts, loop_n] a frame-by-frame run of reel 0 that then repeats its last loop_n frames (0 = stays on the last frame, -1 = ends: the object goes) /
## "scroll": -1 = as the scene leaves it, "mid" = the middle of the picture, an int = that x, ["poly", n] = centred on polygon number n.
## "top": the credit goes at the top of the picture, not the bottom. "hide": actor ids whose films are removed; "keep": film handles exempt from that.
static func entries() -> Array:
	var CE := CREDIT_AT + 2 * FADE + CREDIT_HOLD # the tick at which a credit has gone again
	return [
		{"scene": "ATUIN.SCN", "plan": [["film", 0x1F80E79C]]},
		{"scene": "UNIGARD.SCN", "top": true, "scroll": 160, "plan": [["film", 0x1202C090], ["wait", 62], ["custom", 0x1202C164, [[0x1202C164, 0, 0, 41]], 8]]},
		{"scene": "CITYGATE.SCN", "top": true, "plan": []},
		{"scene": "BARBER.SCN", "top": true, "plan": [["run", 0x23017060], ["film", 0x2301634C], ["film", 0x230160DC]]},
		{"scene": "PALENT.SCN", "plan": [["film", 0x1281D59C], ["film", 0x1281DE7C], ["film", 0x1281E320]]},
		{"scene": "ROCKROLL.SCN", "plan": []},
		{"scene": "CUTMONKC.SCN", "plan": [["run", 0x418196EC], ["film", 0x41819788]]},
		{"scene": "CUTBARN.SCN", "top": true, "scroll": "mid", "plan": [["run", 0x2384680C], ["film", 0x23846678]]},
		{"scene": "DUNNYMAN.SCN", "top": true, "plan": [["film", 0x3283C8BC], ["film", 0x3283D628]]},
		{"scene": "PASTHIDE.SCN", "plan": [["film", 0x1D010DB0], ["film", 0x18804420], ["wait", 74], ["film", 0x3B003248]]},
		{"scene": "TOILET.SCN", "top": true, "plan": [["film", 0x3680B728], ["film", 0x3680AD4C], ["film", 0x3680AEE8], ["film", 0x3680AFD8], ["film", 0x3680B0C8], ["film", 0x3680B1B8]]},
		# 12: PAVEMENT. The mouse (reel 0) from the egg film 43819658, the tomato and worm (reel 1) from the tomato film 43819288, so the
		# injured mouse is hit by the tomato. The egg starts to fall 133 ticks in and the tomato 61 ticks into its own film, so the
		# tomato film starts 72 ticks late; its tomato falls at x 135, the egg at 137, so no shift is needed. 43819718 is the worm loop.
		{"scene": "PAVEMENT.SCN", "plan": [["reel", 0x43819658, 0, 0, 0], ["wait", 76], ["reel", 0x43819288, 1, 0, 0], ["wait", 114], ["film", 0x43819718]]},
		{"scene": "SPACE.SCN", "top": true, "hide": [10], "plan": []},
		{"scene": "PASTINNR.SCN", "top": true, "plan": [["film", 0x3582B02C], ["film", 0x3582B130], ["wait", 36], ["custom", 0x34806CFC, [[0x34806CFC, 0, 25, 53]], 1], ["custom", 0x34806B04, [[0x34806B04, 0, 0, 0]], 1], ["run", 0x3582B438], ["film", 0x3582B2EC]]},
		{"scene": "SHEEP.SCN", "top": true, "plan": [["film", 0x48816C24], ["wait", CE + 12], ["custom", 0x48816D30, [[0x48816D30, 0, 0, 21]], 6]]},
		{"scene": "GODS.SCN", "top": true, "plan": [["film", 0x3084ACCC], ["film", 0x3084A56C], ["film", 0x3084A3E0], ["film", 0x3084A490], ["film", 0x3084A6F8], ["film", 0x3084AE98]]},
		{"scene": "TOYSHOP.SCN", "top": true, "plan": [["film", 0x4900A510], ["film", 0x4900A110], ["film", 0x4900A0A8]]},
		{"scene": "LSPACE.SCN", "scroll": ["poly", 4], "plan": [["reel", 0x3E083994, 0, 0, 0]]},
		{"scene": "LIVERY.SCN", "plan": [["film", 0x1400BC94]]},
		# 19: the unscrewing film's reel 0 only, from frame 25; then the door stays (34806B04) and the man wakes (3582B438), then loops.
		{"scene": "LIBRARY.SCN", "top": true, "plan": [["film", 0x11835A04], ["film", 0x11835AE8], ["run", 0x11835C48], ["film", 0x11836064]]},
		{"scene": "LIGHTNIN.SCN", "plan": [["film", 0x2B019804]]},
		{"scene": "ISLAND.SCN", "top": true, "hide": [7, 8, 10, 62], "keep": [0x30017F10], "plan": [["film", 0x30017F10], ["film", 0x30017EDC], ["run", 0x30018014], ["film", 0x3001808C]]},
		{"scene": "BAR.SCN", "top": true, "plan": []},
		# 24: RINCEROO. Reel 0 of film 090529D0 from frame 175 back to 127, jump to 75 and forward to 79, then film 09052204's reel 0, frames 0-32.
		{"scene": "RINCEROO.SCN", "top": true, "last": true, "extra": 48, "hide": [350],
			"plan": [["film", 0x09051B9C], ["custom", 0x090529D0, [[0x090529D0, 0, 175, 127], [0x090529D0, 0, 75, 79], [0x09052204, 0, 0, 32]], 33]]},
	]

# ------------------------------------------------------------------------------------------ building the pictures

func _init(p_session: TinselSession) -> void:
	s = p_session
	rm = s.rm

## The credit cards: the scroll picture cut into one card per heading-and-names block. Black becomes see-through.
func build_blocks() -> void:
	_blocks.clear()
	var film := TinselStructs.read_film(rm, CREDITS_FILM)
	if film == null or film.reels.is_empty():
		errors.append("credits: scroll film unreadable")
		return
	var mi := TinselStructs.read_multi_init(rm, film.reels[0].mobj_handle)
	var fr := TinselStructs.read_frame(rm, mi.frame_handle)
	var ih := TinselStructs.read_image(rm, fr[0])
	var pal := TinselStructs.read_palette(rm, ih.palette_handle)
	var d := TinselImageDecoder.decode(rm, ih, pal)
	if d == null:
		errors.append("credits: scroll picture undecodable")
		return
	var src: Image = d.image
	var w := src.get_width()
	var runs: Array = []
	var start := -1
	for y in src.get_height():
		var lit := false
		for x in w:
			var c := src.get_pixel(x, y)
			if c.r + c.g + c.b > 0.12:
				lit = true
				break
		if lit and start < 0:
			start = y
		elif not lit and start >= 0:
			runs.append([start, y - 1])
			start = -1
	if start >= 0:
		runs.append([start, src.get_height() - 1])
	var groups: Array = []
	for r in runs: # lines of one credit are at most 8 pixels apart, two credits at least 12
		if groups.is_empty() or r[0] - groups[-1][1] >= 11:
			groups.append([r[0], r[1]])
		else:
			groups[-1][1] = r[1]
	for g in groups:
		var card := Image.create(w, g[1] - g[0] + 1, false, Image.FORMAT_RGBA8)
		for y in card.get_height():
			for x in w:
				var c := src.get_pixel(x, g[0] + y)
				if c.r + c.g + c.b > 0.12 and minf(c.r, minf(c.g, c.b)) < 0.7: # the purple script headings are too dark over a picture: lift them
					c = Color(minf(1.0, c.r * 2.4 + 0.1), minf(1.0, c.g * 2.4 + 0.08), minf(1.0, c.b * 2.4 + 0.18))
				card.set_pixel(x, y, Color(c.r, c.g, c.b, 1.0 if c.r + c.g + c.b > 0.12 else 0.0))
		_blocks.append(card)

## The "Discworld" lettering, keyed out of TITLE's picture (gold on dark blue; the strokes are the pixels redder than blue).
func build_logo() -> void:
	_logo = null
	var fi := rm.handles.find_by_name("TITLE.SCN")
	var bg := TinselSceneLoader.load_background(rm, fi) if fi >= 0 else null
	if bg == null:
		errors.append("credits: no TITLE picture for the lettering")
		return
	var src: Image = bg.decoded.image
	var w := src.get_width()
	var rows := 56
	var logo := Image.create(w, rows, false, Image.FORMAT_RGBA8)
	var lit := PackedByteArray()
	lit.resize(w * rows)
	for y in rows:
		for x in w:
			var c := src.get_pixel(x, y)
			if c.r * 255.0 > 60.0 and (c.r - c.b) * 255.0 > 35.0:
				lit[y * w + x] = 1
	# The picture under the lettering holds the glittering sparkles. Keep only the pieces that are big enough to be lettering
	# (the lettering is a few large shapes), plus any small piece in the upper rows (the (R) mark); the specks are dropped.
	var seen := PackedByteArray()
	seen.resize(w * rows)
	for y0 in rows:
		for x0 in w:
			if lit[y0 * w + x0] == 0 or seen[y0 * w + x0] != 0:
				continue
			var comp: Array[int] = []
			var stack: Array[int] = [y0 * w + x0]
			seen[y0 * w + x0] = 1
			var max_y := 0
			while not stack.is_empty():
				var i: int = stack.pop_back()
				comp.append(i)
				max_y = maxi(max_y, i / w)
				for dy in range(-1, 2):
					for dx in range(-1, 2):
						var nx: int = i % w + dx
						var ny: int = i / w + dy
						if nx < 0 or ny < 0 or nx >= w or ny >= rows:
							continue
						var ni := ny * w + nx
						if lit[ni] != 0 and seen[ni] == 0:
							seen[ni] = 1
							stack.append(ni)
			if comp.size() >= LOGO_MIN_PIECE or (comp.size() >= 6 and max_y < LOGO_SMALL_ROWS):
				for i in comp:
					var c := src.get_pixel(i % w, i / w)
					logo.set_pixel(i % w, i / w, Color(c.r, c.g, c.b, 1.0))
	_logo = logo

func block_count() -> int:
	return _blocks.size()

# ------------------------------------------------------------------------------------------ running

func start() -> bool:
	build_blocks()
	build_logo()
	if _blocks.size() != entries().size() or _logo == null:
		errors.append("credits: %d credit cards for %d scenes" % [_blocks.size(), entries().size()])
		return false
	steps = entries()
	var h := s.runtime.host
	music = h.music
	var tune := _scene_music(RINCEROO)
	if tune != 0:
		music.play(tune, true)
	music_gain = 1.0
	TinselAdditions.music_fade = 1.0
	active = true
	si = -1
	_enter_logo()
	return true

## The tune RINCEROO's scene script starts (the IMM before its PLAYMIDI), 0 when not found.
func _scene_music(scene_name: String) -> int:
	var fi := rm.handles.find_by_name(scene_name)
	var scene := TinselSceneLoader.load_scene_struc(rm, fi) if fi >= 0 else null
	if scene == null:
		return 0
	var code := TinselSceneLoader.scene_script_bytes(rm, fi, scene)
	var errs: Array[String] = []
	var ins := TinselPCodeDisassembler.disassemble(code, 0, false, errs)
	var midi := TinselDw1Library.index_of("PLAYMIDI")
	for i in range(3, ins.size()):
		if ins[i].opcode == TinselPCodeDisassembler.OP_LIBCALL and ins[i].operand == midi:
			for k in range(i - 1, maxi(i - 5, 0), -1): # PLAYMIDI(handle, loop, complete): the handle is the first IMM before it
				if ins[k].opcode == 1 and ins[k].operand > 1000:
					return ins[k].operand & 0xFFFFFFFF
	return 0

func _enter_logo() -> void:
	blank = true
	t = 0
	_len = LOGO_LEN
	_credit = -1
	_block = -1
	s.brightness = 0.0

func tick() -> void:
	if not active:
		return
	if _post:
		_tick_post()
		return
	if s.runtime != null:
		s.runtime.tick()
	t += 1
	if si < 0: # the lettering
		var b := 1.0
		if t < FADE + 4:
			b = clampf(float(t) / float(FADE + 4), 0.0, 1.0)
		elif t > _len - FADE - 4:
			b = clampf(float(_len - t) / float(FADE + 4), 0.0, 1.0)
		s.brightness = b
		if t >= _len:
			_next_step()
		return
	_run_actions()
	# picture fades
	var b2 := 1.0
	if t < FADE:
		b2 = float(t) / float(FADE)
	elif t > _len - FADE:
		b2 = clampf(float(_len - t) / float(FADE), 0.0, 1.0)
	s.brightness = b2
	if bool(steps[si].get("last", false)) and t > _len - 3 * FADE:
		music_gain = clampf(float(_len - t) / float(3 * FADE), 0.0, 1.0)
		TinselAdditions.music_fade = music_gain
	# the credit
	var a := 0.0
	var ct := t - _credit_at
	if ct >= 0 and ct < FADE:
		a = float(ct) / float(FADE)
	elif ct >= FADE and ct < FADE + CREDIT_HOLD:
		a = 1.0
	elif ct >= FADE + CREDIT_HOLD and ct < 2 * FADE + CREDIT_HOLD:
		a = 1.0 - float(ct - FADE - CREDIT_HOLD) / float(FADE)
	_alpha = a
	_block = si if a > 0.0 else -1
	if t >= _len:
		_next_step()

func _next_step() -> void:
	si += 1
	if si >= steps.size():
		_begin_post()
		return
	_load_step(si)

func _find_index(scene_name: String) -> int:
	return rm.handles.find_by_name(scene_name)

func _load_step(i: int) -> void:
	var st: Dictionary = steps[i]
	var fi := _find_index(st["scene"])
	var fresh := TinselSceneRuntime.new()
	if fi < 0 or not fresh.start(rm, fi, int(st.get("entrance", -1)), PackedInt32Array(), true, null):
		errors.append("credits: could not start %s: %s" % [st["scene"], "; ".join(fresh.errors)])
		_len = 1
		blank = true
		return
	if fresh.master_ctx != null: # DW.SCN's idle-time process must not run during the credits
		fresh.scheduler.contexts.erase(fresh.master_ctx)
		fresh.master_ctx = null
	fresh.host.music = music
	fresh.host.music_locked = true
	fresh.host.samples_locked = true # no scene sounds (the rolling rock, the rain...): only the tune
	for k in st.get("globals", {}):
		fresh.host.globals[int(k)] = int(st["globals"][k])
	fresh.host.control_on = false
	blank = false
	t = 0
	_credit = i
	_credit_at = int(st.get("credit_at", CREDIT_AT))
	_top = bool(st.get("top", false))
	s.runtime = fresh
	s.changes.append(["CREDITS", fresh.info.name, -1])
	s.scene_changed.emit(fresh)
	# the camera
	var sc = st.get("scroll", -1)
	if typeof(sc) == TYPE_STRING and sc == "mid":
		fresh.host.scroll = Vector2i((_scene_width(fresh) - 320) / 2, 0)
	elif typeof(sc) == TYPE_INT and sc >= 0:
		fresh.host.scroll = Vector2i(int(sc), 0)
	elif typeof(sc) == TYPE_ARRAY and sc[0] == "poly":
		fresh.host.scroll = Vector2i(_poly_scroll(fresh, int(sc[1])), 0)
	_hide = st.get("hide", [])
	_keep = st.get("keep", [])
	_compile(st.get("plan", []), fresh)
	var credit_end := _credit_at + 2 * FADE + CREDIT_HOLD
	_len = maxi(credit_end, _plan_end + int(st.get("extra", 0))) + TAIL
	_alpha = 0.0
	_block = -1
	s.brightness = 0.0

func _scene_width(rt: TinselSceneRuntime) -> int:
	if rt.info.background != null and rt.info.background.decoded != null:
		return rt.info.background.decoded.image.get_width()
	return 320

## Camera x that centres polygon number `n` of the scene's table, kept inside the picture.
func _poly_scroll(rt: TinselSceneRuntime, n: int) -> int:
	if n >= 0 and n < rt.info.polygons.size():
		var p: TinselSceneTables.Polygon = rt.info.polygons[n]
		var cx := 0
		for k in 4:
			cx += p.cx[k]
		return clampi(cx / 4 - 160, 0, maxi(0, _scene_width(rt) - 320))
	return 0

var _plan_end := 0
var _keep: Array = [] ## film handles that "hide" leaves alone, even when their actor is in the hide list (ISLAND's foreground foliage)
var _hide: Array = [] ## actor ids whose films are removed every tick (SPACE's floating Rincewind)

## Plan lists into timed actions: [{"at", "op", ...}].
func _compile(plan: Array, rt: TinselSceneRuntime) -> void:
	_actions.clear()
	var cur := 0
	for op in plan:
		match String(op[0]):
			"film":
				_actions.append({"at": cur, "op": "film", "film": op[1]})
			"reel":
				_actions.append({"at": cur, "op": "reel", "film": op[1], "col": int(op[2]), "dx": int(op[3]), "dy": int(op[4])})
			"credit_end":
				cur = _credit_at + 2 * FADE + CREDIT_HOLD
			"run":
				_actions.append({"at": cur, "op": "film", "film": op[1]})
				cur += _film_ticks(op[1])
			"wait":
				cur += int(op[1])
			"scroll":
				_actions.append({"at": cur, "op": "scroll", "x": op[1]})
			"custom":
				var total := 0
				for p in op[2]:
					total += absi(int(p[3]) - int(p[2])) + 1
				_actions.append({"at": cur, "op": "custom", "base": op[1], "parts": op[2], "loop": int(op[3]) if op.size() > 3 else 0})
				var film := TinselStructs.read_film(rm, op[1])
				cur += total * TinselAnimStepper.rate_for_film(film.frame_rate if film != null else 12)
	_plan_end = cur

func _film_ticks(handle: int) -> int:
	var film := TinselStructs.read_film(rm, handle)
	if film == null or film.reels.is_empty():
		return 0
	var sc := TinselAnimScript.decode(rm, film.reels[0].script_handle)
	return sc.frame_handles().size() * TinselAnimStepper.rate_for_film(film.frame_rate)

func _run_actions() -> void:
	var h := s.runtime.host
	if not _hide.is_empty():
		for o in h.objects.duplicate():
			if _hide.has(o.actor_id) and not _keep.has(o.film_handle):
				h.objects.erase(o)
	for a in _actions:
		if a.get("done", false) or int(a["at"]) > t:
			continue
		a["done"] = true
		var known := h.objects.duplicate()
		match String(a["op"]):
			"film":
				h.play_film(a["film"], -1, -1)
			"reel":
				_reel(h, a["film"], int(a["col"]), int(a["dx"]), int(a["dy"]))
			"scroll":
				h.scroll_to(int(a["x"]), 0, 0, 0)
			"custom":
				_custom(h, a["base"], a["parts"], int(a["loop"]))
		# A new object shows nothing until its first tick, so a film that takes over from another would leave one empty tick
		# (the apprentice, the sheep and the door flickered): give each new object its first frame straight away.
		for o in h.objects.duplicate():
			if not known.has(o) and not o.finished and not o.player.is_visible():
				o.tick()

func _keep_reel0(h: TinselSceneHost, film: int) -> void:
	_keep_reel(h, film, 0)

func _keep_reel(h: TinselSceneHost, film: int, col: int) -> void:
	for o in h.objects.duplicate():
		if o.film_handle == film and o.column != col:
			h.objects.erase(o)

## Plays only reel `col` of a film, moved by (dx, dy) from where the reel says it sits. The other reels are dropped, and anything
## that playing the film pushed out (another reel of the same actor) is put back: PAVEMENT's mouse must stay when the tomato reel starts.
func _reel(h: TinselSceneHost, film: int, col: int, dx: int, dy: int) -> void:
	var before: Array = []
	for o in h.objects:
		before.append([o, o.finished, o.replaced])
	h.play_film(film, -1, -1)
	_keep_reel(h, film, col)
	for b in before:
		if not h.objects.has(b[0]):
			b[0].finished = b[1]
			b[0].replaced = b[2]
			h.objects.append(b[0])
	for o in h.objects:
		if o.film_handle == film and o.column == col and (dx != 0 or dy != 0):
			var mi := o.player.multi_init
			o.player.anim_override = Vector2i(mi.x + dx, mi.y + dy)

## A frame-by-frame run of reel 0 of `base`: parts are [film, reel, from, to] (inclusive; from > to runs backwards).
func _custom(h: TinselSceneHost, base: int, parts: Array, loop_n: int = 0) -> void:
	var o := h.play_film(base, -1, -1)
	_keep_reel0(h, base)
	if o == null:
		errors.append("credits: custom film 0x%08X did not start" % base)
		return
	var list := PackedInt64Array()
	for p in parts:
		var film := TinselStructs.read_film(rm, p[0])
		if film == null or int(p[1]) >= film.reels.size():
			errors.append("credits: film 0x%08X reel %d missing" % [p[0], p[1]])
			continue
		var frames := TinselAnimScript.decode(rm, film.reels[int(p[1])].script_handle).frame_handles()
		var a := int(p[2])
		var b := int(p[3])
		var stepn := 1 if b >= a else -1
		var i := a
		while true:
			if i >= 0 and i < frames.size():
				list.append(frames[i])
			if i == b:
				break
			i += stepn
	o.player.stepper = TinselAnimStepper.new(make_script(list, loop_n), o.player.stepper.rate)

## A reel script that shows `frames` one after the other and then stays on the last one (it jumps back to it for ever: a
## script that ends makes the object vanish, which is not what "frozen on its last frame" means).
static func make_script(frames: PackedInt64Array, loop_n: int = 0) -> TinselAnimScript:
	var sc := TinselAnimScript.new()
	var i := 0
	for f in frames:
		var ins := TinselAnimScript.Instr.new()
		ins.index = i
		ins.op = TinselAnimScript.Op.FRAME
		ins.frame_handle = f
		ins.next = i + 1
		sc.instrs[i] = ins
		i += 1
	if loop_n < 0: # the script simply ends (the object goes)
		var e := TinselAnimScript.Instr.new()
		e.index = i
		e.op = TinselAnimScript.Op.END
		sc.instrs[i] = e
		return sc
	var j := TinselAnimScript.Instr.new()
	j.index = i
	j.op = TinselAnimScript.Op.JUMP
	j.arg_x = -1
	j.next = maxi(i - maxi(loop_n, 1), 0) # back to the first of the last loop_n frames (1 = stay on the last one)
	sc.instrs[i] = j
	return sc

# ------------------------------------------------------------------------------------------ the post-credit scene

## Back to ENDGAME as it was left: the last film frozen on its final frame, then after a moment the camera goes right to the
## stocks (FINALE's film 01853AFC, played where it sits), Chucky says his line, and the picture cuts to black.
func _begin_post() -> void:
	_post = true
	_post_state = 0
	_post_t = 0
	_credit = -1
	_block = -1
	_alpha = 0.0
	music.stop()
	TinselAdditions.music_fade = 1.0
	var fi := _find_index("ENDGAME.SCN")
	var fresh := TinselSceneRuntime.new()
	if fi < 0 or not fresh.start(rm, fi, -1, PackedInt32Array(), true, null):
		errors.append("credits: could not start ENDGAME: %s" % "; ".join(fresh.errors))
		_finish()
		return
	if fresh.master_ctx != null:
		fresh.scheduler.contexts.erase(fresh.master_ctx)
		fresh.master_ctx = null
	fresh.host.music = music
	fresh.host.control_on = false
	blank = false
	s.runtime = fresh
	s.changes.append(["CREDITS", fresh.info.name, -1])
	s.scene_changed.emit(fresh)
	_custom(fresh.host, FROZEN_FILM, [[FROZEN_FILM, 0, 79, 79]])
	s.brightness = 0.0

func _tick_post() -> void:
	var h := s.runtime.host
	s.runtime.tick()
	_post_t += 1
	if _post_state == 0:
		s.brightness = clampf(float(_post_t) / float(FADE), 0.0, 1.0)
		if _post_t >= POST_PAN_AT:
			_post_state = 1
			_post_t = 0
			h.play_film(STOCKS_FILM, -1, -1)
			var far := maxi(0, _scene_width(s.runtime) - 320)
			h.scroll_to(far, 0, 0, 0)
	elif _post_state == 1:
		if h.scroll.x >= maxi(0, _scene_width(s.runtime) - 320) - 1 and _post_t > 4:
			_post_state = 2
			_post_t = 0
	elif _post_state == 2:
		if _post_t >= POST_SAY_GAP:
			_post_state = 3
			_post_t = 0
			TinselAdditions.credits_say_pos = Vector2i(_scene_width(s.runtime) - 160, 60)
			var ctx := s.runtime.spawn_context(TinselAdditions.CREDITS_SAY_SCRIPT, "credits chucky", 0)
			if ctx == null:
				errors.append("credits: Chucky's line could not start")
	elif _post_state == 3:
		if _post_t >= POST_END_GAP:
			s.brightness = 0.0 # a cut to black
			_finish()

## Back to the title screen (a new game, like RESTARTGAME at the end of the old credits).
func _finish() -> void:
	active = false
	blank = false
	TinselAdditions.music_fade = 1.0
	_post = false
	s.credits_done = true

# ------------------------------------------------------------------------------------------ drawing

## Blend the credit (and the lettering) over the picture PlayScene has composed (320x200).
func compose(img: Image) -> void:
	if not active:
		return
	if si < 0 and _logo != null:
		img.blend_rect(_logo, Rect2i(Vector2i.ZERO, _logo.get_size()), Vector2i((img.get_width() - _logo.get_width()) / 2, 72))
		return
	if _block < 0 or _block >= _blocks.size() or _alpha <= 0.0:
		return
	var step := int(round(_alpha * 12.0))
	if step <= 0:
		return
	var key := "%d:%d" % [_block, step]
	if not _cache.has(key):
		var src := _blocks[_block]
		var im := Image.create(src.get_width(), src.get_height(), false, Image.FORMAT_RGBA8)
		var k := float(step) / 12.0
		for y in src.get_height():
			for x in src.get_width():
				var c := src.get_pixel(x, y)
				im.set_pixel(x, y, Color(c.r, c.g, c.b, c.a * k))
		_cache[key] = im
	var card: Image = _cache[key]
	var pos := Vector2i((img.get_width() - card.get_width()) / 2, 10 if _top else img.get_height() - card.get_height() - 10)
	var band := Image.create(img.get_width(), card.get_height() + 12, false, Image.FORMAT_RGBA8)
	band.fill(Color(0, 0, 0, 0.62 * float(step) / 12.0))
	img.blend_rect(band, Rect2i(Vector2i.ZERO, band.get_size()), Vector2i(0, pos.y - 6))
	img.blend_rect(card, Rect2i(Vector2i.ZERO, card.get_size()), pos)
