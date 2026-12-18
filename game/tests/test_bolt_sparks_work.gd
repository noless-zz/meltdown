extends RefCounted

## The stress scene's costliest view system, cut (#2583, PRF-1, PRF-2): the
## spark bursts worked out every spark's way and basis again on every frame.
## They are now fixed when a burst starts, a frame only scales and moves them,
## and a burst hidden in a box that is not drawn is not moved at all. The
## sparks land where they did before.

const FRAME_S: float = 1.0 / 90.0
const COUNT: int = 14
const LIFETIME_S: float = 0.5
const SPEED: float = 6.0
## Bound from the after number: a frame that only moves a burst on works out
## no spark's way (before the cut: every spark of every running burst, every frame).
const WAYS_PER_MOVED_FRAME: int = 0


static func _sparks() -> BoltSparks:
	var sparks: BoltSparks = BoltSparks.new()
	sparks.burst(Vector3(1.0, 2.0, 3.0), Vector3(0.0, 0.0, 1.0), COUNT, SPEED, LIFETIME_S, Color.ORANGE)
	return sparks


## Spark `index`'s transform as the burst placed it before #2583, from its age.
static func _old_transform(index: int, age: float, normal: Vector3, whole_sphere: bool) -> Transform3D:
	var t: float = age / LIFETIME_S
	var travel: float = SPEED * LIFETIME_S * (t - 0.5 * t * t)
	var way: Vector3 = BoltSparks.direction(index, COUNT, normal, whole_sphere)
	var share: float = 0.55 + 0.45 * fposmod(float(index) * 0.618034, 1.0)
	var basis: Basis = ProjectileView.bolt_basis(way).scaled(BoltSparks.SPARK_SIZE * (1.0 - t))
	return Transform3D(basis, way * travel * share)


func test_a_burst_works_out_its_sparks_once_not_every_frame() -> String:
	var sparks: BoltSparks = _sparks()
	var at_start: int = sparks.spark_ways_worked
	var problem: String = ""
	if at_start != COUNT:
		problem = "starting a burst of %d worked out %d ways" % [COUNT, at_start]
	for frame: int in 20:
		sparks.age(FRAME_S)
	var per_frame: float = float(sparks.spark_ways_worked - at_start) / 20.0
	if problem == "" and per_frame > WAYS_PER_MOVED_FRAME:
		problem = "a moved frame worked out %.1f spark ways, over %d" % [per_frame, WAYS_PER_MOVED_FRAME]
	sparks.free()
	return problem


func test_the_sparks_land_where_they_did_before() -> String:
	var problem: String = ""
	for whole_sphere: bool in [false, true]:
		var sparks: BoltSparks = BoltSparks.new()
		var normal: Vector3 = Vector3(0.3, 0.8, -0.2).normalized()
		sparks.burst(Vector3.ZERO, normal, COUNT, SPEED, LIFETIME_S, Color.ORANGE, whole_sphere)
		var age: float = 0.0
		for frame: int in 30:
			sparks.age(FRAME_S)
			age += FRAME_S
			if age >= LIFETIME_S:
				break
			for index: int in COUNT:
				var now: Transform3D = sparks.spark_transform(0, index)
				var was: Transform3D = _old_transform(index, age, normal, whole_sphere)
				if not now.basis.is_equal_approx(was.basis) or now.origin.distance_to(was.origin) > 1e-5:
					problem = "spark %d at %.3f s is at %s, before it was at %s" % [index, age, now, was]
					break
			if problem != "":
				break
		sparks.free()
		if problem != "":
			return problem
	return ""


func test_a_burst_in_a_hidden_box_is_not_moved_and_shows_in_place_again() -> String:
	var sparks: BoltSparks = _sparks()
	var node: MultiMeshInstance3D = sparks.get_child(0) as MultiMeshInstance3D
	var written: int = sparks.spark_transforms_written
	# The burst's box is hidden this frame, so the burst is out of sight.
	var boxes: VisibleBoxes = VisibleBoxes.new(BoxUnion.new([BoxBounds.new(Vector3(-20, -20, -20), Vector3(20, 20, 20)),
		BoxBounds.new(Vector3(100, 100, 100), Vector3(110, 110, 110))] as Array[BoxBounds]))
	boxes.set_flags([false, true] as Array[bool])
	sparks.boxes = boxes
	sparks.age(FRAME_S * 5.0)
	var problem: String = ""
	if node.visible:
		problem = "a burst in no drawn box still shows"
	elif sparks.spark_transforms_written != written:
		problem = "a hidden burst wrote %d spark transforms" % (sparks.spark_transforms_written - written)
	sparks.boxes = null
	sparks.age(FRAME_S)
	if problem == "" and not node.visible:
		problem = "the burst did not show again once its box was drawn"
	elif problem == "" and sparks.spark_transforms_written != written + COUNT:
		problem = "the shown burst wrote %d spark transforms, not its %d" % [sparks.spark_transforms_written - written, COUNT]
	elif problem == "":
		var now: Transform3D = sparks.spark_transform(0, 3)
		if now.origin.distance_to(_old_transform(3, FRAME_S * 6.0, Vector3(0.0, 0.0, 1.0), false).origin) > 1e-5:
			problem = "the burst did not show at its age once its box was drawn"
	sparks.free()
	return problem
