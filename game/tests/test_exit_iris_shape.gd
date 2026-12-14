extends RefCounted

## The exit iris's curved blades (#2230, RUN-3, GFX-1, ARC-4): no blade is a
## box; shut, the blades cover the ring's opening with no gap wider than the
## look's `closed_gap_m`; part open, they leave a round opening; and every
## blade stands in front of the wall the iris is set into, the cause of only
## half the iris being drawn before.

## Grid the shut iris is sampled on, metres.
const SAMPLE_M: float = 0.025
## Rays cast from the centre to measure how round the opening is.
const RAYS: int = 72
## The narrowest the opening may be against its widest, part open.
const MIN_ROUNDNESS: float = 0.9
const SLACK: float = 0.0001


func _iris() -> ExitIris:
	return ExitIris.new()


func test_no_blade_is_a_box() -> String:
	var iris: ExitIris = _iris()
	var mesh: Mesh = iris.blades.multimesh.mesh
	var problem: String = ""
	if mesh is BoxMesh or not mesh is ArrayMesh:
		problem = "the blades are drawn from a %s" % mesh.get_class()
	elif iris.outline.size() <= 4:
		problem = "a blade's outline has %d corners" % iris.outline.size()
	elif iris.blades.multimesh.instance_count != int(iris.look["blade_count"]):
		problem = "%d blades drawn, not the look's %d" % [iris.blades.multimesh.instance_count, iris.look["blade_count"]]
	else:
		# The leading edge bends: its middle stands off the chord from pin to tip.
		var tip: Vector2 = iris.outline[int(iris.look["blade_segments"]) + 1]
		var middle: Vector2 = iris.outline[(int(iris.look["blade_segments"]) + 1) / 2]
		var bend: float = absf(tip.normalized().cross(middle))
		if bend < 0.05:
			problem = "the leading edge bends only %.3f m off straight" % bend
	iris.free()
	return problem


func test_shut_the_blades_cover_the_opening() -> String:
	var iris: ExitIris = _iris()
	var problem: String = _covered(iris)
	iris.free()
	return problem


func _covered(iris: ExitIris) -> String:
	var shut: float = float(iris.look["closed_deg"])
	var cue: Dictionary = EscapeCueLook.shared()
	# The opening is what the ring's tube leaves clear.
	var opening: float = float(cue["exit_ring_radius_m"]) - float(cue["exit_ring_thickness_m"]) / 2.0
	var outlines: Array[PackedVector2Array] = []
	for index: int in iris.blades.multimesh.instance_count:
		outlines.append(iris.blade_outline(index, shut))
	var widest: float = 0.0
	var at: Vector2 = Vector2.ZERO
	var steps: int = ceili(opening / SAMPLE_M)
	for i: int in range(-steps, steps + 1):
		for j: int in range(-steps, steps + 1):
			var point: Vector2 = Vector2(float(i), float(j)) * SAMPLE_M
			if point.length() > opening:
				continue
			var gap: float = _gap(outlines, point)
			if gap > widest:
				widest = gap
				at = point
	if widest > float(iris.look["closed_gap_m"]):
		return "shut, a gap %.3f m wide at %s, more than %.3f m" % [widest, at, iris.look["closed_gap_m"]]
	return ""


## 0 where a blade covers `point`, else how far it is from the nearest blade.
func _gap(outlines: Array[PackedVector2Array], point: Vector2) -> float:
	var nearest: float = INF
	for outline: PackedVector2Array in outlines:
		if Geometry2D.is_point_in_polygon(point, outline):
			return 0.0
		for i: int in outline.size():
			var closest: Vector2 = Geometry2D.get_closest_point_to_segment(point, outline[i],
				outline[(i + 1) % outline.size()])
			nearest = minf(nearest, closest.distance_to(point))
	return nearest


func test_part_open_the_opening_is_round() -> String:
	var iris: ExitIris = _iris()
	var problem: String = ""
	for openness: float in [0.4, 0.55, 0.7, 0.85]:
		var angle: float = ExitIris.angle_for(openness, iris.look)
		var reach: Array[float] = _clear_along_rays(iris, angle)
		var narrowest: float = reach.min()
		var widest: float = reach.max()
		if narrowest <= 0.0 or narrowest / widest < MIN_ROUNDNESS:
			problem = "%.2f open, the opening is %.3f to %.3f m across its rays, not round" % [
				openness, narrowest, widest]
			break
		if absf(narrowest - iris.aperture_m(angle)) > 0.01 * widest:
			problem = "%.2f open, the rays find %.3f m clear and aperture_m %.3f m" % [
				openness, narrowest, iris.aperture_m(angle)]
			break
	iris.free()
	return problem


## How far each of `RAYS` rays from the centre runs before it meets a blade.
func _clear_along_rays(iris: ExitIris, angle: float) -> Array[float]:
	var outlines: Array[PackedVector2Array] = []
	for index: int in iris.blades.multimesh.instance_count:
		outlines.append(iris.blade_outline(index, angle))
	var far: float = iris.radius * 2.0
	var reach: Array[float] = []
	for ray: int in RAYS:
		var end: Vector2 = Vector2.from_angle(TAU * float(ray) / float(RAYS)) * far
		var nearest: float = far
		for outline: PackedVector2Array in outlines:
			for i: int in outline.size():
				var hit: Variant = Geometry2D.segment_intersects_segment(Vector2.ZERO, end, outline[i],
					outline[(i + 1) % outline.size()])
				if hit != null:
					nearest = minf(nearest, (hit as Vector2).length())
		reach.append(nearest)
	return reach


func test_every_blade_stands_in_front_of_the_wall() -> String:
	var iris: ExitIris = _iris()
	var problem: String = ""
	var faces: PackedVector3Array = iris.blades.multimesh.mesh.get_faces()
	var clearance: float = float(iris.look["wall_clearance_m"])
	for openness: float in [0.0, 0.5, 1.0]:
		iris.show_openness(openness)
		for index: int in iris.blades.multimesh.instance_count:
			var placed: Transform3D = iris.blade_transform(index, iris.blade_angle_deg)
			var deepest: float = -INF
			for vertex: Vector3 in faces:
				deepest = maxf(deepest, (placed * vertex).z)
			if deepest > -clearance + SLACK:
				problem = "%.1f open, blade %d reaches %.3f m off the wall face, behind its %.3f m clearance" % [
					openness, index, deepest, clearance]
				break
		if problem != "":
			break
	iris.free()
	return problem
