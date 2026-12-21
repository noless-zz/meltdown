extends RefCounted

## The m6 `headlight_far_lights` step and its check (#2755, LGT-1, GFX-4,
## DEV-6): the headlight's share of a wall must not depend on how many point
## lights are paired with the wall's mesh. These pin what the step draws and
## judges: where the extra lights go (paired with the wall, reaching none of
## it), the 2% limit, and that the step names its wall and skips headless.

const CHECK: GDScript = preload("res://acceptance/checks/headlight_far_lights_check.gd")
const WALL_CENTRES: GDScript = preload("res://acceptance/checks/wall_centres_check.gd")
const PART_PATH: String = "res://acceptance/suites/m6/look.json"
const G2_REPLAY: String = "res://acceptance/replays/bot_g2_level.replay"
const G2_HASH: int = 3933338129
const FRAME_SECONDS: float = 0.25
const FRAME_LIMIT: int = 600


static func _shipped_step() -> AcceptanceSuite:
	var found: Array[AcceptanceSuite] = AcceptanceSuite.load_named("m6")
	var only: AcceptanceSuite = AcceptanceSuite.new()
	only.name = "m6"
	if found.size() != 1 or found[0].error != "":
		return only
	for step: AcceptanceStep in found[0].steps:
		if step.id == CHECK.CHECK:
			only.steps.append(step)
	return only


## A 20 x 10 x 12 m room: its largest side wall, as the check picks it.
static func _room() -> Dictionary:
	var box: BoxBounds = BoxBounds.new(Vector3(-10, -5, -6), Vector3(10, 5, 6))
	var boxes: Array[BoxBounds] = [box]
	var wall: Dictionary = WALL_CENTRES.largest_side_wall(BoxUnion.new(boxes), 0)
	return {"box": box, "wall": wall}


func test_the_step_flies_g2_and_names_the_check() -> String:
	if not AcceptanceCheckFiles.judges().has(CHECK.CHECK):
		return "no check file judges %s: %s" % [CHECK.CHECK, AcceptanceCheckFiles.problem()]
	if not FileAccess.get_file_as_string(PART_PATH).contains("\"%s\"" % CHECK.CHECK):
		return "%s does not hold the step" % PART_PATH
	var suite: AcceptanceSuite = _shipped_step()
	if suite.steps.size() != 1:
		return "m6 has %d %s steps" % [suite.steps.size(), CHECK.CHECK]
	var step: AcceptanceStep = suite.steps[0]
	if step.replay_path != G2_REPLAY or step.expected_hash != G2_HASH:
		return "the step flies %s expecting %d" % [step.replay_path, step.expected_hash]
	if not step.has_check(CHECK.CHECK) or not step.has_check(AcceptanceStep.CHECK_FINAL_HASH):
		return "the step checks %s" % [step.checks]
	if not AcceptanceEyeMirror.wanted(step):
		return "the step gets no left-eye mirror, so on the headset it has no picture"
	return ""


func test_the_data_asks_for_0_1_2_and_4_lights_within_2_percent() -> String:
	var data: Variant = CHECK.load_data()
	if data is String:
		return data
	if data["counts"] != [0, 1, 2, 4]:
		return "the counts are %s" % [data["counts"]]
	if not is_equal_approx(float(data["max_change"]), 0.02):
		return "the limit is %s, not 2%%" % data["max_change"]
	return ""


func test_a_bad_data_file_is_named() -> String:
	var path: String = "user://test_headlight_far_lights_bad.json"
	var cases: Dictionary = {
		"{\"kinds\": [\"room\"]}": "distance_m",
		"{\"kinds\": [\"room\"], \"distance_m\": 4.0, \"middle_share\": 0.3, \"max_change\": 0.02, \"min_mean\": 0.02, \"light_range_m\": 0.6, \"light_energy\": 2.0, \"behind_eye_m\": 1.0, \"spread_m\": 0.6, \"plain_roughness\": 0.9, \"counts\": [0, 9], \"plain_albedo\": [0.5, 0.5, 0.5]}": "counts",
		"{\"kinds\": [\"room\"], \"distance_m\": 4.0, \"middle_share\": 0.3, \"max_change\": 0.02, \"min_mean\": 0.02, \"light_range_m\": 0.6, \"light_energy\": 2.0, \"behind_eye_m\": 1.0, \"spread_m\": 0.6, \"plain_roughness\": 0.9, \"counts\": [0, 2], \"plain_albedo\": [0.5]}": "plain_albedo",
	}
	for text: String in cases:
		var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
		file.store_string(text)
		file.close()
		var got: Variant = CHECK.load_data(path)
		if not got is String or not (got as String).contains(str(cases[text])):
			DirAccess.remove_absolute(path)
			return "a file wrong in %s gave %s" % [cases[text], got]
	DirAccess.remove_absolute(path)
	return ""


func test_the_lights_are_inside_the_walls_box_and_reach_none_of_the_wall() -> String:
	var room: Dictionary = _room()
	var wall: Dictionary = room["wall"]
	for count: int in [1, 2, 4, 7]:
		var places: Array[Vector3] = AcceptanceFarLights.places(wall, 4.0, count, 1.0, 0.6, 0.6)
		if places.size() != count:
			return "%d lights asked, %d placed" % [count, places.size()]
		var wrong: String = AcceptanceFarLights.misplaced(wall, room["box"], places, 0.6)
		if wrong != "":
			return "%d lights: %s" % [count, wrong]
		for place: Vector3 in places:
			# Behind the eye: out of the picture, so no lamp is drawn in it.
			if (place - (wall["centre"] as Vector3)).dot(wall["normal"]) <= 4.0:
				return "a light at %s is not behind the eye" % place
		var distinct: Dictionary = {}
		for place: Vector3 in places:
			distinct[place.snapped(Vector3.ONE * 0.01)] = true
		if distinct.size() != count:
			return "%d lights share places: %s" % [count, places]
	return ""


func test_a_light_that_reaches_the_wall_or_leaves_the_box_is_refused() -> String:
	var room: Dictionary = _room()
	var wall: Dictionary = room["wall"]
	var near: Array[Vector3] = [wall["centre"] + wall["normal"] * 0.4]
	if not AcceptanceFarLights.misplaced(wall, room["box"], near, 0.6).contains("reaches"):
		return "a light 0.4 m from the wall with 0.6 m range was taken"
	var out: Array[Vector3] = [wall["centre"] + wall["normal"] * 30.0]
	if not AcceptanceFarLights.misplaced(wall, room["box"], out, 0.6).contains("not inside"):
		return "a light outside the room was taken"
	# A shallow box leaves no room behind the eye: the places stay inside.
	var shallow: BoxBounds = BoxBounds.new(Vector3(-10, -5, -1.5), Vector3(10, 5, 1.5))
	var boxes: Array[BoxBounds] = [shallow]
	var flat: Dictionary = WALL_CENTRES.largest_side_wall(BoxUnion.new(boxes), 0)
	var squeezed: Array[Vector3] = AcceptanceFarLights.places(flat, 2.7, 4, 1.0, 0.6, 0.6)
	var wrong: String = AcceptanceFarLights.misplaced(flat, shallow, squeezed, 0.6)
	if wrong != "":
		return "in a 3 m deep room: %s" % wrong
	return ""


func test_the_verdict_holds_the_wall_within_2_percent() -> String:
	var same: Array = AcceptanceFarLights.verdict({0: 0.19, 1: 0.19, 2: 0.19, 4: 0.19}, 0.02, 0.02)
	if not bool(same[0]):
		return "equal means failed: %s" % same[2]
	var small: Array = AcceptanceFarLights.verdict({0: 0.200, 1: 0.201, 2: 0.198, 4: 0.203}, 0.02, 0.02)
	if not bool(small[0]):
		return "1.5%% failed: %s" % small[2]
	# The #2621 run's middle pixel: 46 with one light on the wall's mesh, 28 with two.
	var seen: Array = AcceptanceFarLights.verdict({0: 46.0 / 255.0, 1: 46.0 / 255.0, 2: 28.0 / 255.0, 4: 28.0 / 255.0}, 0.02, 0.02)
	if bool(seen[0]):
		return "the dimming #2621 saw passed: %s" % seen[2]
	var brighter: Array = AcceptanceFarLights.verdict({0: 0.2, 4: 0.21}, 0.02, 0.02)
	if bool(brighter[0]):
		return "5%% brighter passed: %s" % brighter[2]
	var dark: Array = AcceptanceFarLights.verdict({0: 0.001, 4: 0.001}, 0.02, 0.02)
	if bool(dark[0]) or not str(dark[2]).contains("under"):
		return "a wall the lamp does not light passed: %s" % dark[2]
	return ""


func test_made_lights_are_freed() -> String:
	var scenario: RID = RenderingServer.scenario_create()
	var places: Array[Vector3] = [Vector3.ZERO, Vector3.ONE]
	var made: Array[RID] = AcceptanceFarLights.make(scenario, places, 0.6, 2.0, Color.WHITE)
	if made.size() != 4:
		RenderingServer.free_rid(scenario)
		return "two lights made %d renderer ids, expected an instance and a light each" % made.size()
	AcceptanceFarLights.free_all(made)
	RenderingServer.free_rid(scenario)
	if not made.is_empty():
		return "%d ids kept after freeing" % made.size()
	return ""


func test_headless_the_step_names_its_wall_and_is_skipped() -> String:
	var suite: AcceptanceSuite = _shipped_step()
	if suite.steps.size() != 1:
		return "m6 has %d %s steps" % [suite.steps.size(), CHECK.CHECK]
	var suites: Array[AcceptanceSuite] = [suite]
	var runner: AcceptanceRunner = AcceptanceRunner.new()
	runner.quit_callback = func(_code: int) -> void: pass
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	runner.setup(main, suites, null)
	var frames: int = 0
	while not runner.finished and frames < FRAME_LIMIT:
		main.call("apply_controls", {})
		main.call("advance_frame", FRAME_SECONDS)
		runner.process_frame(FRAME_SECONDS)
		frames += 1
	var text: String = "\n".join(runner.messages)
	var problem: String = ""
	if not runner.finished:
		problem = "the step did not finish in %d frames:\n%s" % [FRAME_LIMIT, text]
	elif runner.reports.size() != 1 or runner.reports[0].steps.size() != 1:
		problem = "expected one report of one step:\n%s" % text
	else:
		var entry: Dictionary = runner.reports[0].steps[0]
		var message: String = str(entry["message"])
		var skipped: Array = entry.get("skipped_checks", [])
		if entry["result"] == AcceptanceReport.RESULT_FAIL or not skipped.has(CHECK.CHECK):
			problem = "the step gave %s, skipped %s: %s" % [entry["result"], skipped, message]
		elif not message.contains("headless display: level box") or not message.contains("(room)"):
			problem = "the check did not name the room's wall: %s" % message
	for path: String in runner.report_paths:
		DirAccess.remove_absolute(path)
	main.free()
	runner.free()
	return problem
