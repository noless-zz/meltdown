extends SceneTree
func _init() -> void:
	var t: RefCounted = load("res://tests/test_drop_compare_view.gd").new()
	var look: DropCompareLook = DropCompareLook.load_file()
	for cockpit: String in ["anchored", "guided", "open", "glass"]:
		var frame: Node3D = t._frame(cockpit)
		var view: DropCompareView = DropCompareView.feed(frame, t._widest(look))
		print(cockpit, " popup ", t._box(look.numbers["yaw_deg"], look.numbers["pitch_deg"], view.plate_size, view.distance_m), " d ", view.distance_m)
		var spec: CockpitSpec = CockpitSpec.load_file(t._path(cockpit))
		for r: CockpitReadout in spec.readouts:
			if r.id == "alarm" or r.id == "held":
				print("   ", r.id, " ", t._box(r.yaw_deg, r.pitch_deg, r.size_m, r.distance_m))
		frame.free()
	quit()
