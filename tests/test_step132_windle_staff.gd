extends SceneTree
## DINING: the staff-swap script sets g369 before it re-runs Windle's actor script (SETACTOR 162).
var fails := 0
func check(c: bool, w: String) -> void:
	if not c:
		fails += 1
		print("FAIL: ", w)
func _order(rm, on: bool) -> Array:
	TinselFixes.off.erase(TinselFixes.WINDLE_STAFF_IDLE)
	if not on:
		TinselFixes.off[TinselFixes.WINDLE_STAFF_IDLE] = true
	TinselScriptPatches._cache.clear()
	var code := TinselVmCode.at_handle(rm, 0x2C871B87)
	var list := TinselPCodeDisassembler.disassemble(code, 0, false)
	var seq := [] # the order of "g369 = N" stores and SETACTOR 162 calls
	var last_imm := 0
	for x in list:
		if x.name == "IMM":
			last_imm = x.operand
		if x.name == "GSTORE" and x.operand == 369:
			seq.append("g369=%d" % last_imm)
		if x.name == "LIBCALL" and x.operand == 62 and last_imm == 162:
			seq.append("SETACTOR")
	return seq
func _initialize() -> void:
	var rm := TinselResourceManager.new(); rm.initialize("data/DISCWLD")
	var on := _order(rm, true)
	var off := _order(rm, false)
	print("ON ", on, " OFF ", off)
	var a := on.find("g369=547")
	var b := on.find("g369=548")
	check(a >= 0 and a + 1 < on.size() and on[a + 1] == "SETACTOR", "broom handle: SETACTOR after g369=547")
	check(b >= 0 and b + 1 < on.size() and on[b + 1] == "SETACTOR", "snake: SETACTOR after g369=548")
	var c := off.find("g369=547")
	check(c > 0 and off[c - 1] == "SETACTOR", "off: the original order")
	TinselFixes.off.erase(TinselFixes.WINDLE_STAFF_IDLE)
	TinselScriptPatches._cache.clear()
	print("TEST 132 ", "OK" if fails == 0 else "FAILED %d" % fails)
	quit()
