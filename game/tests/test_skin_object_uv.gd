extends RefCounted

## `SkinObjectUV` and the robot shader (#1984, part 3a of #1945; SKN-1,
## proposed SKN-6, GFX-2): seen from outside, a pack's picture lies the right
## way up and unmirrored on an object's front, back and sides, and on its top
## its top points to the object's forward. The test picture's arrow and F are
## laid on a drone's own body and read as they are drawn; the shader uses the
## same rule, in metres of the robot's own frame.

const STEP_M: float = 0.05
const SHADER: String = "res://view/robot_skin.gdshader"
const LOOK_FILE: String = "res://view/robot_look.json"
## Viewer-facing sides of an object, by the outward normal each is seen along.
const SIDES: Dictionary = {
	"front": Vector3(0.0, 0.0, -1.0), "back": Vector3(0.0, 0.0, 1.0),
	"left": Vector3(-1.0, 0.0, 0.0), "right": Vector3(1.0, 0.0, 0.0),
}


## The viewer's basis looking at the side whose outward normal is `normal`,
## from outside: up is the object's up on a side, its forward on top and bottom.
## The forward is the robot's own (`RobotSkin.FACE_AXIS`), not the rule's, so a
## rule that turned the top's picture would show.
func _viewer(normal: Vector3) -> Basis:
	var up_hint: Vector3 = RobotSkin.FACE_AXIS if absf(normal.y) > 0.5 else Vector3.UP
	return Basis.looking_at(-normal, up_hint)


## "" when, at point `at` on a face of outward normal `normal`, a step to the
## viewer's right grows u, does not move v, and a step up shrinks v.
func _reads_right(at: Vector3, normal: Vector3, eye: Basis, what: String) -> String:
	var here: Vector2 = SkinObjectUV.uv(at, normal)
	var to_right: Vector2 = SkinObjectUV.uv(at + eye.x * STEP_M, normal)
	var above: Vector2 = SkinObjectUV.uv(at + eye.y * STEP_M, normal)
	if not to_right.x > here.x + STEP_M * 0.5:
		return "%s: a point to the viewer's right has u %.3f, not more than %.3f (mirrored)" % [what, to_right.x, here.x]
	if not absf(to_right.y - here.y) < 0.001:
		return "%s: a point to the viewer's right moves v from %.3f to %.3f (turned)" % [what, here.y, to_right.y]
	if not above.y < here.y - STEP_M * 0.5:
		return "%s: a point above has v %.3f, not less than %.3f (upside down)" % [what, above.y, here.y]
	return ""


## All six sides of an object, each seen from outside: sides with the object's
## up up, the top and the bottom with the picture's top to its forward.
func test_each_side_reads_right_from_outside() -> String:
	var all: Dictionary = SIDES.duplicate()
	all["top"] = Vector3.UP
	all["bottom"] = Vector3.DOWN
	for what: String in all:
		var normal: Vector3 = all[what]
		var problem: String = _reads_right(normal * 0.3, normal, _viewer(normal), what)
		if problem != "":
			return problem
	return ""


## Seen from above, the picture's top points where the object faces.
func test_on_top_the_picture_points_forward() -> String:
	var here: Vector2 = SkinObjectUV.uv(Vector3(0.0, 0.5, 0.0), Vector3.UP)
	var ahead: Vector2 = SkinObjectUV.uv(Vector3(0.0, 0.5, 0.0) + SkinObjectUV.FLAT_UP * STEP_M, Vector3.UP)
	if not SkinObjectUV.FLAT_UP.is_equal_approx(RobotSkin.FACE_AXIS):
		return "the top's up %s is not the robot's forward %s" % [SkinObjectUV.FLAT_UP, RobotSkin.FACE_AXIS]
	return "" if ahead.y < here.y - STEP_M * 0.5 and is_equal_approx(ahead.x, here.x) \
			else "a step forward on top moves (u, v) from %s to %s, not up the picture" % [here, ahead]


## The drone's body as drawn: its merged mesh in metres, and the test picture
## sampled where a viewer outside each side sees it. On the front, back and
## sides the arrow is on the left pointing up and the F on the right; on top
## the arrow points to the drone's forward.
func test_the_test_picture_reads_right_on_a_drone() -> String:
	var look: Dictionary = RobotLook.parse(FileAccess.get_file_as_string(LOOK_FILE))
	if look.has("error"):
		return "look file rejected: %s" % look["error"]
	var drone: Dictionary = look["robots"]["drone"]
	var def: RobotDef = RobotDef.parse_json(FileAccess.get_file_as_string("res://data/robots/drone.json"))
	var size: float = def.radius * float(drone["scale"])
	var mesh: ArrayMesh = RobotPartsMesh.build(drone, RobotMeshes.build_mesh)
	var arrays: Array = mesh.surface_get_arrays(RobotPartsMesh.roles(drone).find(RobotPartsMesh.BODY))
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var tile: float = float(Skins.slot_list()["targets"][Skins.ROBOTS_TARGET]["tile_m"])
	var picture: Image = SkinTestImage.image()
	var all: Dictionary = SIDES.duplicate()
	all["top"] = Vector3.UP
	for what: String in all:
		var facing: Vector3 = all[what]
		var best: int = 0
		for index: int in normals.size():
			if normals[index].normalized().dot(facing) > normals[best].normalized().dot(facing):
				best = index
		var normal: Vector3 = normals[best].normalized()
		if normal.dot(facing) < 0.9:
			return "%s: the drone's body has no point facing %s (best %s)" % [what, facing, normal]
		var problem: String = _seen_reads_right(picture, points[best] * size, normal, _viewer(facing), tile, what)
		if problem != "":
			return problem
	return ""


## "" when the picture a viewer with basis `eye` sees around `at` (metres, on a
## face of outward normal `normal`) is the test picture as drawn: one tile
## seen square, its pixel (x, y) at x to the viewer's right and y down.
func _seen_reads_right(picture: Image, at: Vector3, normal: Vector3, eye: Basis, tile: float, what: String) -> String:
	var origin: Vector2 = SkinObjectUV.uv(at, normal)
	var checks: Dictionary = {
		Vector2i(128, 70): SkinTestImage.ARROW, Vector2i(60, 70): SkinTestImage.GROUND,
		Vector2i(60, 190): SkinTestImage.ARROW, Vector2i(128, 420): SkinTestImage.ARROW,
		Vector2i(440, 100): SkinTestImage.LETTER, Vector2i(440, 420): SkinTestImage.GROUND,
		Vector2i(320, 420): SkinTestImage.LETTER, Vector2i(256, 256): SkinTestImage.GROUND,
	}
	var px: float = float(picture.get_width())
	for seen: Vector2i in checks:
		var point: Vector3 = at + eye.x * (seen.x / px * tile) - eye.y * (seen.y / px * tile)
		var on: Vector2 = (SkinObjectUV.uv(point, normal) - origin) / tile * px
		var colour: Color = picture.get_pixel(posmod(roundi(on.x), int(px)), posmod(roundi(on.y), int(px)))
		var wanted: Color = checks[seen]
		if absf(colour.r - wanted.r) + absf(colour.g - wanted.g) + absf(colour.b - wanted.b) > 0.02:
			return "%s: the viewer sees %s at %s of the picture, expected %s (the arrow or F lies wrong)" % [
					what, colour, seen, wanted]
	return ""


## The robot shader lays the pack by the same rule, in metres of the robot's
## own frame, and the rule's lines are the ones `SkinObjectUV` follows.
func test_the_robot_shader_uses_the_object_rule() -> String:
	var shader: String = FileAccess.get_file_as_string(SHADER)
	var rule: String = FileAccess.get_file_as_string(SkinObjectUV.SHADER_INCLUDE)
	if not shader.contains("#include \"%s\"" % SkinObjectUV.SHADER_INCLUDE):
		return "the robot shader does not include %s" % SkinObjectUV.SHADER_INCLUDE
	for line: String in ["skin_object_uv(object_metres, outward) / skin_tile",
			"object_metres = robot_position * length(MODEL_MATRIX[0].xyz);", "object_normal = NORMAL;"]:
		if not shader.contains(line):
			return "the robot shader lacks \"%s\"" % line
	for line: String in ["up = vec3(0.0, 0.0, -1.0);", "up = vec3(0.0, 1.0, 0.0);",
			"right = cross(up, face);", "return vec2(dot(p, right), -dot(p, up));"]:
		if not rule.contains(line):
			return "%s lacks \"%s\", which SkinObjectUV follows" % [SkinObjectUV.SHADER_INCLUDE, line]
	return ""


## The shader's metres hold: a robot node's scale is its drawn size on every
## axis, leaning or not, so `length(MODEL_MATRIX[0].xyz)` is that size.
func test_a_robot_node_is_scaled_alike_on_every_axis() -> String:
	var view: RobotView = RobotView.new()
	var def: RobotDef = RobotDef.parse_json(FileAccess.get_file_as_string("res://data/robots/drone.json"))
	var robot: RobotState = RobotState.new(def, Vector3.ZERO, Basis.IDENTITY)
	robot.velocity = Vector3(6.0, 1.0, -3.0)
	var still: RobotState = RobotState.new(def, Vector3.ZERO, Basis.IDENTITY)
	var robots: Array[RobotState] = [robot]
	var before: Array[RobotState] = [still]
	view.show_robots(before, robots, 1.0)
	var basis: Basis = view.node(0).transform.basis
	var size: float = def.radius * float(view.look_for(def.id)["scale"])
	view.free()
	for axis: int in 3:
		if not is_equal_approx(basis[axis].length(), size):
			return "axis %d of the drawn drone is %.4f long, its drawn size is %.4f" % [axis, basis[axis].length(), size]
	return ""
