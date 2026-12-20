extends RefCounted
var film_handle := 0
var column := 0
var z := 0
var finished := false
func _init(f: int, c: int, zz: int) -> void:
	film_handle = f; column = c; z = zz
