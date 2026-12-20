class_name TinselDialogueSystem
extends Node

signal speech_started(actor_id: int, speech_id: int)
signal speech_finished(actor_id: int, speech_id: int)

func speak(actor_id: int, speech_id: int) -> void:
	speech_started.emit(actor_id, speech_id)
	# TODO: Resolve text/audio and reproduce timing/animation semantics.
