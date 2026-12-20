class_name TinselMt32Driver
extends RefCounted

## What the original Miles "MT32MPU.MDI" driver does, as documented in docs/MT32_DRIVER.md
## (recovered by disassembling the driver; nothing here comes from a ROM).
##
## Reproduced faithfully on purpose:
##  * four Roland DT1 SysEx messages at start-up, in this order;
##  * every channel message is forwarded unchanged, EXCEPT the AIL private controllers,
##    which the driver consumes itself;
##  * NO General MIDI -> MT-32 patch translation (program numbers are sent as they are).

const DEVICE_ID := 0x10
const MODEL_ID := 0x16 ## MT-32
const CMD_DT1 := 0x12

## The driver waits on VGA retrace between messages; ~70 Hz.
const FRAME_SECONDS := 1.0 / 70.0

## [name, address(3), data, delay_frames_after]
const INIT := [
	["reset", [0x7F, 0x00, 0x00], [0x01], 12],
	["channel assignment (parts 1-8 -> MIDI ch 2-9, rhythm -> ch 10)", [0x10, 0x00, 0x0D], [1, 2, 3, 4, 5, 6, 7, 8, 9], 4],
	["partial reserve (3,4,3,4,3,4,3,4 + rhythm 4 = 32)", [0x10, 0x00, 0x04], [3, 4, 3, 4, 3, 4, 3, 4, 4], 4],
	["reverb (mode 0 room, time 3, level 2)", [0x10, 0x00, 0x01], [0, 3, 2], 4],
]

## Roland checksum: (128 - sum(addr + data) mod 128) mod 128.
static func checksum(addr: Array, data: Array) -> int:
	var s := 0
	for b in addr:
		s += b
	for b in data:
		s += b
	return (128 - (s % 128)) % 128

static func dt1(addr: Array, data: Array) -> PackedByteArray:
	var m := PackedByteArray([0xF0, 0x41, DEVICE_ID, MODEL_ID, CMD_DT1])
	for b in addr:
		m.append(b)
	for b in data:
		m.append(b)
	m.append(checksum(addr, data))
	m.append(0xF7)
	return m

## [{name, bytes: PackedByteArray, delay_frames: int}] in sending order.
static func init_messages() -> Array:
	var out: Array = []
	for e in INIT:
		out.append({"name": e[0], "bytes": dt1(e[1], e[2]), "delay_frames": e[3]})
	return out

## True when the original driver would send this channel message to the MT-32.
## Consumed by the driver or the sequencer (never reach the device):
##   CC 0x20-0x2E (timbre blocks), 0x3A-0x3F, 0x71, 0x72 (driver controllers)
##   CC 0x6E-0x78 (110-120: AIL sequencer controllers, incl. 116/117 FOR/NEXT loops)
static func forwards(status: int, data1: int) -> bool:
	if (status & 0xF0) != 0xB0:
		return true
	if data1 >= 0x20 and data1 <= 0x2E:
		return false
	if data1 >= 0x3A and data1 <= 0x3F:
		return false
	if data1 == 0x71 or data1 == 0x72:
		return false
	if data1 >= 0x6E and data1 <= 0x78:
		return false
	return true
