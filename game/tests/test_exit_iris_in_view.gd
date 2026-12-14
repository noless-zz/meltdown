extends RefCounted

## Every blade of the exit iris is drawn (#2230, RUN-3, GFX-1, GFX-3): on
## several generated levels, shut, half open and open, every corner of every
## blade lies inside the level's boxes, in front of the wall the iris is set
## into, and in a box the per-room visibility (`LevelVisibility`, #1364) draws
## from the launch point and from 30 m in front of the iris, looking at it.
## Before #2230 half the blades were stacked behind the wall face, in the rock.

const SEEDS: Array[int] = [43, 29, 57, 101]
## How far in front of the iris the far eye stands, metres; nearer where the
## level ends before that.
const FAR_M: float = 30.0


func test_every_blade_is_drawn_on_generated_levels() -> String:
	for level_seed: int in SEEDS:
		var level: LevelDef = SeedLevel.load_level(level_seed)
		if level == null or level.union == null:
			return "seed %d gave no generated level" % level_seed
		var problem: String = _drawn(level)
		if problem != "":
			return "seed %d: %s" % [level_seed, problem]
	return ""


func _drawn(level: LevelDef) -> String:
	var at: Vector3 = ExitIrisPoint.of_level(level)
	var facing: Basis = RobotSpawn.facing_basis(level.start_facing_mm)
	var into_room: Vector3 = -facing.z
	var visibility: LevelVisibility = LevelVisibility.new(level.union)
	var eyes: Dictionary[String, Vector3] = {"the launch point": level.start_position(),
		"%.0f m in front" % FAR_M: _far_eye(visibility, at, into_room)}
	var iris: ExitIris = ExitIris.new()
	iris.place(at, facing)
	var faces: PackedVector3Array = iris.blades.multimesh.mesh.get_faces()
	var problem: String = ""
	for openness: float in [0.0, 0.5, 1.0]:
		iris.show_openness(openness)
		for eye_name: String in eyes:
			var eye: Vector3 = eyes[eye_name]
			var seen: Array[bool] = visibility.visible(eye, Basis.looking_at(at - eye, _up(at - eye)))
			problem = _blades_seen(iris, faces, visibility, seen, into_room)
			if problem != "":
				problem = "%.1f open, from %s: %s" % [openness, eye_name, problem]
				break
		if problem != "":
			break
	iris.free()
	return problem


## Why some blade corner of `iris` is not drawn, or "".
func _blades_seen(iris: ExitIris, faces: PackedVector3Array, visibility: LevelVisibility, seen: Array[bool],
		into_room: Vector3) -> String:
	for index: int in iris.blades.multimesh.instance_count:
		var placed: Transform3D = iris.transform * iris.blade_transform(index, iris.blade_angle_deg)
		for vertex: Vector3 in faces:
			var point: Vector3 = placed * vertex
			if (point - iris.position).dot(into_room) <= 0.0:
				return "blade %d reaches behind the wall face at %s" % [index, point]
			var holders: Array[int] = visibility.boxes_at(point, 0.0)
			if holders.is_empty():
				return "blade %d reaches into the rock at %s" % [index, point]
			var drawn: bool = false
			for box: int in holders:
				drawn = drawn or seen[box]
			if not drawn:
				return "blade %d at %s is in box %s, which is not drawn" % [index, point, holders]
	return ""


## The point `FAR_M` in front of the iris, or the farthest along that line,
## in whole metres, still inside the level.
func _far_eye(visibility: LevelVisibility, at: Vector3, into_room: Vector3) -> Vector3:
	var distance: float = FAR_M
	while distance > 1.0 and visibility.boxes_at(at + into_room * distance, 0.0).is_empty():
		distance -= 1.0
	return at + into_room * distance


func _up(look: Vector3) -> Vector3:
	return Vector3.FORWARD if absf(look.normalized().dot(Vector3.UP)) > 0.999 else Vector3.UP
