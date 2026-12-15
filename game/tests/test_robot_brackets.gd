extends RefCounted

## The robot brackets (#2446, CMB-3, CMB-6, PRF-4, MP-2): one bracket per
## robot the robot view drew, none for one behind the eye or in a box the level
## does not draw, the aim target's larger and in its own colour, all in one
## multimesh, filled in place each frame, and nothing written back.

const ROBOTS_DIR: String = "res://data/robots"


static func _robot(position: Vector3) -> RobotState:
	return RobotState.new(RobotDef.parse_json(FileAccess.get_file_as_string("%s/drone.json" % ROBOTS_DIR)), position)


static func _list(robots: Array) -> Array[RobotState]:
	var typed: Array[RobotState] = []
	typed.assign(robots)
	return typed


## A robot view showing `robots` to an eye at the origin looking down -z.
static func _view(robots: Array[RobotState], boxes: VisibleBoxes = null) -> RobotView:
	var view: RobotView = RobotView.new()
	view.view_cone = ViewCone.new(Vector3.ZERO, Vector3.FORWARD)
	view.boxes = boxes
	view.show_robots(robots, robots, 1.0)
	return view


func test_the_shipped_look_parses_and_matches_the_fallback() -> String:
	var look: Dictionary = RobotBracketsLook.parse(FileAccess.get_file_as_string(RobotBracketsLook.DEFAULT_FILE))
	if look.has("error"):
		return "shipped look rejected: %s" % look["error"]
	for key: String in RobotBracketsLook.FALLBACK:
		if look[key] != RobotBracketsLook.FALLBACK[key]:
			return "\"%s\" is %s in the file and %s in the fallback" % [key, look[key], RobotBracketsLook.FALLBACK[key]]
	return ""


func test_a_bad_look_is_rejected_by_name() -> String:
	var text: String = FileAccess.get_file_as_string(RobotBracketsLook.DEFAULT_FILE)
	var cases: Dictionary[String, String] = {
		"\"margin\": 1.4": "\"margin\": 9",
		"\"fade_end_m\": 90.0": "\"fade_end_m\": 20.0",
		"\"capacity\": 24": "\"capacity\": true",
	}
	for good: String in cases:
		var look: Dictionary = RobotBracketsLook.parse(text.replace(good, cases[good]))
		var key: String = good.get_slice("\"", 1)
		if not look.has("error") or not (look["error"] as String).contains(key):
			return "replacing %s gave %s" % [good, look]
	if not RobotBracketsLook.parse("{\"blink\": 1}").has("error"):
		return "an unknown key was accepted"
	return ""


func test_one_bracket_per_robot_in_view_and_none_behind() -> String:
	var robots: Array[RobotState] = _list([_robot(Vector3(0, 0, -10)), _robot(Vector3(0, 0, 10)),
		_robot(Vector3(3, 0, -20))])
	var view: RobotView = _view(robots)
	var brackets: RobotBrackets = RobotBrackets.new()
	brackets.show_brackets(view, robots, -1, Transform3D.IDENTITY)
	var problem: String = ""
	if brackets.shown_last != 2 or brackets.instance().multimesh.visible_instance_count != 2:
		problem = "%d brackets for 2 robots ahead and 1 behind" % brackets.shown_last
	elif not brackets.instance().visible:
		problem = "the brackets are hidden"
	else:
		for slot: int in 2:
			var at: Vector3 = brackets.bracket_transform(slot).origin
			if at.z > 0.0:
				problem = "a bracket is behind the eye at %s" % at
	view.free()
	brackets.free()
	return problem


func test_no_bracket_for_a_robot_in_a_box_not_drawn() -> String:
	var union: BoxUnion = BoxUnion.new([BoxBounds.new(Vector3(-5, -5, -15), Vector3(5, 5, -5)),
		BoxBounds.new(Vector3(-5, -5, -45), Vector3(5, 5, -35))] as Array[BoxBounds])
	var boxes: VisibleBoxes = VisibleBoxes.new(union)
	var flags: Array[bool] = [true, false]
	boxes.set_flags(flags)
	var robots: Array[RobotState] = _list([_robot(Vector3(0, 0, -10)), _robot(Vector3(0, 0, -40))])
	var view: RobotView = _view(robots, boxes)
	var brackets: RobotBrackets = RobotBrackets.new()
	brackets.show_brackets(view, robots, -1, Transform3D.IDENTITY)
	var shown: int = brackets.shown_last
	var at: Vector3 = brackets.bracket_transform(0).origin
	view.free()
	brackets.free()
	if shown != 1 or at.z < -20.0:
		return "%d brackets (first at %s); only the robot in the drawn box should have one" % [shown, at]
	return ""


func test_the_aim_targets_bracket_is_larger_and_in_its_colour() -> String:
	var robots: Array[RobotState] = _list([_robot(Vector3(0, 0, -10)), _robot(Vector3(4, 0, -10))])
	var view: RobotView = _view(robots)
	var reticle: AimReticle = AimReticle.new()
	reticle.show_aim(Transform3D.IDENTITY, LookAim.NOSE, robots, 100.0)
	var brackets: RobotBrackets = RobotBrackets.new()
	brackets.show_brackets(view, robots, reticle.target_index, Transform3D.IDENTITY)
	var problem: String = ""
	if reticle.target_index != 0:
		problem = "the reticle's target is %d, expected the robot on the nose" % reticle.target_index
	elif not brackets.target_shown_last or brackets.shown_last != 2:
		problem = "target shown %s with %d brackets" % [brackets.target_shown_last, brackets.shown_last]
	else:
		var target_side: float = brackets.bracket_transform(0).basis.x.length()
		var other_side: float = brackets.bracket_transform(1).basis.x.length()
		var ratio: float = float(brackets.look["target_scale"])
		if not is_equal_approx(target_side, other_side * ratio):
			problem = "target side %.3f, other %.3f; expected %.2f times" % [target_side, other_side, ratio]
		elif brackets.bracket_color(0).to_rgba32() == brackets.bracket_color(1).to_rgba32():
			problem = "the target's bracket has the others' colour"
		elif brackets.bracket_color(0).to_rgba32() != (brackets.look["target_color"] as Color).to_rgba32():
			problem = "the target's colour %s is not the look's" % brackets.bracket_color(0)
	view.free()
	reticle.free()
	brackets.free()
	return problem


func test_brackets_fade_with_distance_and_end_past_the_far_limit() -> String:
	var brackets: RobotBrackets = RobotBrackets.new()
	var far: float = float(brackets.look["fade_end_m"])
	var robots: Array[RobotState] = _list([_robot(Vector3(0, 0, -10)), _robot(Vector3(0, 0, -(far - 5.0))),
		_robot(Vector3(0, 0, -(far + 5.0)))])
	var view: RobotView = _view(robots)
	brackets.show_brackets(view, robots, -1, Transform3D.IDENTITY)
	var problem: String = ""
	if brackets.shown_last != 2:
		problem = "%d brackets; the robot past %.0f m should have none" % [brackets.shown_last, far]
	elif brackets.bracket_color(1).a >= brackets.bracket_color(0).a * 0.5:
		problem = "a far bracket's alpha %.2f is not faded against %.2f" % [brackets.bracket_color(1).a,
			brackets.bracket_color(0).a]
	elif not is_equal_approx(brackets.bracket_color(0).a, (brackets.look["color"] as Color).a):
		problem = "a near bracket is faded"
	view.free()
	brackets.free()
	return problem


func test_a_far_bracket_keeps_its_least_apparent_size() -> String:
	var brackets: RobotBrackets = RobotBrackets.new()
	var robots: Array[RobotState] = _list([_robot(Vector3(0, 0, -80))])
	var view: RobotView = _view(robots)
	brackets.show_brackets(view, robots, -1, Transform3D.IDENTITY)
	var side: float = brackets.bracket_transform(0).basis.x.length()
	var distance: float = brackets.bracket_transform(0).origin.length()
	brackets.free()
	view.free()
	var degrees: float = rad_to_deg(2.0 * atan(side * 0.5 / distance))
	if degrees < float(RobotBracketsLook.FALLBACK["min_degrees"]) - 0.01:
		return "a robot at 80 m is bracketed %.2f degrees wide" % degrees
	return ""


func test_all_brackets_are_one_draw_and_a_frame_allocates_nothing() -> String:
	var robots: Array[RobotState] = []
	for index: int in 20:
		robots.append(_robot(Vector3(float(index % 5) * 3.0 - 6.0, float(index / 5) * 3.0 - 4.0, -15.0)))
	var view: RobotView = _view(robots)
	var brackets: RobotBrackets = RobotBrackets.new()
	brackets.show_brackets(view, robots, 3, Transform3D.IDENTITY)
	var multimesh: MultiMesh = brackets.instance().multimesh
	var capacity: int = multimesh.instance_count
	var objects: float = Performance.get_monitor(Performance.OBJECT_COUNT)
	for frame: int in 10:
		robots[frame].position.x += 0.5
		view.show_robots(robots, robots, 1.0)
		brackets.show_brackets(view, robots, frame, Transform3D.IDENTITY)
	var problem: String = ""
	var drawn: int = 0
	for child: Node in brackets.get_children():
		if child is GeometryInstance3D:
			drawn += 1
	if drawn != 1 or brackets.shown_last != 20:
		problem = "%d drawn nodes for %d brackets; expected one for 20" % [drawn, brackets.shown_last]
	elif brackets.instance().multimesh != multimesh or multimesh.instance_count != capacity:
		problem = "the multimesh was replaced or resized on a frame"
	elif Performance.get_monitor(Performance.OBJECT_COUNT) != objects:
		problem = "ten frames made %d objects" % int(Performance.get_monitor(Performance.OBJECT_COUNT) - objects)
	elif brackets.instance().multimesh.mesh.get_surface_count() != 1:
		problem = "the bracket mesh has %d surfaces, not one" % brackets.instance().multimesh.mesh.get_surface_count()
	view.free()
	brackets.free()
	return problem


func test_more_robots_than_its_capacity_grows_the_one_multimesh() -> String:
	var look: Dictionary = RobotBracketsLook.FALLBACK.duplicate()
	look["capacity"] = 2.0
	var brackets: RobotBrackets = RobotBrackets.new(look)
	var robots: Array[RobotState] = _list([_robot(Vector3(0, 0, -10)), _robot(Vector3(3, 0, -10)),
		_robot(Vector3(-3, 0, -10))])
	var view: RobotView = _view(robots)
	brackets.show_brackets(view, robots, -1, Transform3D.IDENTITY)
	var shown: int = brackets.shown_last
	var count: int = brackets.instance().multimesh.instance_count
	view.free()
	brackets.free()
	if shown != 3 or count < 3:
		return "%d brackets in a multimesh of %d" % [shown, count]
	return ""


func test_the_brackets_write_no_simulation_state() -> String:
	var robots: Array[RobotState] = _list([_robot(Vector3(0, 0, -10)), _robot(Vector3(2, 1, -12))])
	robots[1].velocity = Vector3(1, 0, 0)
	var before: Array[String] = []
	for robot: RobotState in robots:
		before.append(var_to_str([robot.position, robot.velocity, robot.orientation, robot.hull, robot.awake]))
	var view: RobotView = _view(robots)
	var brackets: RobotBrackets = RobotBrackets.new()
	brackets.show_brackets(view, robots, 0, Transform3D(Basis(Vector3.UP, 0.3), Vector3(0, 1, 2)))
	RobotBrackets.feed(brackets, view, robots, 1, null)
	var hidden: bool = not brackets.instance().visible
	view.free()
	brackets.free()
	for index: int in robots.size():
		var robot: RobotState = robots[index]
		if var_to_str([robot.position, robot.velocity, robot.orientation, robot.hull, robot.awake]) != before[index]:
			return "robot %d changed" % index
	if not hidden:
		return "with no eye the brackets still show"
	return ""


func test_the_combat_wiring_adds_the_brackets_beside_the_robots() -> String:
	var world: Node3D = Node3D.new()
	var combat: CombatWiring = CombatWiring.new()
	combat.attach(world)
	var problem: String = ""
	if combat.robot_brackets == null or combat.robot_brackets.get_parent() != world:
		problem = "the brackets are not under the world node"
	world.free()
	return problem
