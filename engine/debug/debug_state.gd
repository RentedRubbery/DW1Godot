class_name TinselDebugState
extends Node

var messages: Array[String] = []

func log(message: String) -> void:
	messages.append(message)
	print("[TINSEL] ", message)

func snapshot(runtime: TinselRuntime) -> Dictionary:
	return {
		"scene": runtime.scenes.current_scene_id if runtime.scenes else -1,
		"actors": runtime.actors.actors.keys() if runtime.actors else [],
		"objects": runtime.objects.objects.keys() if runtime.objects else [],
		"vm": {
			"script": runtime.vm.current_script_id if runtime.vm else -1,
			"ip": runtime.vm.instruction_pointer if runtime.vm else -1,
			"stack": runtime.vm.stack.duplicate() if runtime.vm else []
		}
	}
