extends Node

## Entry point for the reconstructed Tinsel runtime.
##
## This project deliberately starts as an engine scaffold rather than a
## Discworld-specific game implementation. Original resources can be added
## under res://data/ or mounted externally once the resource layer is ready.

var runtime: TinselRuntime

func _ready() -> void:
	runtime = TinselRuntime.new()
	add_child(runtime)
	runtime.initialize()
