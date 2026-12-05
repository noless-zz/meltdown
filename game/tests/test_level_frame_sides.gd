extends RefCounted

## The sides of the frame bands (#1849, GFX-2, ARC-1): looking down into a
## gate, the owner saw through the lip into the next room. A band is a short
## box sunk behind its opening; every side of it that borders open space has
## a quad facing that space, including the side along the edge of the opening
## where the space behind is wider than the opening. Worked out here from the
## front and back quads alone, without `LevelFrameSides`.

const SeedSweep := preload("res://tests/seed_sweep.gd")

const LEVEL_FILE: String = "res://data/levels/g2_level.json"
## The seeds the other level frame tests (`test_level_frames.gd`) generate.
const SEEDS: Array[int] = [1, 2, 3, 12345]
const DEPTH: float = 0.6
const WIDTH: float = 0.3
const EPSILON: float = 1e-3
const PROBE: float = 2e-3
const SAMPLES: Array[float] = [0.2, 0.5, 0.8]


## A 10 m room, a 4 m tunnel through its x = 0 wall, and a second room whose
## near wall is `gap` metres behind the first room's wall: within the frame's
## depth when `gap` is under `DEPTH`.
func _rooms_with_gap(gap: float) -> BoxUnion:
	var boxes: Array[BoxBounds] = [BoxBounds.new(Vector3.ZERO, Vector3(10, 8, 10)),
		BoxBounds.new(Vector3(-2, 2, 3), Vector3(1, 6, 7)),
		BoxBounds.new(Vector3(-10, 0, 0), Vector3(-gap, 8, 10))]
	return BoxUnion.new(boxes)


func _levels() -> Array[BoxUnion]:
	var unions: Array[BoxUnion] = []
	unions.append(LevelDef.parse_json(FileAccess.get_file_as_string(LEVEL_FILE)).union)
	var modules: Array[ModuleDef] = SeedSweep.load_modules()
	for level_seed: int in SEEDS:
		unions.append(MineGenerator.generate(level_seed, modules, SeedSweep.MODULE_COUNT).union)
	return unions


func _plane(quad: Dictionary) -> float:
	return (quad["min"] as Vector3)[int(quad["axis"])]


func _facing(quad: Dictionary) -> float:
	return (quad["normal"] as Vector3)[int(quad["axis"])]


## The quad lies in a face of its own box and faces into the box: a band's front.
func _is_front(union: BoxUnion, quad: Dictionary) -> bool:
	var box: BoxBounds = union.boxes[int(quad["box"])]
	var axis: int = quad["axis"]
	var face: float = box.min_corner[axis] if _facing(quad) > 0.0 else box.max_corner[axis]
	return absf(_plane(quad) - face) < EPSILON


## `point` on the quad's plane lies within the quad, edges included.
func _within(quad: Dictionary, point: Vector3) -> bool:
	var axis: int = quad["axis"]
	for component: int in 3:
		if component == axis:
			continue
		if point[component] < (quad["min"] as Vector3)[component] - EPSILON \
				or point[component] > (quad["max"] as Vector3)[component] + EPSILON:
			return false
	return true


func _open(union: BoxUnion, point: Vector3) -> bool:
	for box: BoxBounds in union.boxes:
		if point.x > box.min_corner.x and point.x < box.max_corner.x and point.y > box.min_corner.y \
				and point.y < box.max_corner.y and point.z > box.min_corner.z and point.z < box.max_corner.z:
			return true
	return false


## The first open side of any band of `union`, described, or "" when every
## side that borders open space has a quad facing that space.
func _open_side(union: BoxUnion) -> String:
	var frames: Array[Dictionary] = LevelFrames.quads(union, DEPTH, WIDTH)
	var fronts: Array[Dictionary] = []
	for quad: Dictionary in frames:
		if _is_front(union, quad):
			fronts.append(quad)
	for front: Dictionary in fronts:
		var axis: int = front["axis"]
		var facing: float = _facing(front)
		var centre: Vector3 = ((front["min"] as Vector3) + (front["max"] as Vector3)) * 0.5
		var depth: float = -1.0
		for quad: Dictionary in frames:
			var behind: float = (_plane(front) - _plane(quad)) * facing
			if quad["box"] == front["box"] and int(quad["axis"]) == axis and _facing(quad) == -facing \
					and behind > EPSILON and behind < DEPTH + EPSILON and _within(quad, centre):
				depth = behind
		if depth <= 0.0:
			return "the band at %s has no back" % centre
		for across: int in [(axis + 1) % 3, (axis + 2) % 3]:
			var length: int = 3 - axis - across
			for direction: float in [-1.0, 1.0]:
				var at: float = (front["max"] as Vector3)[across] if direction > 0.0 else (front["min"] as Vector3)[across]
				for along_share: float in SAMPLES:
					for depth_share: float in SAMPLES:
						var point: Vector3 = Vector3.ZERO
						point[across] = at
						point[length] = lerpf((front["min"] as Vector3)[length], (front["max"] as Vector3)[length], along_share)
						point[axis] = _plane(front) - facing * depth * depth_share
						var message: String = _side_fault(union, frames, fronts, front, point, across, direction)
						if message != "":
							return message
	return ""


## The fault at `point` on a band's side facing `direction` on `across`, or "".
func _side_fault(union: BoxUnion, frames: Array[Dictionary], fronts: Array[Dictionary], front: Dictionary,
		point: Vector3, across: int, direction: float) -> String:
	var beyond: Vector3 = point
	beyond[across] += direction * PROBE
	var on_face: Vector3 = beyond
	on_face[int(front["axis"])] = _plane(front)
	for other: Dictionary in fronts:
		if other["box"] == front["box"] and other["axis"] == front["axis"] and _facing(other) == _facing(front) \
				and absf(_plane(other) - _plane(front)) < EPSILON and other != front and _within(other, on_face):
			return ""
	if not _open(union, beyond):
		return ""
	for quad: Dictionary in frames:
		if int(quad["axis"]) == across and _facing(quad) == direction and absf(_plane(quad) - point[across]) < EPSILON \
				and _within(quad, point):
			return ""
	return "box %d: the band side at %s facing %s on axis %d borders open space and has no face" % [
		front["box"], point, direction, across]


func test_a_room_behind_within_the_frame_depth_closes_the_lip_outside() -> String:
	var frames: Array[Dictionary] = LevelFrames.quads(_rooms_with_gap(0.3), DEPTH, WIDTH)
	var outer: float = 0.0
	var reveals: float = 0.0
	for quad: Dictionary in frames:
		if quad["box"] != 0 or quad["axis"] == 0:
			continue
		var centre: Vector3 = ((quad["min"] as Vector3) + (quad["max"] as Vector3)) * 0.5
		# The doorway's middle is y 4, z 5: a reveal faces it, an outer side faces away.
		if (Vector3(centre.x, 4.0, 5.0) - centre).dot(quad["normal"]) > 0.0:
			reveals += LevelFaces.area(quad)
			continue
		outer += LevelFaces.area(quad)
		if (quad["min"] as Vector3).x < -DEPTH - EPSILON or (quad["max"] as Vector3).x > -0.3 + EPSILON:
			return "the outer side at %s reaches past the second room's part of the depth" % centre
	# Four reveals the depth of the frame, along the 3.4 m clear opening.
	if absf(reveals - 4.0 * DEPTH * 3.4) > EPSILON:
		return "reveals %s m², expected %s" % [reveals, 4.0 * DEPTH * 3.4]
	# Four outer sides 4 m long, over the 0.3 m of depth inside the second room.
	if absf(outer - 4.0 * 4.0 * 0.3) > EPSILON:
		return "outer sides %s m², expected %s" % [outer, 4.0 * 4.0 * 0.3]
	return _open_side(_rooms_with_gap(0.3))


func test_a_plain_doorway_gets_no_outer_side_inside_the_tunnel_wall() -> String:
	# The second room starts past the frame's depth: the tunnel's wall covers the band.
	for quad: Dictionary in LevelFrames.quads(_rooms_with_gap(1.0), DEPTH, WIDTH):
		if quad["box"] != 0 or quad["axis"] == 0:
			continue
		var centre: Vector3 = ((quad["min"] as Vector3) + (quad["max"] as Vector3)) * 0.5
		if (Vector3(centre.x, 4.0, 5.0) - centre).dot(quad["normal"]) <= 0.0:
			return "an outer side at %s was drawn into the tunnel's wall" % centre
	return _open_side(_rooms_with_gap(1.0))


func test_the_open_side_check_finds_a_missing_side() -> String:
	# Without its outer sides the band of the first room is open: the check must say so.
	var union: BoxUnion = _rooms_with_gap(0.3)
	var frames: Array[Dictionary] = LevelFrames.quads(union, DEPTH, WIDTH)
	var fronts: Array[Dictionary] = []
	var kept: Array[Dictionary] = []
	for quad: Dictionary in frames:
		if _is_front(union, quad):
			fronts.append(quad)
		var centre: Vector3 = ((quad["min"] as Vector3) + (quad["max"] as Vector3)) * 0.5
		if quad["axis"] == 0 or (Vector3(centre.x, 4.0, 5.0) - centre).dot(quad["normal"]) > 0.0:
			kept.append(quad)
	var point: Vector3 = Vector3(-0.45, 2.0, 5.0)
	var front: Dictionary = {}
	for quad: Dictionary in fronts:
		if quad["box"] == 0 and _within(quad, Vector3(0.0, 2.1, 5.0)):
			front = quad
	if front.is_empty():
		return "no front of the first room's band at the sill"
	var fault: String = _side_fault(union, kept, fronts, front, point, 1, -1.0)
	return "" if fault != "" else "a band without its outer side passed the check"


func test_no_band_in_the_shipped_levels_has_an_open_side() -> String:
	for union: BoxUnion in _levels():
		var fault: String = _open_side(union)
		if fault != "":
			return fault
	return ""
