extends SceneTree
## S37 (sheet R84): PASTPUB's door never gets drawn in front of the bouncer.
func _max_door_z(on: bool) -> int:
	TinselFixes.off.erase("pub_door_behind")
	if not on: TinselFixes.off["pub_door_behind"] = true
	var rm := TinselResourceManager.new(); rm.initialize("data/DISCWLD")
	var s := TinselSession.new()
	s.start(rm, rm.handles.find_by_name("PASTPUB.SCN"), 3)
	var h = s.runtime.host
	var mz := -1
	for i in 130:
		s.tick()
		for o in h.objects:
			if o.actor_id == 332 and not o.finished: mz = maxi(mz, o.z)
	return mz
func _initialize() -> void:
	var a := _max_door_z(true); var b := _max_door_z(false)
	print("door max z: fix on ", a, " off ", b, " (bouncer 2207)")
	print("TEST S37 OK" if a < 2207 and a <= b else "TEST S37 FAIL")
	quit()
