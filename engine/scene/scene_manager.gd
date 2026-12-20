class_name TinselSceneManager
extends Node

var current_scene_id: int = -1
var current_scene_data: Dictionary = {}

func load_scene(scene_id: int) -> bool:
	current_scene_id = scene_id
	current_scene_data = {}
	return true

func unload_scene() -> void:
	current_scene_id = -1
	current_scene_data.clear()
