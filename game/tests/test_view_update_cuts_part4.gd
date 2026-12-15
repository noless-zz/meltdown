extends RefCounted

## The stress scene's view update cuts, part 4 (#2445, PRF-2, PRF-8, GFX-4):
## the rig keeps its hand arrays between frames, `place_rig` does nothing on a
## frame where nothing it reads changed, and the light budget picks the same
## lights as the old sort without sorting again when nothing changed.

const FRAME_S: float = 1.0 / 90.0
const RIG_SCENE: String = "res://xr/xr_rig.tscn"
const SEATED_HEAD: Vector3 = Vector3(0.0, 1.6, 0.0)


static func _main() -> Node:
	return (load("res://main.tscn") as PackedScene).instantiate()


static func _still(main: Node) -> RigStill:
	return main.get("rig_still") as RigStill


static func _rig(main: Node) -> Node3D:
	return main.get_node("XRRig") as Node3D


func test_the_rig_reuses_its_hand_arrays_across_frames() -> String:
	# The runner has no scene tree, so `_process` and the hands' global
	# positions cannot run here; the kept arrays are read directly.
	var rig: Node3D = (load(RIG_SCENE) as PackedScene).instantiate() as Node3D
	rig.call("build")
	var models: Array = rig.call("_models")
	var hands: Dictionary = rig.get("_hand_positions")
	var problem: String = ""
	if models.size() != 2:
		problem = "the rig found %d hand shapes, not 2" % models.size()
	elif not is_same(models[0], rig.call("model_for", "left")) or not is_same(models[1], rig.call("model_for", "right")):
		problem = "the hand shapes are not left then right"
	else:
		for frame: int in 3:
			rig.call("fade_labels", FRAME_S, Transform3D.IDENTITY, hands)
			if not is_same(rig.call("_models"), models):
				problem = "the hand shapes came in a new array on frame %d" % frame
				break
			if not is_same(rig.get("_hand_positions"), hands):
				problem = "the hand positions dictionary was replaced on frame %d" % frame
				break
	rig.free()
	return problem


func test_a_replaced_hand_shape_is_found_again() -> String:
	var rig: Node3D = (load(RIG_SCENE) as PackedScene).instantiate() as Node3D
	rig.call("build")
	var old: Node = rig.call("model_for", "left")
	var models: Array = rig.call("_models")
	old.get_parent().remove_child(old)
	old.free()
	rig.call("build")  # Puts a new shape on the left hand.
	var now: Array = rig.call("_models")
	var problem: String = ""
	if now.size() != 2 or not is_same(now[0], rig.call("model_for", "left")):
		problem = "the kept list did not take the new left shape"
	elif not is_same(now, models):
		problem = "the list was replaced, not refilled"
	rig.free()
	return problem


func test_place_rig_does_nothing_when_the_pose_did_not_change() -> String:
	var main: Node = _main()
	(main.get_node("XRRig/Camera") as Node3D).transform = Transform3D(Basis(), SEATED_HEAD)
	main.call("place_rig")
	var placed: Transform3D = _rig(main).transform
	var skipped: int = _still(main).skipped
	main.call("place_rig")
	main.call("place_rig")
	var problem: String = ""
	if _still(main).skipped != skipped + 2:
		problem = "two still frames skipped %d placements" % (_still(main).skipped - skipped)
	elif _rig(main).transform != placed:
		problem = "a still frame moved the rig"
	main.free()
	return problem


func test_place_rig_places_again_when_anything_it_reads_changed() -> String:
	var main: Node = _main()
	var camera: Node3D = main.get_node("XRRig/Camera") as Node3D
	camera.transform = Transform3D(Basis(), SEATED_HEAD)
	main.call("place_rig")
	var still: RigStill = _still(main)
	var problem: String = ""
	camera.transform = Transform3D(Basis(), SEATED_HEAD + Vector3(0.05, 0.0, 0.0))
	main.call("place_rig")
	if still.skipped != 0:
		problem = "a moved head was skipped"
	var recentre: HeadRecentre = main.get("head_recentre") as HeadRecentre
	recentre.request()
	main.call("place_rig")
	if problem == "" and (still.skipped != 0 or recentre.pending):
		problem = "a recentre request was skipped"
	_rig(main).transform = Transform3D.IDENTITY  # Something else moved the rig.
	main.call("place_rig")
	if problem == "" and (still.skipped != 0 or _rig(main).transform == Transform3D.IDENTITY):
		problem = "a rig moved from outside was not put back"
	(main.get("input_source") as LatestInputSource).set_input(ShipInput.new(Vector3i(0, 0, -1000), Vector3i.ZERO))
	var before: Transform3D = _rig(main).transform
	main.call("advance_frame", FRAME_S * 3.0)
	if problem == "" and _rig(main).transform.origin.is_equal_approx(before.origin):
		problem = "the flown ship did not move the rig"
	main.free()
	return problem


func test_place_rig_keeps_placing_while_the_guard_times_a_lost_head() -> String:
	var main: Node = _main()
	main.call("place_rig")
	var comfort: ComfortWiring = main.get("comfort") as ComfortWiring
	var spec: CockpitSpec = CockpitSpec.for_preset(comfort.preset)
	if spec == null:
		main.free()
		return "no cockpit spec for the start preset"
	# A head far from the window starts the guard's clock.
	comfort.view_guard.update(Transform3D.IDENTITY, Transform3D(Basis(), Vector3(5.0, 0.0, 0.0)), true, spec, 1.0)
	var problem: String = ""
	if not comfort.view_guard.timing():
		problem = "the guard is not timing a head 5 m away"
	main.call("place_rig")
	if problem == "" and _still(main).skipped != 0:
		problem = "a frame was skipped while the guard timed a lost head"
	main.free()
	return problem


## Budgeted lamps at `points`, each wanting energy 2, under a scene with a budget.
static func _lamps(scene: Node3D, points: Array[Vector3]) -> Array[Light3D]:
	var lamps: Array[Light3D] = []
	for point: Vector3 in points:
		var lamp: OmniLight3D = OmniLight3D.new()
		lamp.position = point
		scene.add_child(lamp)
		LightBudget.want(lamp, 2.0)
		lamps.append(lamp)
	return lamps


func test_the_pick_matches_the_old_sort_on_recorded_frames() -> String:
	var picker: LightBudgetPick = LightBudgetPick.new()
	var scene: Node3D = Node3D.new()
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = 2445
	var points: Array[Vector3] = []
	for index: int in 14:  # Two pairs at equal distances test the order of ties.
		points.append(Vector3(random.randf_range(-20.0, 20.0), random.randf_range(-5.0, 5.0), random.randf_range(-40.0, 0.0)))
	points[9] = points[3]
	points[12] = Vector3(-points[5].x, points[5].y, points[5].z)
	var lamps: Array[Light3D] = _lamps(scene, points)
	var problem: String = ""
	for frame: int in 120:
		var viewer: Vector3 = Vector3(0.0, 0.0, -0.3 * frame)
		var size: int = 4 + frame % 11  # Candidates come and go.
		var wanting: Array[Light3D] = lamps.slice(0, size)
		var places: PackedVector3Array = PackedVector3Array()
		for lamp: Light3D in wanting:
			places.append(LightBudget.where(lamp))
		for count: int in [0, 1, 6, 20]:
			picker.pick(wanting, places, size, viewer, count)
			var expected: Array[Light3D] = LightBudget.nearest(wanting, viewer, count)
			if picker.kept != expected:
				problem = "frame %d, %d slots: picked %s, the sort keeps %s" % [frame, count, picker.kept, expected]
				break
		if problem != "":
			break
	scene.free()
	return problem


func test_the_budget_does_not_sort_when_nothing_changed() -> String:
	var scene: Node3D = Node3D.new()
	scene.add_child(LightBudget.new())
	var budget: LightBudget = scene.get_node(LightBudget.NODE_NAME) as LightBudget
	var points: Array[Vector3] = []
	for index: int in 12:
		points.append(Vector3(float(index + 1), 0.0, 0.0))
	var lamps: Array[Light3D] = _lamps(scene, points)
	budget.step(lamps, FRAME_S, Vector3.ZERO)
	var picks: int = budget.picker.picks
	for frame: int in 30:
		budget.step(lamps, FRAME_S, Vector3.ZERO)
	var problem: String = ""
	if budget.picker.picks != picks:
		problem = "30 unchanged frames picked %d times" % (budget.picker.picks - picks)
	budget.step(lamps, FRAME_S, Vector3(12.0, 0.0, 0.0))
	if problem == "" and budget.picker.picks != picks + 1:
		problem = "a moved viewer did not pick again"
	lamps[0].position = Vector3(12.5, 0.0, 0.0)
	budget.step(lamps, FRAME_S, Vector3(12.0, 0.0, 0.0))
	if problem == "" and budget.picker.picks != picks + 2:
		problem = "a moved light did not pick again"
	elif problem == "" and not budget.picker.kept.has(lamps[0]):
		problem = "the light moved next to the viewer is not kept"
	(lamps[11] as Node3D).visible = false
	budget.step(lamps, FRAME_S, Vector3(12.0, 0.0, 0.0))
	if problem == "" and (budget.picker.picks != picks + 3 or budget.picker.kept.has(lamps[11])):
		problem = "a hidden light was still picked"
	scene.free()
	return problem
