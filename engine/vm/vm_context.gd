class_name TinselVmContext
extends RefCounted

## One running p-code program: ScummVM's INT_CONTEXT (pcode.h).
## ip is a byte offset from the start of `code`; stack slots are int32.

const STACK_SIZE := 128 ## PCODE_STACK_SIZE

enum State { READY, SLEEPING, HALTED, FAULTED }

var name: String = ""
var code: PackedByteArray = PackedByteArray()
var code_handle: int = 0
var ip: int = 0
var sp: int = 0
var bp: int = 1
var stack: PackedInt32Array = PackedInt32Array()
var state: int = State.READY

# Context the original passes along (used by library calls)
var event: int = 0
var poly: int = -1
var object_id: int = 0 ## inventory object whose script this is (PRINTOBJ)
var actor_id: int = 0
var effect_actor: int = 0 ## EFFECTACTOR: the actor that triggered an EFFECT polygon
var esc_on: bool = false
var my_escape: int = 0
## ScummVM g_escEvents (starts at 1): counts ESCAPE presses; ESCON remembers it, and while ESC is on every waiting call ends
## as soon as the counter differs from what ESCON saw (tinlib.cpp: `escOn && myEscape != GetEscEvents()`).
static var esc_events: int = 1

func escaped() -> bool:
	return esc_on and my_escape != esc_events

var error_text: String = ""
## Set when another process took a token this one held (tinlib GetToken).
var killed: bool = false
var steps: int = 0

## A library call that has not finished: {index, effect, returns, value, sleep_left, wait}
var pending: Dictionary = {}

func _init(p_code: PackedByteArray = PackedByteArray(), p_name: String = "") -> void:
	code = p_code
	name = p_name
	stack.resize(STACK_SIZE)
	stack.fill(0)
	sp = 0
	bp = sp + 1

func fault(text: String) -> void:
	state = State.FAULTED
	error_text = "%s @%d: %s" % [name, ip, text]

func is_finished() -> bool:
	return state == State.HALTED or state == State.FAULTED
