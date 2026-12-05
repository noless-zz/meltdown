extends RefCounted

## Every label leader within the layout's `max_leader_m` (#1860, PLT-5, CMF-4,
## ARC-3). On the headset the left Y label's leader ran 170 mm in the resting
## grip: its part was measured on the runtime model far from the Y button. A
## measured part further than `max_part_off_table_m` from the Quest 3 table is
## now dropped for the table's point, and every part within that distance keeps
## every leader within the limit, in every scheme, both hand modes and both
## poses the label checks hold.

const CLEARANCE: GDScript = preload("res://tests/test_control_label_clearance.gd")
const QUEST3: String = "/interaction_profiles/meta/touch_controller_plus"
const POSES: Array[String] = [ControlLabelClearance.POSE_HELD, ControlLabelClearance.POSE_CLOSE]
## Where the far Y part sits, right-hand space: 6 cm to the inner side of the
## table's Y, 3 cm up and back, as a wrongly matched node might.
const FAR_Y_OFFSET: Vector3 = Vector3(-0.06, 0.03, 0.03)


## The first leader over `max_leader_m` with the hands in either pose, or "".
static func _long_leader(rig: Node, layout: Dictionary) -> String:
	var limit: float = float(layout["max_leader_m"])
	for pose: String in POSES:
		ControlLabelClearance.place_hands(rig, layout, pose)
		ControlLabelClearance.face_all(rig, Transform3D.IDENTITY)
		for hand: String in ControlLabelClearance.HANDS:
			var leaders: Dictionary = (rig.call("model_for", hand) as ControllerModel).label_set().leaders()
			for control: Variant in leaders:
				var ends: Array = leaders[control]
				var length: float = (ends[0] as Vector3).distance_to(ends[1])
				if length > limit:
					return "%s: %s %s leader is %.0f mm" % [pose, hand, control, length * 1000.0]
	return ""


## Every direction to a cube's faces, edges and corners.
static func _directions() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for x: int in [-1, 0, 1]:
		for y: int in [-1, 0, 1]:
			for z: int in [-1, 0, 1]:
				if x != 0 or y != 0 or z != 0:
					out.append(Vector3(x, y, z).normalized())
	return out


## The default scheme's rig with the left hand's runtime model holding an X
## part on the table and a Y part `y_offset` from the table (right-hand space).
static func _rig_with_runtime_y(y_offset: Vector3, anchors: ControllerAnchors) -> Node:
	var rig: Node = CLEARANCE._rig(ThumbstickMapping.DEFAULT_LAYOUT_FILE, false, false)
	var model: ControllerModel = rig.call("model_for", "left") as ControllerModel
	model.runtime_profile = QUEST3
	model.set("_anchors", anchors)
	var table: Dictionary = anchors.table_points(QUEST3)
	var holder: Node3D = Node3D.new()
	model.runtime_models().add_child(holder)
	var parts: Dictionary = {"b_button_x": table["button_lower"], "b_button_y": table["button_upper"] + y_offset}
	for part: String in parts:
		var node: Node3D = Node3D.new()
		node.name = part
		var right: Vector3 = parts[part]
		node.position = Vector3(-right.x, right.y, right.z)  # The left model's own space.
		holder.add_child(node)
	model.on_runtime_model_added(holder)
	rig.call("refresh_labels")
	return rig


func test_every_leader_of_every_layout_is_within_the_limit() -> String:
	var layout: Dictionary = ControlLabelLayout.load_file()
	for scheme: String in CLEARANCE._schemes():
		for left_handed: bool in [false, true]:
			for quest3: bool in [false, true]:
				var rig: Node = CLEARANCE._rig(scheme, left_handed, quest3)
				var message: String = _long_leader(rig, layout)
				rig.free()
				if message != "":
					return "%s, left-handed %s, Quest 3 %s: %s" % [scheme.get_file(), left_handed, quest3, message]
	return ""


func test_the_shipped_file_sets_a_trust_distance() -> String:
	var anchors: ControllerAnchors = ControllerAnchors.load_file()
	if anchors.error != "":
		return anchors.error
	if anchors.max_part_off_table_m <= 0.0:
		return "max_part_off_table_m is off"
	return ""


func test_parts_within_the_trust_distance_keep_every_leader_within_the_limit() -> String:
	var layout: Dictionary = ControlLabelLayout.load_file()
	var shipped: ControllerAnchors = ControllerAnchors.load_file()
	var reach: float = shipped.max_part_off_table_m
	var rig: Node = CLEARANCE._rig(ThumbstickMapping.DEFAULT_LAYOUT_FILE, false, true)
	var message: String = ""
	for component: String in ControllerAnchors.COMPONENTS:
		for direction: Vector3 in _directions():
			var moved: ControllerAnchors = ControllerAnchors.load_file()
			var table: Dictionary = moved.profiles[QUEST3]
			table[component] = (table[component] as Vector3) + direction * reach
			for hand: String in ControlLabelClearance.HANDS:
				var model: ControllerModel = rig.call("model_for", hand) as ControllerModel
				model.set("_anchors", moved)
				model.set_labels(CLEARANCE.EVERY_CONTROL)
			message = _long_leader(rig, layout)
			if message != "":
				message = "%s moved %.0f mm along %s: %s" % [component, reach * 1000.0, direction, message]
				break
		if message != "":
			break
	rig.free()
	return message


func test_a_far_y_part_is_dropped_and_the_labels_are_clear() -> String:
	var anchors: ControllerAnchors = ControllerAnchors.load_file()
	var rig: Node = _rig_with_runtime_y(FAR_Y_OFFSET, anchors)
	var model: ControllerModel = rig.call("model_for", "left") as ControllerModel
	var leaders: Dictionary = model.label_set().leaders()
	var want_y: Vector3 = model.label_set().mirror(anchors.table_points(QUEST3)["button_upper"])
	var message: String = ""
	if model.anchor_source() != ControllerAnchors.SOURCE_NODES:
		message = "source is %s, want nodes (X is measured)" % model.anchor_source()
	elif not ((leaders["button_upper"] as Array)[1] as Vector3).is_equal_approx(want_y):
		message = "the Y leader ends at %s, want the table's %s" % [(leaders["button_upper"] as Array)[1], want_y]
	if message == "":
		message = ControlLabelClearance.check(rig)
	rig.free()
	return message


func test_without_the_trust_distance_the_far_y_part_fails_the_check() -> String:
	# The device fault, reproduced: the check must catch it, or the test above proves nothing.
	var anchors: ControllerAnchors = ControllerAnchors.load_file()
	anchors.max_part_off_table_m = 0.0
	var rig: Node = _rig_with_runtime_y(FAR_Y_OFFSET, anchors)
	var message: String = ControlLabelClearance.check(rig)
	rig.free()
	if not message.contains("left button_upper leader"):
		return "the far Y part gave '%s', want the Y leader over the limit" % message
	return ""


func test_parts_off_table_mirrors_the_left_hand() -> String:
	var table: Dictionary = {"button_upper": Vector3(0.012, 0.002, 0.026)}
	var near_left: Dictionary = {"button_upper": Vector3(-0.012, 0.002, 0.036)}
	if not ControllerAnchors.parts_off_table(near_left, "left", table, 0.025).is_empty():
		return "a left part 10 mm from the table was dropped"
	if ControllerAnchors.parts_off_table(near_left, "right", table, 0.025).is_empty():
		return "the same point on the right hand, 26 mm off, was kept"
	if not ControllerAnchors.parts_off_table(near_left, "right", table, 0.0).is_empty():
		return "a limit of 0 dropped a part"
	return ""


func test_a_trust_distance_out_of_range_is_rejected() -> String:
	var json: JSON = JSON.new()
	json.parse(FileAccess.get_file_as_string(ControllerAnchors.DEFAULT_FILE))
	var data: Dictionary = json.data
	for bad: Variant in [0.05, -0.01, "far"]:
		data[ControllerAnchors.MAX_OFF_KEY] = bad
		var parsed: ControllerAnchors = ControllerAnchors.parse_data(data)
		if not parsed.error.contains(ControllerAnchors.MAX_OFF_KEY):
			return "%s gave '%s'" % [bad, parsed.error]
	data[ControllerAnchors.MAX_OFF_KEY] = 0.02
	var good: ControllerAnchors = ControllerAnchors.parse_data(data)
	if good.error != "" or not is_equal_approx(good.max_part_off_table_m, 0.02):
		return "0.02 gave '%s', %s" % [good.error, good.max_part_off_table_m]
	return ""
