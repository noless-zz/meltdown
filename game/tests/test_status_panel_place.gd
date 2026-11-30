extends RefCounted

## The status panel's fixed place (#1452, #1545). Since #1462 it draws no row
## in flight, but the flight-test panel and the escape cue still hang from it,
## so it must keep out of the middle of the view, inside both eyes, and still
## in the view however the ship turns. The retired corner setting's bottom-left
## corner is that place now; nothing chooses another.
##
## The panel is projected from the eye point of each cockpit file with every
## row it may draw filled in (`StatusPanelBounds`, `EyeViews`). Presentation
## only (ARC-3).

const COCKPIT_DIR: String = "res://xr/cockpits"
## The rows still need only a glance and a small turn of the head.
const VIEW_LIMIT_DEG: float = 50.0


func _cockpit_files() -> Array[String]:
	var files: Array[String] = []
	for file: String in DirAccess.get_files_at(COCKPIT_DIR):
		if file.ends_with(".json"):
			files.append("%s/%s" % [COCKPIT_DIR, file])
	files.sort()
	return files


func test_the_fixed_place_is_the_old_bottom_left_corner() -> String:
	var at: Vector3 = StatusPanelLook.shared()["place_m"]
	if not at.is_equal_approx(Vector3(-0.258, -0.223, -0.553)):
		return "the panel's place moved to %s" % at
	var placed: Transform3D = StatusPanel.rig_transform(Transform3D.IDENTITY)
	if not placed.origin.is_equal_approx(at):
		return "the panel sits at %s, not the look's %s" % [placed.origin, at]
	# Faced at the eye with its rows level.
	if absf(placed.basis.x.y) > 0.0001 or placed.basis.z.dot(-at.normalized()) < 0.9999:
		return "the panel is not faced at the eye with level rows: %s" % placed.basis
	return ""


func test_the_place_keeps_out_of_the_middle_of_the_view_on_any_cockpit() -> String:
	var files: Array[String] = _cockpit_files()
	if files.size() < 4:
		return "expected the four cockpit files, found %s" % [files]
	var panel: StatusPanel = StatusPanel.new()
	var points: Array[Vector3] = StatusPanelBounds.drawn_points(panel)
	panel.free()
	# Turned and moved, as after a recentre in a turned seat.
	var cockpit: Transform3D = Transform3D(Basis(Vector3.UP, 0.7), Vector3(0.3, 1.2, -0.4))
	var message: String = ""
	for file: String in files:
		var spec: CockpitSpec = CockpitSpec.load_file(file)
		if spec == null or spec.error != "":
			message = "%s is rejected" % file
			break
		var angles: Vector2 = StatusPanelBounds.angles(points, StatusPanel.rig_transform(cockpit), cockpit)
		var centre: float = StatusPanelBounds.centre_angle(StatusPanel.rig_transform(cockpit), cockpit)
		if centre < StatusPanelBounds.CENTRAL_CONE_DEG and message == "":
			message = "%s: the panel's centre is %.1f degrees from straight ahead" % [file.get_file(), centre]
		if angles.x < StatusPanelBounds.ROW_CONE_DEG and message == "":
			message = "%s: the panel comes %.1f degrees from straight ahead" % [file.get_file(), angles.x]
		if angles.y > VIEW_LIMIT_DEG and message == "":
			message = "%s: a row is %.1f degrees off ahead" % [file.get_file(), angles.y]
	return message


func test_the_place_lies_inside_both_eyes_on_every_cockpit() -> String:
	var files: Array[String] = _cockpit_files()
	var views: EyeViews = EyeViews.load_file()
	if views.error != "":
		return "the shipped eye views are rejected: %s" % views.error
	var panel: StatusPanel = StatusPanel.new()
	var points: Array[Vector3] = StatusPanelBounds.drawn_points(panel)
	panel.free()
	var cockpit: Transform3D = Transform3D(Basis(Vector3.UP, 0.7), Vector3(0.3, 1.2, -0.4))
	var message: String = ""
	for file: String in files:
		var frame: CockpitFrame = CockpitFrame.new(CockpitSpec.load_file(file))
		var placed: StatusPanel = StatusPanel.new()
		RigViews.place_at(cockpit, frame, placed)
		var problem: String = StatusPanelBounds.eyes_problem(points, placed.transform, frame.transform, views)
		placed.free()
		if problem != "" and message == "":
			message = "%s: %s" % [file.get_file(), problem]
		frame.free()
	return message


func test_turning_or_rolling_the_ship_keeps_the_panel_still_in_the_view() -> String:
	var panel: StatusPanel = StatusPanel.new()
	var points: Array[Vector3] = StatusPanelBounds.drawn_points(panel)
	var views: EyeViews = EyeViews.load_file()
	var message: String = ""
	var seen: Array[Vector3] = []
	# Level, yawed, rolled, pitched and all three, far from the origin.
	var poses: Array[Transform3D] = [Transform3D.IDENTITY,
		Transform3D(Basis(Vector3.UP, 1.9), Vector3(4.0, 0.0, -2.0)),
		Transform3D(Basis(Vector3.FORWARD, 2.6), Vector3(0.0, 3.0, 1.0)),
		Transform3D(Basis(Vector3.RIGHT, -1.2), Vector3(-1.0, 1.5, 0.0)),
		Transform3D(Basis.from_euler(Vector3(0.8, -2.2, 1.4)), Vector3(9.0, -4.0, 7.0))]
	for pose: Transform3D in poses:
		RigViews.place_at(pose, null, panel)
		var into: Transform3D = pose.affine_inverse() * panel.transform
		if seen.is_empty():
			for point: Vector3 in points:
				seen.append(into * point)
		for index: int in points.size():
			if (into * points[index]).distance_to(seen[index]) > 0.0005 and message == "":
				message = "the panel moved in the view at ship pose %s" % pose
		var problem: String = StatusPanelBounds.eyes_problem(points, panel.transform, pose, views)
		if problem != "" and message == "":
			message = "at ship pose %s: %s" % [pose, problem]
	panel.free()
	return message


func test_the_panel_is_fixed_to_the_cockpit() -> String:
	var cockpit: Transform3D = Transform3D(Basis(Vector3.RIGHT, 0.3), Vector3(0.0, 1.1, 0.2))
	var panel: StatusPanel = StatusPanel.new()
	RigViews.place_at(cockpit, null, panel)
	var placed: Transform3D = panel.transform
	panel.free()
	var expected: Transform3D = cockpit * StatusPanelLook.placement(StatusPanelLook.shared())
	if not placed.is_equal_approx(expected):
		return "the panel placed at %s, expected %s" % [placed, expected]
	return ""
