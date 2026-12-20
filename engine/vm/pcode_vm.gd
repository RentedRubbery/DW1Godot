class_name TinselPCodeVM
extends Node

## Tinsel virtual processor.
##
## The opcode table and exact stack/variable semantics should be populated
## from pcode.cpp, tinlib.cpp and the reverse-engineered opcode references.

var instruction_pointer: int = 0
var stack: Array[int] = []
var variables: Dictionary = {}
var running: bool = false
var current_script_id: int = -1
var trace_enabled: bool = false

func reset() -> void:
	instruction_pointer = 0
	stack.clear()
	variables.clear()
	running = false
	current_script_id = -1

func start(script_id: int, entry_point: int = 0) -> void:
	current_script_id = script_id
	instruction_pointer = entry_point
	running = true

func step() -> void:
	if not running:
		return
	# TODO: Fetch, decode and execute one Tinsel p-code instruction.
	# Unknown instructions should be logged rather than silently ignored.
	running = false
