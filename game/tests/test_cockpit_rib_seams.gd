extends RefCounted

## The cockpit's bare edges run unbroken along a rib (#2660, CMF-1, GFX-2,
## SKN-2): in every cockpit file the face where two pieces of the ledge, a
## pillar or the rim meet is a seam and has no edge, the rib's own sides and
## two ends keep theirs, the built parts pass that on without one more part,
## and the surface shader draws no panel line across the bare metal.

const FrameTests := preload("res://tests/test_cockpit_frame.gd")
## Ribs each part is built as.
const RIBS: Dictionary[String, int] = {"Ledge": 1, "Pillars": 2, "Rim": 1}
## Farthest apart the middles of two faces that meet may lie, metres: the
## pieces overlap and lean 10 degrees to each other, on a part 3 cm deep.
const MEET_M: float = 0.012


## The end face of a piece of `part_name` on side `side` (-1 low, 1 high).
static func _end(part_name: String, side: float) -> Vector3:
	return Vector3(0.0, side, 0.0) if part_name == "Pillars" else Vector3(side, 0.0, 0.0)


static func _face_axis(part_name: String, normal: Vector3, joined: Color) -> Vector2:
	return CockpitMaterials.face_edge_axis(CockpitMaterials.EDGE_AXES[part_name], normal, joined)


## Empty when every seam of `part_name` is plain and every real edge bare.
static func _rib_message(frame: CockpitFrame, part_name: String) -> String:
	var pieces: Array[Transform3D] = frame.instance_transforms(part_name)
	var joins: Array[Color] = frame.instance_joins(part_name)
	if joins.size() != pieces.size():
		return "%d pieces, %d told of their seams" % [pieces.size(), joins.size()]
	var per_rib: int = pieces.size() / RIBS[part_name]
	for k: int in pieces.size():
		var first: bool = k % per_rib == 0
		var last: bool = k % per_rib == per_rib - 1
		var low: Vector2 = _face_axis(part_name, _end(part_name, -1.0), joins[k])
		var high: Vector2 = _face_axis(part_name, _end(part_name, 1.0), joins[k])
		if (low != Vector2.ZERO) != first or (high != Vector2.ZERO) != last:
			return "piece %d of %d marks its ends %s and %s" % [k % per_rib, per_rib, low, high]
		# The faces along the rib: toward the eye, away, and its two sides.
		for end: Vector3 in [Vector3.BACK, Vector3.FORWARD, _end(part_name, 1.0).cross(Vector3.BACK),
				_end(part_name, -1.0).cross(Vector3.BACK)]:
			if _face_axis(part_name, end, joins[k]) != CockpitMaterials.EDGE_AXES[part_name]:
				return "piece %d lost the bare edge of its face %s" % [k, end]
		if not last:
			# The two faces called a seam really are the ones that meet.
			var here: Vector3 = pieces[k] * (_end(part_name, 1.0) * 0.5)
			var next: Vector3 = pieces[k + 1] * (_end(part_name, -1.0) * 0.5)
			if here.distance_to(next) > MEET_M:
				return "pieces %d and %d are %.3f m apart at their seam" % [k, k + 1, here.distance_to(next)]
	return ""


## Criterion 2, over all four cockpit files.
func test_a_face_two_pieces_share_is_not_an_edge() -> String:
	for number: int in range(1, 5):
		var spec: CockpitSpec = FrameTests.spec_for(number)
		if spec.error != "":
			return "preset %d: %s" % [number, spec.error]
		var frame: CockpitFrame = CockpitFrame.new(spec)
		var problem: String = ""
		for part_name: String in RIBS:
			if problem == "" and frame.part(part_name) != null:
				problem = _rib_message(frame, part_name)
				if problem != "":
					problem = "preset %d %s: %s" % [number, part_name, problem]
		frame.free()
		if problem != "":
			return problem
	return ""


## A rib of one piece has two real ends; two ribs do not join each other.
func test_the_ends_of_a_rib_are_real_edges() -> String:
	if CockpitFrame.rib_joins(1, 1) != [Color(0.0, 0.0, 0.0)]:
		return "a single piece has a seam: %s" % [CockpitFrame.rib_joins(1, 1)]
	var two: Array[Color] = CockpitFrame.rib_joins(4, 2)
	if two != [Color(0.0, 1.0, 0.0), Color(1.0, 0.0, 0.0), Color(0.0, 1.0, 0.0), Color(1.0, 0.0, 0.0)]:
		return "two pillars of two pieces join as %s" % [two]
	return "" if CockpitFrame.rib_joins(0, 1).is_empty() else "no pieces gave seams"


## The seams reach the renderer with each piece, in the part it already had:
## the shell and dash, whose custom data is their lamps, read none.
func test_only_the_ribs_carry_their_seams() -> String:
	var frame: CockpitFrame = CockpitFrame.new(FrameTests.spec_for(1))
	var problem: String = ""
	for part_name: String in CockpitFrame.PARTS:
		var node: MultiMeshInstance3D = frame.part(part_name)
		var rib: bool = RIBS.has(part_name)
		if part_name == "Glass" or problem != "":
			continue
		if bool((node.material_override as ShaderMaterial).get_shader_parameter("joined_ends")) != rib:
			problem = "%s: joined_ends is not %s" % [part_name, rib]
		elif rib and not node.multimesh.use_custom_data:
			problem = "%s has no custom data to carry its seams" % part_name
		elif not rib and not frame.instance_joins(part_name).is_empty():
			problem = "%s is no rib but has seams" % part_name
	frame.free()
	return problem


## The shader takes the same faces as `face_edge_axis`, uses them for the bare
## band and the highlight alike, and keeps only the lines along the bare metal.
func test_the_shader_draws_the_bare_metal_unbroken() -> String:
	var shader: String = FileAccess.get_file_as_string(CockpitMaterials.SURFACE_SHADER)
	for line: String in [
		"float end = edge_axis.y > 0.5 ? NORMAL.x : NORMAL.y;",
		"(end < -0.5 && INSTANCE_CUSTOM.x > 0.5) || (end > 0.5 && INSTANCE_CUSTOM.y > 0.5)",
		"if (plating_edge > 0.0 && face_edge_axis != vec2(0.0))",
		"mix(far_away, from_edge.x, face_edge_axis.x)",
		"vec2 d_along = mix(vec2(1e3), d, face_edge_axis);",
		"rise = mix(rise, vec2(dFdx(bare_height), dFdy(bare_height)), bare_band);",
	]:
		if not shader.contains(line):
			return "the surface shader no longer has \"%s\"" % line
	return ""
