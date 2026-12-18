extends RefCounted

## The `wall_lights` check (#2634, GFX-4, PRF-8, DEV-6): it counts the lights
## the dearest wall piece pays for, names a budgeted light still drawn at zero
## energy, and the m6 stress scene step lists it.

const PART_PATH: String = "res://acceptance/suites/m6/perf.json"
const CHECK_FILE: GDScript = preload("res://acceptance/checks/wall_lights_check.gd")


static func _room() -> LevelView:
	var view: LevelView = LevelView.new()
	view.name = LevelView.NODE_NAME
	view.build(BoxUnion.new([BoxBounds.new(Vector3(-10, -10, -10), Vector3(10, 10, 10))] as Array[BoxBounds]))
	return view


## A room under a root with `count` lamps at energy 1 in it; the caller frees it.
static func _scene(count: int) -> Node3D:
	var root: Node3D = Node3D.new()
	root.add_child(_room())
	for index: int in count:
		var lamp: OmniLight3D = OmniLight3D.new()
		lamp.name = "Lamp%d" % index
		root.add_child(lamp)
	return root


static func _judged(root: Node3D) -> Array:
	var sampler: AcceptanceWallLights = AcceptanceWallLights.new()
	sampler.add_sample(root.get_node(NodePath(LevelView.NODE_NAME)) as LevelView, root)
	var measurements: Dictionary = {}
	var result: Array = CHECK_FILE.judge_sampler(sampler, measurements)
	result.append(measurements)
	return result


func test_eight_lights_on_a_piece_pass_and_nine_fail() -> String:
	for count: int in [8, 9]:
		var root: Node3D = _scene(count)
		var result: Array = _judged(root)
		root.free()
		var want: String = AcceptanceReport.RESULT_PASS if count == 8 else AcceptanceReport.RESULT_FAIL
		if result[0] != want or result[2]["wall_lights_max"] != count:
			return "%d lights: %s" % [count, result]
	return ""


func test_a_budgeted_light_drawn_at_zero_energy_fails_and_is_named() -> String:
	var root: Node3D = _scene(1)
	var lamp: OmniLight3D = root.get_node("Lamp0") as OmniLight3D
	LightBudget.want(lamp, 0.0)  # No budget in a tree: energy 0 and still drawn.
	var drawn: Array = _judged(root)
	LightBudgetDraw.set_dark(lamp, true)
	var dark: Array = _judged(root)
	root.free()
	if drawn[0] != AcceptanceReport.RESULT_FAIL or not str(drawn[1]).contains("Lamp0"):
		return "drawn at zero energy: %s" % [drawn]
	return "" if dark[0] == AcceptanceReport.RESULT_PASS and dark[2]["wall_lights_max"] == 0 else "held dark: %s" % [dark]


func test_nothing_sampled_fails() -> String:
	for sampler: AcceptanceWallLights in [null, AcceptanceWallLights.new()]:
		if CHECK_FILE.judge_sampler(sampler, {})[0] != AcceptanceReport.RESULT_FAIL:
			return "passed with %s" % ("no sampler" if sampler == null else "no tick")
	return ""


func test_the_stress_scene_step_lists_the_check() -> String:
	var part: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PART_PATH))
	for step: Dictionary in part["steps"]:
		if step["id"] == "stress_scene":
			return "" if (step["checks"] as Array).has(AcceptanceWallLights.CHECK) else "not listed"
	return "no stress_scene step"
