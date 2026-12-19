extends RefCounted

## The pieces of a canopy pillar meet without a sideways step (#2681, CMF-1,
## GFX-2): each is drawn tapered, as wide at its ends as the pieces it meets,
## its inner edge runs straight along the window's edge so the window is as
## large as its file says, it leaves no gap, and nothing else is tapered.

const FrameTests := preload("res://tests/test_cockpit_frame.gd")
## Most two edges may be apart where their pieces meet, metres.
const MAX_STEP_M: float = 0.0002
## Farthest the pillar's inner edge may lie from the window's edge, degrees.
const EDGE_SLACK_DEG: float = 0.02
const PILLARS: String = "Pillars"


## The point of piece `index`'s long edge on box side `x`, `z` (each -0.5 or
## 0.5) in the plane through the eye of normal `normal`.
static func _edge_at(frame: CockpitFrame, index: int, x: float, z: float, normal: Vector3) -> Vector3:
	var corners: Array[Vector3] = frame.instance_corners(PILLARS, index)
	# `CockpitGeometry.corners` counts x, then y, then z, low before high.
	var base: int = (4 if x > 0.0 else 0) + (1 if z > 0.0 else 0)
	var low: Vector3 = corners[base]
	var high: Vector3 = corners[base + 2]
	return low.lerp(high, normal.dot(low) / normal.dot(low - high))


## The largest step, metres, between neighbouring pieces' edges where they
## meet: in the plane halfway between their two leans, front and back edges.
static func _largest_step(frame: CockpitFrame) -> float:
	var pieces: Array[Transform3D] = frame.instance_transforms(PILLARS)
	var per_pillar: int = pieces.size() / 2
	var largest: float = 0.0
	for k: int in pieces.size() - 1:
		if k % per_pillar == per_pillar - 1:
			continue
		var normal: Vector3 = (pieces[k].basis.y.normalized() + pieces[k + 1].basis.y.normalized()).normalized()
		for x: float in [-0.5, 0.5]:
			for z: float in [-0.5, 0.5]:
				largest = maxf(largest, _edge_at(frame, k, x, z, normal).distance_to(
					_edge_at(frame, k + 1, x, z, normal)))
	return largest


## Criterion 1.
func test_pillar_pieces_meet_without_a_step() -> String:
	for number: int in [1, 2]:
		var frame: CockpitFrame = CockpitFrame.new(FrameTests.spec_for(number))
		var count: int = frame.instance_count(PILLARS)
		var step: float = _largest_step(frame) if count > 2 else INF
		frame.free()
		if step > MAX_STEP_M:
			return "preset %d: %d pieces, edges up to %.2f mm apart" % [number, count, step * 1000.0]
	return ""


## Criterion 2: the edge nearest the eye follows the window's edge from end to
## end, neither inside it nor leaving more of the shell bare; the far edge
## covers the pillar's whole band; neighbours overlap.
func test_pillars_follow_the_window_edge_and_leave_no_gap() -> String:
	for number: int in [1, 2]:
		var frame: CockpitFrame = CockpitFrame.new(FrameTests.spec_for(number))
		var message: String = _cover_message(frame)
		frame.free()
		if message != "":
			return "preset %d: %s" % [number, message]
	return ""


static func _cover_message(frame: CockpitFrame) -> String:
	var band: Vector2 = frame.pillar_band()
	var count: int = frame.instance_count(PILLARS)
	var top_before: float = -INF
	for k: int in count:
		var left: bool = k < count / 2
		var bottom: float = INF
		var top: float = -INF
		var corners: Array[Vector3] = frame.instance_corners(PILLARS, k)
		for index: int in corners.size():
			var seen: Vector2 = CockpitGeometry.yaw_pitch(corners[index])
			var out: float = absf(seen.x)
			var front: bool = index % 2 == 1
			var inner: bool = (index < 4) != left
			if not front:
				continue
			bottom = minf(bottom, seen.y)
			top = maxf(top, seen.y)
			if inner and (out < band.x or out > band.x + EDGE_SLACK_DEG):
				return "piece %d's inner edge is at %.3f degrees, the window's at %.3f" % [k, out, band.x]
			if not inner and out < band.y:
				return "piece %d ends at %.3f degrees, short of %.3f" % [k, out, band.y]
		if k % (count / 2) > 0 and bottom >= top_before:
			return "a gap opens below piece %d" % k
		top_before = top
	return ""


## Criteria 2 and 4: the ledge and rim, the only ribs of preset 3, stay plain
## boxes, and each part is still one draw of the same box.
func test_only_pillars_are_tapered() -> String:
	for number: int in range(1, 5):
		var frame: CockpitFrame = CockpitFrame.new(FrameTests.spec_for(number))
		var message: String = ""
		for part_name: String in CockpitFrame.PARTS:
			for joins: Color in frame.instance_joins(part_name):
				if part_name != PILLARS and (joins.b != 0.0 or joins.a != 0.0):
					message = "%s is tapered" % part_name
		if number > 2 and frame.part(PILLARS) != null:
			message = "has pillars"
		elif number <= 2 and not frame.part(PILLARS).multimesh.mesh is BoxMesh:
			message = "its pillars are not drawn from one box"
		frame.free()
		if message != "":
			return "preset %d: %s" % [number, message]
	return ""


## A box at the horizon is not tapered; above it the high end is the narrow
## one, below it the low end, alike on both sides.
func test_the_taper_narrows_toward_the_poles() -> String:
	var tapers: Array[float] = []
	for middle: float in [0.0, 40.0, -40.0]:
		for side: float in [-1.0, 1.0]:
			tapers.append(CockpitGeometry.taper(CockpitGeometry.pillar_piece(side * 40.0, side * 50.0,
				Vector2(middle - 5.0, middle + 5.0), 0.44, 0.03, 1.05)).x)
	for pair: int in 3:
		if not is_equal_approx(tapers[pair * 2] + 1.0, tapers[pair * 2 + 1] + 1.0):
			return "the two sides taper by %s" % [tapers]
	if absf(tapers[0]) > 1e-5 or tapers[2] > -0.1 or tapers[4] < 0.1:
		return "tapers at 0, 40 and -40 degrees are %s" % [tapers]
	return ""


## The shader draws what `CockpitGeometry.tapered` says, and tells a tapered
## face's pattern and bare edges to follow it.
func test_the_shader_draws_the_taper() -> String:
	var shader: String = FileAccess.get_file_as_string(CockpitMaterials.SURFACE_SHADER)
	for line: String in [
		"float taper = joined_ends ? mix(INSTANCE_CUSTOM.w, INSTANCE_CUSTOM.z, VERTEX.z + 0.5) : 0.0;",
		"float spread = 1.0 + taper * VERTEX.y;",
		"VERTEX.x *= spread;",
		"uv.x = (face_uv.x - 0.5) / spread + 0.5;",
		"vec2 to_edge = min(uv, 1.0 - uv) * size;",
	]:
		if not shader.contains(line):
			return "the surface shader no longer has \"%s\"" % line
	return ""


## Where a pillar runs up behind the rim, the rim's whole front lies nearer the
## eye: at one distance the two faces cut through each other in a wedge.
func test_the_rim_passes_in_front_of_the_pillars() -> String:
	for number: int in [1, 2]:
		var frame: CockpitFrame = CockpitFrame.new(FrameTests.spec_for(number))
		var rim: float = 0.0
		for index: int in frame.instance_count("Rim"):
			var corners: Array[Vector3] = frame.instance_corners("Rim", index)
			for at: int in range(1, corners.size(), 2):  # Every other corner is in front.
				rim = maxf(rim, corners[at].length())
		var pillars: float = frame.spec.pillar_distance_m
		frame.free()
		if rim >= pillars:
			return "preset %d: the rim's front reaches %.4f m, the pillars' starts at %.4f" % [number, rim, pillars]
	return ""
