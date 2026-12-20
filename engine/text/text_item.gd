class_name TinselTextItem
extends RefCounted

## A piece of on-screen text (speech, PRINT, a tag label). Drawn above all film
## objects. `owner` is the script process that put it up; if that process is
## killed, `cleanup` (restore control/tags/reels) still runs.

var image: Image
var top_left: Vector2i = Vector2i.ZERO
var owner: TinselVmContext
var cleanup: Callable = Callable()
var kind: String = "" ## "talk", "print" or "tag"

func right() -> int:
	return top_left.x + image.get_width()

func bottom() -> int:
	return top_left.y + image.get_height()

func move_by(dx: int, dy: int) -> void:
	top_left += Vector2i(dx, dy)
