extends RefCounted

## Control labels the owner can tell apart (#1711, PLT-5, GFX-2, ARC-3, ARC-4):
## rows follow their buttons' angle and height so no two leaders cross, each
## leader ends at its own button even when a runtime model keeps its parts at
## one point, the check fails on crossing leaders and on labels outside the
## view cone, and the text on its plate keeps the contrast the layout asks for.
## The shipped schemes at both poses, both hands and both handednesses are
## judged in `test_control_label_clearance.gd`, which now covers crossings too.

const RIG_SCENE: String = "res://xr/xr_rig.tscn"
const LABEL_LAYOUT: GDScript = preload("res://tests/test_label_layout.gd")
const EVERY_CONTROL: Dictionary = LABEL_LAYOUT.EVERY_CONTROL


static func _rig() -> Node:
	var rig: Node = (load(RIG_SCENE) as PackedScene).instantiate()
	rig.call("build")
	rig.call("refresh_labels")
	for hand: String in ["left", "right"]:
		(rig.call("model_for", hand) as ControllerModel).on_vendor_model_loaded()
	return rig


static func _label_set(hand: String, layout: Dictionary = ControlLabelLayout.load_file()) -> ControlLabelSet:
	var set: ControlLabelSet = ControlLabelSet.new(hand)
	set.layout = layout
	set.set_labels(EVERY_CONTROL, ControllerAnchors.load_file().table_points(""))
	return set


func test_rows_go_in_the_order_of_their_buttons_angle() -> String:
	# Right-hand column on the right: inner top first, then round the outside.
	var seen: Dictionary = {
		"trigger": Vector2(0.01, -0.03), "menu": Vector2(-0.02, 0.01),
		"button_upper": Vector2(0.02, 0.02), "grip": Vector2(-0.02, -0.03),
	}
	var controls: Array[String] = ["menu", "button_upper", "trigger", "grip"]
	var order: Array[String] = ControlLabelOrder.by_angle(controls, seen, 1.0)
	if order != ["menu", "button_upper", "trigger", "grip"]:
		return "right column order %s" % [order]
	# The same buttons mirrored, column on the left: the same order.
	var mirrored: Dictionary = {}
	for control: String in seen:
		mirrored[control] = Vector2(-(seen[control] as Vector2).x, (seen[control] as Vector2).y)
	var left: Array[String] = ControlLabelOrder.by_angle(controls, mirrored, -1.0)
	if left != order:
		return "left column order %s, want %s" % [left, order]
	# Two labels on one button keep the order of CONTROLS.
	var shared: Dictionary = {"stick_click": Vector2.ONE, "stick": Vector2.ONE}
	var pair: Array[String] = ControlLabelOrder.by_angle(["stick_click", "stick"] as Array[String], shared, 1.0)
	return "" if pair == ["stick", "stick_click"] else "shared button order %s" % [pair]


func test_rows_sit_at_their_buttons_height_when_there_is_room() -> String:
	var heights: Array[float] = ControlLabelOrder.stack([0.05, 0.0, -0.05] as Array[float],
		[0.01, 0.01, 0.01] as Array[float], 0.002)
	for i: int in 3:
		if not is_equal_approx(heights[i], [0.05, 0.0, -0.05][i]):
			return "free rows moved: %s" % [heights]
	# Crowded rows spread round their wanted heights, in order, spaced.
	var crowded: Array[float] = ControlLabelOrder.stack([0.0, 0.001, -0.001] as Array[float],
		[0.01, 0.02, 0.01] as Array[float], 0.002)
	if crowded[0] - crowded[1] < 0.017 - 0.0001 or crowded[1] - crowded[2] < 0.017 - 0.0001:
		return "crowded rows %s are closer than their spacing" % [crowded]
	var middle: float = (crowded[0] + crowded[1] + crowded[2]) / 3.0
	return "" if absf(middle) < 0.001 else "crowded rows drifted to %.4f" % middle


func test_rows_whose_leaders_would_cross_are_swapped() -> String:
	# A button on the inner side's top comes first by angle, but the one on the
	# outer side sits higher, so by angle alone their leaders cross.
	var seen: Dictionary = {"menu": Vector2(-0.05, 0.03), "button_upper": Vector2(0.03, 0.05)}
	var controls: Array[String] = ["button_upper", "menu"]
	var pitches: Dictionary = {"button_upper": 0.01, "menu": 0.01}
	var x: float = 0.08
	var by_angle: Array[String] = ControlLabelOrder.by_angle(controls, seen, 1.0)
	var naive: Array[float] = ControlLabelOrder.stack([0.03, 0.05] as Array[float], [0.01, 0.01] as Array[float], 0.003)
	if by_angle != ["menu", "button_upper"] or not ControlLabelOrder.segments_cross(seen["menu"],
			Vector2(x, naive[0]), seen["button_upper"], Vector2(x, naive[1])):
		return "the case does not cross by angle alone: %s at %s" % [by_angle, naive]
	var arranged: Array = ControlLabelOrder.arrange(controls, seen, 1.0, x, pitches, 0.003, 0.0)
	var order: Array = arranged[0]
	var heights: Array = arranged[1]
	var ends: Dictionary = {}
	for i: int in order.size():
		ends[order[i]] = Vector2(x, heights[i])
	if ControlLabelOrder.segments_cross(seen["button_upper"], ends["button_upper"], seen["menu"], ends["menu"]):
		return "leaders still cross with rows %s at %s" % [order, heights]
	return ""


func test_no_leaders_cross_however_the_hand_is_turned() -> String:
	var layout: Dictionary = ControlLabelLayout.load_file()
	var rig: Node = _rig()
	for hand: String in ["left", "right"]:
		(rig.call("model_for", hand) as ControllerModel).set_labels(EVERY_CONTROL)
	var message: String = ""
	for axis: Vector3 in [Vector3.RIGHT, Vector3.UP, Vector3.FORWARD]:
		for degrees: float in [-90.0, -45.0, 45.0, 90.0, 180.0]:
			ControlLabelClearance.place_hands(rig, layout, ControlLabelClearance.POSE_HELD)
			for hand: String in ["left", "right"]:
				var node: Node3D = rig.get_node("LeftHand" if hand == "left" else "RightHand") as Node3D
				node.basis = Basis(axis, deg_to_rad(degrees)) * node.basis
			ControlLabelClearance.face_all(rig, Transform3D.IDENTITY)
			message = ControlLabelClearance.first_crossing(ControlLabelClearance.view_leaders(rig, Transform3D.IDENTITY))
			if message != "":
				message = "turned %s degrees about %s: %s" % [degrees, axis, message]
				break
		if message != "":
			break
	rig.free()
	return message


func test_crossing_leaders_fail_the_check_naming_the_pair() -> String:
	var leaders: Dictionary = {
		"right grip": [Vector2(0.0, 0.0), Vector2(1.0, 1.0)],
		"right trigger": [Vector2(0.0, 1.0), Vector2(1.0, 0.0)],
		"right menu": [Vector2(1.0, 1.0), Vector2(2.0, 1.0)],
	}
	var message: String = ControlLabelClearance.first_crossing(leaders)
	if not (message.contains("right grip") and message.contains("right trigger")):
		return "crossing leaders gave '%s'" % message
	# Two leaders that only share their button do not cross.
	leaders.erase("right trigger")
	return "" if ControlLabelClearance.first_crossing(leaders) == "" else "a shared end counted as a crossing"


func test_each_leader_starts_at_its_own_button() -> String:
	var table: Dictionary = ControllerAnchors.load_file().table_points("")
	for hand: String in ["left", "right"]:
		var set: ControlLabelSet = _label_set(hand)
		var leaders: Dictionary = set.leaders()
		var message: String = ""
		for control: Variant in leaders:
			var end: Vector3 = (leaders[control] as Array)[1]
			if not end.is_equal_approx(set.mirror(ControlLabelSet.control_point(str(control), table))):
				message = "%s %s ends at %s, not its button" % [hand, control, end]
			for other: Variant in leaders:
				var same_button: bool = ControlLabelSet.POINT_OF.get(control, control) == ControlLabelSet.POINT_OF.get(other, other)
				if other != control and not same_button and end.distance_to((leaders[other] as Array)[1]) < 0.004:
					message = "%s %s and %s leaders end at one point" % [hand, control, other]
		set.free()
		if message != "":
			return message
	return ""


func test_parts_at_one_point_give_way_to_the_table() -> String:
	var anchors: ControllerAnchors = ControllerAnchors.load_file()
	if anchors.min_part_apart_m <= 0.0:
		return "the shipped anchors keep parts at any distance"
	var root: Node3D = Node3D.new()
	var relative: Node3D = Node3D.new()
	relative.add_child(root)
	for part: String in ["b_thumbstick", "b_button_y", "b_button_x", "b_trigger_front"]:
		var node: Node3D = Node3D.new()
		node.name = part
		root.add_child(node)
	var lone: Node3D = Node3D.new()
	lone.name = "b_trigger_grip"
	var grip_at: Vector3 = Vector3(0.02, -0.05, 0.05)
	lone.position = grip_at
	root.add_child(lone)
	var points: Dictionary = anchors.resolve(root, relative, "right", "", ControllerModel.CONTROL_POINTS)["points"]
	relative.free()
	var table: Dictionary = anchors.table_points("")
	for component: String in ["stick_click", "button_upper", "button_lower", "trigger"]:
		if not (points[component] as Vector3).is_equal_approx(table[component]):
			return "%s ends at %s, want the table's %s" % [component, points[component], table[component]]
	if not (points["grip"] as Vector3).is_equal_approx(grip_at):
		return "the lone measured grip was dropped: %s" % points["grip"]
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ControllerAnchors.DEFAULT_FILE))
	data[ControllerAnchors.MIN_APART_KEY] = 0.5
	var bad: ControllerAnchors = ControllerAnchors.parse_data(data)
	return "" if bad.error.contains(ControllerAnchors.MIN_APART_KEY) else "a far min_part_apart_m gave '%s'" % bad.error


func test_labels_outside_the_view_cone_fail_the_check() -> String:
	var rig: Node = _rig()
	var layout: Dictionary = ControlLabelLayout.load_file().duplicate()
	var message: String = ControlLabelClearance.check(rig, layout)
	if message != "":
		rig.free()
		return "shipped labels: %s" % message
	layout["view_cone_deg"] = 5.0
	message = ControlLabelClearance.check(rig, layout)
	rig.free()
	return "" if message.contains("degrees from") else "a 5 degree cone gave '%s'" % message


func test_text_and_plate_meet_the_contrast_against_the_mine() -> String:
	var layout: Dictionary = ControlLabelLayout.load_file()
	var ratio: float = ControlLabelLayout.text_contrast(layout)
	if ratio < float(layout["min_contrast"]) or float(layout["min_contrast"]) < 4.5:
		return "contrast %.1f against a minimum of %.1f" % [ratio, layout["min_contrast"]]
	if ConsoleGauges.contrast(layout["text_color"], layout["mine_color"]) < float(layout["min_contrast"]):
		return "the text fades into the bare mine"
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ControlLabelLayout.DEFAULT_FILE))
	data["text_color"] = [0.3, 0.3, 0.3]
	var grey: Dictionary = ControlLabelLayout.parse(JSON.stringify(data))
	if not str(grey.get("error", "")).contains("min_contrast"):
		return "mid-grey text was accepted: %s" % grey
	data["text_color"] = [1.0, 1.0, 1.5]
	var bad: Dictionary = ControlLabelLayout.parse(JSON.stringify(data))
	return "" if str(bad.get("error", "")).contains("text_color") else "a channel over 1 gave %s" % bad


func test_each_label_sits_on_a_plate_of_its_size() -> String:
	var layout: Dictionary = ControlLabelLayout.load_file()
	var set: ControlLabelSet = _label_set("right", layout)
	set.set_alpha(0.5)
	var message: String = ""
	for control: Variant in set.texts():
		var label: Label3D = set.label_for(str(control))
		var plate: ControlLabelBacking = set.backing_for(str(control))
		if plate == null:
			message = "%s has no plate" % control
			break
		if not plate.size().is_equal_approx(ControlLabelSet.text_size(label.text, label.pixel_size)):
			message = "%s plate is %s" % [control, plate.size()]
			break
		if not Color(label.modulate, 1.0).is_equal_approx(layout["text_color"]):
			message = "%s text is %s" % [control, label.modulate]
			break
		var material: StandardMaterial3D = (plate.mesh as QuadMesh).material as StandardMaterial3D
		if material.render_priority >= label.outline_render_priority \
				or not is_equal_approx(material.albedo_color.a, 0.5 * float(layout["backing_alpha"])):
			message = "%s plate priority %d, alpha %.2f" % [control, material.render_priority, material.albedo_color.a]
			break
	set.free()
	return message
