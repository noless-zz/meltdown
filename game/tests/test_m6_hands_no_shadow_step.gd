extends RefCounted

## The m6 `hands_no_shadow` step (#3153, GFX-4, DEV-6, decision record 0005):
## in the `m6/hands` part, run through the acceptance runner on the real scene
## after a flight, and its judge against rigs that must fail.

const SUITE_PATH: String = "res://acceptance/suites/m6.json"
const CHECK: GDScript = preload("res://acceptance/checks/hands_no_shadow_check.gd")
const FRAME_LIMIT: int = 2000


func test_the_judge_names_a_caster_an_empty_hand_and_a_lamp_without_shadows() -> String:
	var rig: Node = (load("res://xr/xr_rig.tscn") as PackedScene).instantiate()
	rig.call("build")
	var problem: String = CHECK.judge_rig(rig, {})
	var handle: MeshInstance3D = rig.get_node("RightHand/Controller/Handle") as MeshInstance3D
	handle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var got: String = CHECK.judge_rig(rig, {})
	if problem == "" and got != "1 nodes under RightHand cast a shadow, first Handle":
		problem = "with a casting handle: '%s'" % got
	handle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	(rig.get_node(NodePath(Headlight.NODE_NAME)) as Light3D).shadow_enabled = false
	if problem == "" and CHECK.judge_rig(rig, {}) == "":
		problem = "passed with a lamp that casts no shadow"
	(rig.get_node(NodePath(Headlight.NODE_NAME)) as Light3D).shadow_enabled = true
	for child: Node in rig.get_node("LeftHand").get_children():
		child.free()
	if problem == "" and CHECK.judge_rig(rig, {}) != "LeftHand has nothing drawn":
		problem = "passed with an empty left hand"
	rig.free()
	return problem if problem != "" or CHECK.judge_rig(null, {}) != "" else "passed without a rig"


func test_the_runner_passes_the_step() -> String:
	var suite: AcceptanceSuite = AcceptanceSuite.load_file(SUITE_PATH)
	var kept: Array[AcceptanceStep] = []
	for found: AcceptanceStep in suite.steps:
		if found.id == CHECK.CHECK:
			kept.append(found)
	if kept.size() != 1 or kept[0].checks[-1] != CHECK.CHECK:
		return "m6 has %d steps %s: %s" % [kept.size(), CHECK.CHECK, suite.error]
	suite.steps = kept
	var suites: Array[AcceptanceSuite] = [suite]
	var runner: AcceptanceRunner = AcceptanceRunner.new()
	runner.quit_callback = func(_code: int) -> void: pass
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	main.get_node("XRRig").call("build")
	main.call("_ready")
	runner.setup(main, suites, null)
	var frames: int = 0
	while not runner.finished and frames < FRAME_LIMIT:
		runner.process_frame()
		frames += 1
	var problem: String = ""
	if not runner.finished or runner.exit_code != AcceptanceRunner.EXIT_PASS or not runner.reports[0].passed():
		problem = "exit %d: %s" % [runner.exit_code, "\n".join(runner.messages)]
	elif int(runner.reports[0].steps[0]["measurements"].get("hand_nodes", 0)) < 14:
		problem = "measured %s" % runner.reports[0].steps[0]["measurements"]
	for path: String in runner.report_paths:
		DirAccess.remove_absolute(path)
	main.free()
	runner.free()
	return problem
