class_name TinselObjectManager
extends Node

var objects: Dictionary = {}

func register_object(object_id: int, data: Dictionary = {}) -> void:
	objects[object_id] = data

func get_object(object_id: int) -> Dictionary:
	return objects.get(object_id, {})
