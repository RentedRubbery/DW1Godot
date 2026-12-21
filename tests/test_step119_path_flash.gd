extends SceneTree
## RAMKIN: after text 2903 has been spoken the Path tag flashes four times (12 ticks on, 12 off).
var fails := 0
func ck(c: bool, m: String) -> void:
	if not c:
		fails += 1
		print("FAIL: ", m)
func _tags(h) -> int:
	var n := 0
	for t in h.text_items:
		if t.kind == "tag": n += 1
	return n
func _initialize() -> void:
	var rm := TinselResourceManager.new(); rm.initialize("data/DISCWLD")
	var s := TinselSession.new()
	s.start(rm, rm.handles.find_by_name("RAMKIN.SCN"), 1)
	for i in 30: s.tick()
	var h = s.runtime.host
	var ctx := TinselVmContext.new(PackedByteArray([0]), "t")
	var idx := -1
	for i in 200:
		if TinselDw1Library.name_of(i) == "TALK": idx = i
	h.talk_depth = 0
	h.call_library(ctx, idx, PackedInt32Array([0, 2903]))
	h.talk_depth = 1
	s.tick()
	ck(_tags(h) == 0, "no flash while she speaks")
	h.talk_depth = 0
	var on_runs := 0
	var was := false
	for i in 140:
		s.tick()
		var on := _tags(h) > 0
		if on and not was: on_runs += 1
		was = on
	ck(on_runs == 4, "four flashes: %d" % on_runs)
	ck(_tags(h) == 0, "tag gone at the end")
	# no tag text while a TOPPLAY close-up window is up (the book cover swap)
	h.tags_active = true
	h.printed_tag = {"poly": 39, "text": 4988}
	h.top_window = true
	h._update_tag_text()
	ck(h._tag_item == null, "no tag over the top window")
	h.top_window = false
	h._update_tag_text()
	ck(h._tag_item != null, "tag back when it closes")
	print("TEST S119 ", "OK" if fails == 0 else "FAIL")
	quit()
