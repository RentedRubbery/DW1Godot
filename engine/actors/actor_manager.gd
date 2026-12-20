class_name TinselActorManager
extends Node

var actors: Dictionary = {}

func create_actor(actor_id: int) -> Dictionary:
	var actor := {
		"id": actor_id,
		"position": Vector2.ZERO,
		"facing": 0,
		"visible": true,
		"animation": -1,
		"frame": 0,
		"moving": false,
		"speaking": false
	}
	actors[actor_id] = actor
	return actor

func remove_actor(actor_id: int) -> void:
	actors.erase(actor_id)
