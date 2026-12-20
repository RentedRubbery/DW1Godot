class_name TinselSplash
extends RefCounted

## Addition 23: the screen before the title. Shows the saving picture and says what it means.
## Shown once per run, before the game starts at PSYGNOSI (or, if the game was started in some other scene, when it first hands over to TITLE.SCN). The game session holds the hand-over (TinselSession.splash_wanted)
## until the front end (PlayScene) has shown this and called finish(); with no front end (tests, tools) it is never held.

const TEXT := "When you see this icon, the game is saving. Please do not turn off your system while this icon is on screen."
const SECONDS := 6.0
const SKIPPABLE_AFTER := 1.5
const FADE_SECONDS := 0.6 ## in from black at the start, out to black at the end

static var front_end := false ## set by PlayScene: somebody is there to show it
static var done := false ## already shown in this run

## True when the splash should be shown (before the game starts, or later before the title if the game was started elsewhere).
static func wanted() -> bool:
	return front_end and not done and TinselAdditions.on(TinselAdditions.TITLE_SPLASH)

## How bright the splash is `t` seconds in. `out_at` is when it starts to leave (SECONDS - FADE_SECONDS, or earlier when skipped).
static func brightness(t: float, out_at: float) -> float:
	return clampf(minf(t, out_at + FADE_SECONDS - t) / FADE_SECONDS, 0.0, 1.0)

## {image: the frame with its text, slot: where the picture goes}
static func build(icon: TinselSaveIcon) -> Dictionary:
	var reserve := maxi(icon.size().y, 8)
	return TinselStartupNotice.render_slot(TEXT, false, reserve)

## The splash picture `clock` seconds in.
static func frame(base: Dictionary, icon: TinselSaveIcon, clock: float) -> Image:
	var im := (base["image"] as Image).duplicate() as Image
	var f := icon.frame_at(clock)
	if f != null:
		var slot: Rect2i = base["slot"]
		var at := Vector2i(slot.position.x + (slot.size.x - f.get_width()) / 2, slot.position.y + (slot.size.y - f.get_height()) / 2)
		im.blend_rect(f, Rect2i(Vector2i.ZERO, f.get_size()), at)
	return im
