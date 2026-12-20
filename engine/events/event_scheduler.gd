class_name TinselEventScheduler
extends Node

class ScheduledEvent:
	var due_ms: int
	var callback: Callable

var events: Array[ScheduledEvent] = []

func schedule(delay_ms: int, callback: Callable) -> void:
	var event := ScheduledEvent.new()
	event.due_ms = Time.get_ticks_msec() + delay_ms
	event.callback = callback
	events.append(event)

func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	for event in events.duplicate():
		if now >= event.due_ms:
			events.erase(event)
			if event.callback.is_valid():
				event.callback.call()
