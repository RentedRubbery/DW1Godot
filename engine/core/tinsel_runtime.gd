class_name TinselRuntime
extends Node

## Top-level runtime coordinator.
##
## The architecture mirrors the major responsibilities visible in the
## original Tinsel implementation while remaining idiomatic Godot.

var resources: TinselResourceManager
var scenes: TinselSceneManager
var actors: TinselActorManager
var animation: TinselAnimationSystem
var movement: TinselMovementSystem
var objects: TinselObjectManager
var events: TinselEventScheduler
var vm: TinselPCodeVM
var audio: TinselAudioSystem
var dialogue: TinselDialogueSystem
var save_system: TinselSaveSystem
var debug: TinselDebugState

func initialize() -> void:
	resources = TinselResourceManager.new()
	scenes = TinselSceneManager.new()
	actors = TinselActorManager.new()
	animation = TinselAnimationSystem.new()
	movement = TinselMovementSystem.new()
	objects = TinselObjectManager.new()
	events = TinselEventScheduler.new()
	vm = TinselPCodeVM.new()
	audio = TinselAudioSystem.new()
	dialogue = TinselDialogueSystem.new()
	save_system = TinselSaveSystem.new()
	debug = TinselDebugState.new()

	add_child(resources)
	add_child(scenes)
	add_child(actors)
	add_child(animation)
	add_child(movement)
	add_child(objects)
	add_child(events)
	add_child(vm)
	add_child(audio)
	add_child(dialogue)
	add_child(save_system)
	add_child(debug)

	debug.log("Tinsel runtime initialized")

	if resources.initialize():
		debug.log("Resources: %d handles from %s" % [resources.handles.entries.size(), resources.data_dir.root])
		for warning in resources.handles.warnings:
			debug.log("WARNING: " + warning)
	else:
		for message in resources.errors:
			debug.log("RESOURCE ERROR: " + message)
