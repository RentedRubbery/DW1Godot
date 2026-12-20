extends SceneTree
## A PRINT/TALKAT line with no recording ends by itself after length + a few ticks (it used to stay until a click: the countdown
## lived in a variable the waiting function copied instead of shared).
func _initialize() -> void:
	var rm := TinselResourceManager.new(); rm.initialize("data/DISCWLD")
	var s := TinselSession.new()
	s.start(rm, rm.handles.find_by_name("DUNGEON.SCN"), 1)
	for i in 5: s.tick()
	var h = s.runtime.host
	var ctx := TinselVmContext.new(PackedByteArray([0]), "test")
	var id := 4967 # "Cell": a tag label, no recording
	var res = h._print(ctx, 100, 100, id, 0, false)
	var n := 0
	var expected: int = h.text_time(h.strings.get_bytes(id))
	while n < 2000 and not res.wait.call():
		n += 1
	print("ended after ", n, " polls, expected about ", expected)
	print("TEST S62 OK" if h.sound.sample_exists(id, true) == false and n > 5 and n < 2000 and absi(n - expected) <= 2 else "TEST S62 FAIL")
	quit()
