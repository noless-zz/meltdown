extends RefCounted

## The `lights_in_view` check (#1525, GFX-4, PRF-2, PRF-8, DEV-6) with small
## trees made here, put in the scene tree in front of a camera: 8 lights pass,
## 9 fail, a shadow-casting robot light fails while the headlight's shadows
## pass, and lights out of range, with no energy or hidden are not counted.
## Also the data file, the m6 step and the loop the step flies on the headset.

const CHECK_SCRIPT: String = "res://acceptance/checks/lights_in_view_check.gd"
const STRESS_REPLAY: String = "res://acceptance/replays/stress_scene.replay"
const ALLOWED: Array[String] = ["Headlight"]


static func _check() -> GDScript:
	return load(CHECK_SCRIPT) as GDScript


## The planes `Camera3D.get_frustum` gives, normals outward, for a camera at
## the origin looking down -Z with a 75 degree vertical view at 16:9, near
## 0.05 m and far 500 m; the test runner has no scene tree to put a camera in.
static func _frustum() -> Array[Plane]:
	var up: float = deg_to_rad(37.5)
	var side: float = atan(tan(up) * 16.0 / 9.0)
	return [
		Plane(Vector3(0.0, 0.0, 1.0), -0.05), Plane(Vector3(0.0, 0.0, -1.0), 500.0),
		Plane(Vector3(-cos(side), 0.0, sin(side)), 0.0), Plane(Vector3(cos(side), 0.0, sin(side)), 0.0),
		Plane(Vector3(0.0, cos(up), sin(up)), 0.0), Plane(Vector3(0.0, -cos(up), sin(up)), 0.0),
	] as Array[Plane]


## `lights` under a "Robots" node, moved so the parents' transforms count.
## The caller frees the returned root.
static func _scene(lights: Array[Light3D]) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = "LightsTest"
	var robots: Node3D = Node3D.new()
	robots.name = "Robots"
	root.add_child(robots)
	robots.position = Vector3(0.0, 0.0, 1.0)
	for light: Light3D in lights:
		light.position.z -= 1.0
		robots.add_child(light)
	return root


static func _omni(at: Vector3, range_m: float = 5.0) -> OmniLight3D:
	var light: OmniLight3D = OmniLight3D.new()
	light.omni_range = range_m
	light.position = at
	return light


static func _count(root: Node3D) -> Dictionary:
	return AcceptanceLightsSampler.count_lights(root, _frustum(), ALLOWED)


## [result, message] of the judge after one frame of `lights`.
static func _judge(lights: Array[Light3D]) -> Array:
	var root: Node3D = _scene(lights)
	var sampler: AcceptanceLightsSampler = AcceptanceLightsSampler.new()
	sampler.add_sample(_count(root))
	root.free()
	return _check().judge_sampler(sampler, {})


static func _in_front(count: int) -> Array[Light3D]:
	var lights: Array[Light3D] = []
	for index: int in count:
		lights.append(_omni(Vector3(index - 4.0, 0.0, -10.0)))
	return lights


static func _step(id: String) -> AcceptanceStep:
	var suites: Array[AcceptanceSuite] = AcceptanceSuite.load_named("m6")
	if suites.size() != 1 or suites[0].error != "":
		return null
	for found: AcceptanceStep in suites[0].steps:
		if found.id == id:
			return found
	return null


func test_eight_lights_in_view_pass() -> String:
	var verdict: Array = _judge(_in_front(8))
	if verdict[0] != AcceptanceReport.RESULT_PASS:
		return "8 lights: %s" % [verdict]
	return "" if str(verdict[1]).contains("most 8 in view (limit 8)") else "message: %s" % verdict[1]


func test_nine_lights_in_view_fail_naming_the_groups() -> String:
	var measurements: Dictionary = {}
	var root: Node3D = _scene(_in_front(9))
	var sampler: AcceptanceLightsSampler = AcceptanceLightsSampler.new()
	sampler.add_sample(_count(root))
	root.free()
	var verdict: Array = _check().judge_sampler(sampler, measurements)
	if verdict[0] != AcceptanceReport.RESULT_FAIL or not str(verdict[1]).contains("1 of 1 frames over the limit"):
		return "9 lights: %s" % [verdict]
	if str(measurements.get("lights_worst_frame")) != "Robots 9" or int(measurements.get("lights_max")) != 9:
		return "measurements: %s" % measurements
	return ""


func test_a_shadow_casting_robot_light_fails() -> String:
	var lights: Array[Light3D] = _in_front(2)
	lights[1].shadow_enabled = true
	var verdict: Array = _judge(lights)
	if verdict[0] != AcceptanceReport.RESULT_FAIL or not str(verdict[1]).contains("shadows from Robots/"):
		return "a robot light with shadows: %s" % [verdict]
	return "" if str(verdict[1]).contains("(OmniLight3D)") else "message: %s" % verdict[1]


func test_the_headlight_may_cast_shadows_and_is_listed() -> String:
	var headlight: Headlight = Headlight.new()
	headlight.shadow_enabled = true
	var lights: Array[Light3D] = _in_front(3)
	lights.append(headlight)
	var verdict: Array = _judge(lights)
	if verdict[0] != AcceptanceReport.RESULT_PASS:
		return "the headlight's shadows: %s" % [verdict]
	return "" if str(verdict[1]).contains("shadows: Robots/") and str(verdict[1]).contains("(Headlight)") \
		else "the headlight is not listed: %s" % verdict[1]


func test_lights_out_of_range_without_energy_or_hidden_are_not_counted() -> String:
	var dark: OmniLight3D = _omni(Vector3(0.0, 0.0, -10.0))
	dark.light_energy = 0.0
	var hidden: OmniLight3D = _omni(Vector3(1.0, 0.0, -10.0))
	hidden.visible = false
	var under_hidden: Node3D = Node3D.new()
	under_hidden.visible = false
	under_hidden.add_child(_omni(Vector3(2.0, 0.0, -10.0)))
	var behind: OmniLight3D = _omni(Vector3(0.0, 0.0, 20.0), 5.0)
	var beside: SpotLight3D = SpotLight3D.new()
	beside.spot_range = 3.0
	beside.position = Vector3(60.0, 0.0, -10.0)
	var behind_but_reaching: OmniLight3D = _omni(Vector3(0.0, 0.0, 4.0), 10.0)
	var lit_spot: SpotLight3D = SpotLight3D.new()
	lit_spot.position = Vector3(0.0, 2.0, -30.0)
	var root: Node3D = _scene([dark, hidden, behind, beside, behind_but_reaching, lit_spot] as Array[Light3D])
	root.add_child(under_hidden)
	var found: Dictionary = _count(root)
	root.free()
	if int(found["count"]) != 2:
		return "counted %d lights, want the spot ahead and the omni whose range reaches the view: %s" % [
			found["count"], found]
	return ""


func test_lights_in_another_world_are_not_counted() -> String:
	var root: Node3D = _scene(_in_front(2))
	var panel: SubViewport = SubViewport.new()
	panel.own_world_3d = true
	panel.add_child(_omni(Vector3(0.0, 0.0, -10.0)))
	root.add_child(panel)
	var found: Dictionary = _count(root)
	root.free()
	return "" if int(found["count"]) == 2 else "counted %s" % [found]


func test_max_p95_and_the_worst_frame_over_many_frames() -> String:
	var sampler: AcceptanceLightsSampler = AcceptanceLightsSampler.new()
	for count: int in [3, 5, 5, 4, 6, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 7]:
		sampler.add_sample({"count": count, "groups": {"Bolts": count - 1, "Headlight": 1},
			"shadows": [] as Array[String], "bad_shadows": [] as Array[String]})
	sampler.add_sample({"count": 7, "groups": {"Later": 7}, "shadows": [] as Array[String],
		"bad_shadows": [] as Array[String]})
	if sampler.most() != 7 or sampler.p95() != 7 or sampler.worst_index != 19:
		return "most %d, p95 %d, worst %d" % [sampler.most(), sampler.p95(), sampler.worst_index]
	var text: String = _check().groups_text(sampler.worst_groups)
	return "" if text == "Bolts 6, Headlight 1" else "worst frame: %s" % text


func test_the_data_file_holds_the_gfx4_limit() -> String:
	var sampler: AcceptanceLightsSampler = AcceptanceLightsSampler.new()
	var problem: String = sampler.read_data(FileAccess.get_file_as_string(AcceptanceLightsSampler.DATA_FILE))
	if problem != "":
		return problem
	if sampler.max_lights != 8 or sampler.shadow_classes != ALLOWED or sampler.seconds != 60.0:
		return "read %d, %s, %s" % [sampler.max_lights, sampler.shadow_classes, sampler.seconds]
	# #1592 brought the count under the limit, so no open cap issue is named.
	return "" if sampler.cap_issue == 0 else "the file still names cap issue #%d" % sampler.cap_issue


func test_a_failure_names_the_cap_issue() -> String:
	var root: Node3D = _scene(_in_front(9))
	var sampler: AcceptanceLightsSampler = AcceptanceLightsSampler.new()
	sampler.cap_issue = 1592
	sampler.add_sample(_count(root))
	root.free()
	var verdict: Array = _check().judge_sampler(sampler, {})
	return "" if str(verdict[1]).contains("over the limit (the cap is #1592)") else "message: %s" % verdict[1]


func test_a_bad_data_file_is_refused() -> String:
	var cases: Dictionary = {
		"": "not a JSON object",
		"{\"max_dynamic_lights\": 8, \"shadow_classes\": []}": "needs seconds",
		"{\"max_dynamic_lights\": 8.5, \"shadow_classes\": [], \"seconds\": 60}": "whole number",
		"{\"max_dynamic_lights\": 8, \"shadow_classes\": [3], \"seconds\": 60}": "list of class names",
		"{\"max_dynamic_lights\": 8, \"shadow_classes\": [], \"seconds\": 0}": "seconds must be",
		"{\"max_dynamic_lights\": 8, \"shadow_classes\": [], \"seconds\": 60, \"x\": 1}": "unknown key x",
		"{\"max_dynamic_lights\": 8, \"shadow_classes\": [], \"seconds\": 60, \"cap_issue\": -2}": "cap_issue must be",
	}
	for text: String in cases:
		var problem: String = AcceptanceLightsSampler.new().read_data(text)
		if not problem.contains(str(cases[text])):
			return "%s: got '%s'" % [text, problem]
	return ""


func test_the_m6_step_flies_the_stress_scene_looped_without_a_hash() -> String:
	var step: AcceptanceStep = _step("lights_in_view")
	if step == null:
		return "suites/m6 has no lights_in_view step"
	if step.level != "stress" or step.replay_path != STRESS_REPLAY or not step.loop_replay:
		return "the step flies %s %s, loop %s" % [step.level, step.replay_path, step.loop_replay]
	if step.has_check(AcceptanceStep.CHECK_FINAL_HASH) or not step.has_check(AcceptanceLightsSampler.CHECK) \
			or not step.has_check("stress_scene"):
		return "the step's checks: %s" % [step.checks]
	return ""


func test_on_the_headset_the_loop_lasts_the_data_files_seconds() -> String:
	var step: AcceptanceStep = _step("lights_in_view")
	if step == null:
		return "no step"
	var on_headset: AcceptanceLightsSampler = AcceptanceLightsSampler.for_step(step, true)
	var elsewhere: AcceptanceLightsSampler = AcceptanceLightsSampler.for_step(step, false)
	if on_headset == null or on_headset.problem != "" or elsewhere == null:
		return "no sampler for the step"
	if AcceptanceLoopReplay.keeps_flying(step, null, elsewhere):
		return "off the headset the replay flies on past its end"
	for frame: int in 5399:
		on_headset.add_frame(1.0 / 90.0)
	if not AcceptanceLoopReplay.keeps_flying(step, null, on_headset):
		return "the loop stopped before 60 s"
	on_headset.add_frame(1.0 / 90.0)
	on_headset.add_frame(1.0 / 90.0)
	return "" if not AcceptanceLoopReplay.keeps_flying(step, null, on_headset) else "the loop outlasts 60 s"
