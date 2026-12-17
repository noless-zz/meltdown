extends RefCounted

## Where the `wall_centres` check judges its pictures (#2238, LGT-1, GFX-1,
## GFX-2, DEV-6). On the headset the room step's measured area sat left of and
## above the headlight's spot, and the step judged the dark wall around the
## spot as the face's form under the lamp. The area must follow the projection
## and eye that drew the picture, the headlight area must be the spot, and the
## comfort vignette must stay out of the pictures without its node changing.

const SIZE: Vector2i = Vector2i(1152, 648)
const DISTANCE_M: float = 4.0
const DROP_M: float = 0.25
const ANGLE_DEG: float = 32.0
const SHARE: float = 0.3333


## A side wall in front of an eye at (0, 0, 4) looking down -Z, as the check poses it.
func _wall(width: float, height: float) -> Dictionary:
	return {"box": 0, "centre": Vector3.ZERO, "normal": Vector3(0.0, 0.0, 1.0), "along": Vector3.RIGHT,
		"width": width, "height": height, "depth": 30.0}


func _pose() -> Transform3D:
	return Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, DISTANCE_M)).looking_at(Vector3.ZERO, Vector3.UP)


func _flat() -> Dictionary:
	return {"projection": Projection.create_perspective(70.0, float(SIZE.x) / float(SIZE.y), 0.05, 100.0), "pose": _pose()}


func _centre(area: Rect2i) -> Vector2:
	return Vector2(area.position) + Vector2(area.size) * 0.5


func test_the_headlight_area_is_the_spot_inside_the_rooms_middle_third() -> String:
	var wall: Dictionary = _wall(21.0, 16.0)
	var spot: Dictionary = AcceptanceWallView.spot_part(wall, SHARE, DISTANCE_M, DROP_M, ANGLE_DEG)
	var half: float = DISTANCE_M * tan(deg_to_rad(ANGLE_DEG)) / sqrt(2.0)
	if not is_equal_approx(float(spot["right"]), half) or not is_equal_approx(float(spot["left"]), -half):
		return "the spot spans %s..%s m across, expected +-%.3f (the square inside a 32 degree cone at 4 m)" % [spot["left"], spot["right"], half]
	if not is_equal_approx(float(spot["low"]), -DROP_M - half) or not is_equal_approx(float(spot["high"]), -DROP_M + half):
		return "the spot spans %s..%s m up, expected centred %.2f m below the eye" % [spot["low"], spot["high"], DROP_M]
	var middle: Rect2i = AcceptanceWallView.rect(_flat(), wall, AcceptanceWallView.middle_part(wall, SHARE), SIZE)
	var lit: Rect2i = AcceptanceWallView.rect(_flat(), wall, spot, SIZE)
	if not middle.encloses(lit) or lit.get_area() * 2 > middle.get_area():
		return "the spot area %s should lie well inside the middle third %s" % [lit, middle]
	if absf(_centre(lit).x - SIZE.x * 0.5) > 1.0 or _centre(lit).y <= SIZE.y * 0.5:
		return "the spot area is centred at %s; the lamp below the eye puts it on the middle, a little low" % _centre(lit)
	return ""


func test_a_low_wall_clips_the_spot_to_its_middle_third() -> String:
	var wall: Dictionary = _wall(30.0, 4.0)
	var spot: Dictionary = AcceptanceWallView.spot_part(wall, SHARE, DISTANCE_M, DROP_M, ANGLE_DEG)
	var middle: Dictionary = AcceptanceWallView.middle_part(wall, SHARE)
	if not is_equal_approx(float(spot["low"]), float(middle["low"])) or not is_equal_approx(float(spot["high"]), float(middle["high"])):
		return "a 4 m wall's spot area spans %s..%s m up, expected its middle third %s..%s" % [spot["low"], spot["high"], middle["low"], middle["high"]]
	if float(spot["right"]) >= float(middle["right"]):
		return "a 30 m wall's spot area reaches %s m across, wider than the spot" % spot["right"]
	return ""


func test_the_area_follows_an_off_axis_eye_projection() -> String:
	var wall: Dictionary = _wall(21.0, 16.0)
	var spot: Dictionary = AcceptanceWallView.spot_part(wall, SHARE, DISTANCE_M, DROP_M, ANGLE_DEG)
	# A left eye's frustum: wider to the left and below than to the right and above.
	var eye: Projection = Projection.create_frustum(-0.06, 0.03, -0.05, 0.04, 0.05, 100.0)
	var lit: Rect2i = AcceptanceWallView.rect({"projection": eye, "pose": _pose()}, wall, spot, SIZE)
	var flat: Rect2i = AcceptanceWallView.rect(_flat(), wall, spot, SIZE)
	# Straight ahead lies a third of the half width right of the middle, a ninth above.
	var ahead: Vector2 = Vector2((1.0 + 1.0 / 3.0) * 0.5 * SIZE.x, (1.0 - 1.0 / 9.0) * 0.5 * SIZE.y)
	if not lit.has_point(Vector2i(ahead)):
		return "with the eye's projection the spot area %s misses straight ahead %s, where the spot is drawn" % [lit, ahead]
	if flat.has_point(Vector2i(ahead)) and _centre(flat).distance_to(_centre(lit)) < 50.0:
		return "the eye's projection moved the area only from %s to %s" % [flat, lit]
	return ""


func test_the_left_eye_sees_the_wall_right_of_the_head() -> String:
	var wall: Dictionary = _wall(21.0, 16.0)
	var spot: Dictionary = AcceptanceWallView.spot_part(wall, SHARE, DISTANCE_M, DROP_M, ANGLE_DEG)
	var head: Dictionary = _flat()
	var left_eye: Dictionary = AcceptanceWallView.eye_pose(head["pose"], Transform3D(Basis.IDENTITY, Vector3(-0.032, 0.0, 0.0)), head["projection"])
	var from_head: Rect2i = AcceptanceWallView.rect(head, wall, spot, SIZE)
	var from_eye: Rect2i = AcceptanceWallView.rect(left_eye, wall, spot, SIZE)
	if from_eye.position.x <= from_head.position.x:
		return "seen from the left eye the area starts at x %d, not right of the head's %d" % [from_eye.position.x, from_head.position.x]
	return ""


func test_the_vignette_is_hidden_for_the_draw_without_touching_its_node() -> String:
	var root: Node3D = Node3D.new()
	var camera: Camera3D = Camera3D.new()
	camera.name = "Camera"
	root.add_child(camera)
	var quad: Vignette = Vignette.new()
	quad.name = AcceptanceWallView.VIGNETTE_NODE
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = load("res://xr/vignette.gdshader")
	quad.material_override = material
	camera.add_child(quad)
	quad.set_strength(0.6)
	var found: Array[MeshInstance3D] = AcceptanceWallView.vignettes(root)
	var problem: String = ""
	if found.size() != 1 or found[0] != quad:
		problem = "found %d vignettes under the rig, expected its one quad" % found.size()
	else:
		AcceptanceWallView.hide_vignettes(found, true)
		AcceptanceWallView.hide_vignettes(found, false)
		if not quad.visible or not is_equal_approx(quad.get_strength(), 0.6):
			problem = "hiding the vignette for the draw changed its node: visible %s, strength %s" % [quad.visible, quad.get_strength()]
	root.free()
	return problem

