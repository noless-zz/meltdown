extends RefCounted

## Where the `exit` skin target lays its picture (#1989; SKN-6): the ring's
## mesh-space axes face the mine side of the sign, the test picture stands
## upright at the ring's top and meets itself round the ring, and reads right
## on each blade by `SkinObjectUV`. Kept apart from `test_skin_exit.gd` to hold
## both under the 300-line limit (issue #2116); it needs none of its helpers.

const ObjectUVTest := preload("res://tests/test_skin_object_uv.gd")
## A ring with a tube fat enough to carry the whole test picture over its
## face, so the picture can be read where the rule lays it.
const FAT_RADIUS: float = 2.0
const FAT_TUBE: float = 0.5


## The rule's mesh-space axes are the sign's: the ring's front faces the mine
## (the sign's -Z, the side the ship starts on, facing away from the wall),
## its top is the sign's up and its right is the right of a viewer in the mine.
func test_the_ring_rule_faces_the_mine_side_of_the_sign() -> String:
	var marker: ExitMarker = ExitMarker.new()
	var turn: Basis = marker.ring.basis
	var viewer: Basis = Basis.looking_at(Vector3.BACK, Vector3.UP)
	var problem: String = ""
	if not (turn * ExitSkin.RING_FRONT).is_equal_approx(Vector3.FORWARD):
		problem = "the rule's front is the sign's %s, not its mine side" % (turn * ExitSkin.RING_FRONT)
	elif not (turn * ExitSkin.RING_TOP).is_equal_approx(Vector3.UP):
		problem = "the rule's top is the sign's %s" % (turn * ExitSkin.RING_TOP)
	elif not (turn * ExitSkin.RING_RIGHT).is_equal_approx(viewer.x):
		problem = "the rule's right is the sign's %s, the viewer's %s" % [turn * ExitSkin.RING_RIGHT, viewer.x]
	marker.free()
	return problem


## The point on a ring's surface `along` metres round its centre line from the
## top to the viewer's right, and `down` metres over its tube from the face
## towards the inner edge, in the ring mesh's own space.
func _on_ring(along: float, down: float, radius: float, tube: float) -> Vector3:
	var turn: float = along / radius
	var outward: Vector3 = ExitSkin.RING_TOP * cos(turn) + ExitSkin.RING_RIGHT * sin(turn)
	var over: float = down / tube
	return outward * radius + (ExitSkin.RING_FRONT * cos(over) - outward * sin(over)) * tube


## The test picture laid round a ring by `ExitSkin.ring_uv`, read by a viewer
## in the mine looking at the ring's top: walking to their right along the
## ring and down over its face, they meet the arrow on the left pointing up and
## the F on the right, unmirrored. At the ring's bottom the picture stands on
## its head, and round the ring it meets itself without a seam.
func test_the_test_picture_stands_upright_at_the_top_of_the_ring() -> String:
	var tile: float = float(Skins.slot_list()["targets"][Skins.EXIT_TARGET]["tile_m"])
	var picture: Image = SkinTestImage.image()
	var px: float = float(picture.get_width())
	var checks: Dictionary = {
		Vector2i(128, 70): SkinTestImage.ARROW, Vector2i(60, 70): SkinTestImage.GROUND,
		Vector2i(60, 190): SkinTestImage.ARROW, Vector2i(128, 420): SkinTestImage.ARROW,
		Vector2i(440, 100): SkinTestImage.LETTER, Vector2i(440, 420): SkinTestImage.GROUND,
		Vector2i(320, 420): SkinTestImage.LETTER, Vector2i(256, 256): SkinTestImage.GROUND,
	}
	var origin: Vector2 = ExitSkin.ring_uv(_on_ring(0.0, 0.0, FAT_RADIUS, FAT_TUBE), FAT_RADIUS, FAT_TUBE, tile)
	for seen: Vector2i in checks:
		var point: Vector3 = _on_ring(seen.x / px * tile, seen.y / px * tile, FAT_RADIUS, FAT_TUBE)
		var on: Vector2 = (ExitSkin.ring_uv(point, FAT_RADIUS, FAT_TUBE, tile) - origin) * px
		var colour: Color = picture.get_pixel(posmod(roundi(on.x), int(px)), posmod(roundi(on.y), int(px)))
		var wanted: Color = checks[seen]
		if absf(colour.r - wanted.r) + absf(colour.g - wanted.g) + absf(colour.b - wanted.b) > 0.02:
			return "at the ring's top the viewer sees %s at %s of the picture, expected %s" % [colour, seen, wanted]
	# The real ring: a step right grows u alone, a step towards the outer edge
	# (up, at the top) shrinks v alone.
	var marker: ExitMarker = ExitMarker.new()
	var torus: TorusMesh = marker.ring.mesh as TorusMesh
	var radius: float = (torus.inner_radius + torus.outer_radius) / 2.0
	var tube: float = (torus.outer_radius - torus.inner_radius) / 2.0
	marker.free()
	var here: Vector2 = ExitSkin.ring_uv(_on_ring(0.0, 0.0, radius, tube), radius, tube, tile)
	var right: Vector2 = ExitSkin.ring_uv(_on_ring(0.02, 0.0, radius, tube), radius, tube, tile)
	var up: Vector2 = ExitSkin.ring_uv(_on_ring(0.0, -0.02, radius, tube), radius, tube, tile)
	if not (right.x > here.x and is_equal_approx(right.y, here.y) and up.y < here.y and is_equal_approx(up.x, here.x)):
		return "on the drawn ring, right moves (u, v) %s to %s and up to %s" % [here, right, up]
	var bottom: float = PI * radius
	var left_of: Vector2 = ExitSkin.ring_uv(_on_ring(bottom - 0.01, 0.0, radius, tube), radius, tube, tile)
	var right_of: Vector2 = ExitSkin.ring_uv(_on_ring(-bottom + 0.01, 0.0, radius, tube), radius, tube, tile)
	# The two points are 2 cm apart round the ring; past that, whole repeats.
	var gap: float = right_of.x - left_of.x
	if absf(gap - roundf(gap)) > 0.03 / tile:
		return "round the ring the picture jumps by %.3f repeats at the bottom" % gap
	var below: Vector2 = ExitSkin.ring_uv(_on_ring(bottom, 0.01, radius, tube), radius, tube, tile)
	var under: Vector2 = ExitSkin.ring_uv(_on_ring(bottom, 0.0, radius, tube), radius, tube, tile)
	if not below.y > under.y:
		return "at the ring's bottom a step to its inner edge (up) does not run down the picture"
	return ""


## On a blade's broad faces, seen from the mine side or from behind, the test
## picture reads as drawn by `SkinObjectUV` in the blade's own space, at the
## slot's size: a blade is drawn unscaled, so its mesh is in metres.
func test_the_test_picture_reads_right_on_a_blade() -> String:
	var iris: ExitIris = ExitIris.new()
	var checker: ObjectUVTest = ObjectUVTest.new()
	var tile: float = float(Skins.slot_list()["targets"][Skins.EXIT_TARGET]["tile_m"])
	var picture: Image = SkinTestImage.image()
	var problem: String = ""
	var thickness: float = float(iris.look["blade_thickness_m"])
	for index: int in iris.blades.multimesh.instance_count:
		var placed: Basis = iris.blades.multimesh.get_instance_transform(index).basis
		if problem == "" and not placed.get_scale().is_equal_approx(Vector3.ONE):
			problem = "blade %d is drawn scaled %s" % [index, placed.get_scale()]
	for facing: Vector3 in [Vector3.FORWARD, Vector3.BACK]:
		var at: Vector3 = facing * thickness / 2.0
		if problem == "":
			problem = checker._seen_reads_right(picture, at, facing, checker._viewer(facing), tile,
					"blade face %s" % facing)
	iris.free()
	return problem
