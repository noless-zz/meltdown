extends RefCounted

## Named screenshots while a check holds a pose (#1737, PLT-5, DEV-6): a
## check's request reaches the step's screenshot list under the step's name,
## the `control_label_poses` work holds each pose of `ControlLabelClearance`
## for one drawn frame and is screenshotted in it, the hands are put back, and
## where nothing is drawn both screenshots are listed as skipped.

const DIR: String = "user://test_acceptance_label_poses"
const SUITE: String = "t1737"
const STEP_ID: String = "controller_labels"
const CHECK: GDScript = preload("res://acceptance/checks/control_label_poses_check.gd")


static func _step() -> AcceptanceStep:
	var step: AcceptanceStep = AcceptanceStep.new()
	step.id = STEP_ID
	return step


static func _shots(grab: Callable) -> AcceptanceScreenshots:
	var shots: AcceptanceScreenshots = AcceptanceScreenshots.new()
	shots.grab = grab
	shots.dir = DIR
	shots.begin(SUITE, _step())
	return shots


static func _image() -> Variant:
	return Image.create(4, 4, false, Image.FORMAT_RGB8)


static func _clean() -> void:
	var folder: String = DIR.path_join(SUITE)
	if DirAccess.dir_exists_absolute(folder):
		for file: String in DirAccess.get_files_at(folder):
			DirAccess.remove_absolute(folder.path_join(file))
		DirAccess.remove_absolute(folder)
	if DirAccess.dir_exists_absolute(DIR):
		DirAccess.remove_absolute(DIR)


static func _scene_rig() -> Array:
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	var rig: Node = main.get_node("XRRig")
	rig.call("build")
	return [main, rig]


## Calls the hook's waiting callbacks as a frame drawn by the renderer would.
static func _draw_frames(hook: AcceptanceFrameHook, frames: int) -> void:
	for _frame: int in frames:
		hook.frame_drawn()
		hook.advance()


func test_named_request_reaches_the_list_with_the_step_name() -> String:
	var shots: AcceptanceScreenshots = _shots(_image)
	var entry: Dictionary = shots.take_named("resting_grip", true)
	var expected: String = DIR.path_join(SUITE).path_join("%s_resting_grip.png" % STEP_ID)
	var problem: String = ""
	if entry.get("path") != expected or not FileAccess.file_exists(expected):
		problem = "the request gave %s, expected a file at %s" % [entry, expected]
	elif shots.take_named("resting_grip", true) != entry:
		problem = "a second request for the same name took another screenshot"
	else:
		var listed: Array[Dictionary] = shots.finish_step()
		if listed.size() != 1 or listed[0].get("name") != "resting_grip" or listed[0].get("path") != expected:
			problem = "the step listed %s" % [listed]
		elif not shots.finish_step().is_empty():
			problem = "finish_step did not clear the named screenshots"
	_clean()
	return problem


func test_named_request_on_an_undrawn_frame_is_skipped() -> String:
	var shots: AcceptanceScreenshots = _shots(_image)
	var entry: Dictionary = shots.take_named("hands_close", false)
	var bad: Dictionary = shots.take_named("Hands Close", true)
	var listed: Array[Dictionary] = shots.finish_step()
	_clean()
	if entry.has("path") or not str(entry.get("skipped", "")).contains("no frame was drawn"):
		return "an undrawn frame gave %s" % entry
	if bad.has("path") or not bad.has("skipped"):
		return "a name that is no file name gave %s" % bad
	if listed.size() != 2 or listed[0].get("name") != "hands_close":
		return "the step listed %s" % [listed]
	return ""


func test_each_pose_is_held_for_a_drawn_frame_and_saved() -> String:
	var made: Array = _scene_rig()
	var rig: Node = made[1]
	var left: Node3D = rig.get_node("LeftHand") as Node3D
	var before: Transform3D = Transform3D(Basis.IDENTITY, Vector3(-0.3, -0.2, -0.1))
	left.transform = before
	var seen: Array[Transform3D] = []
	var shots: AcceptanceScreenshots = _shots(func() -> Variant:
		seen.append(left.transform)
		return _image())
	var hook: AcceptanceFrameHook = AcceptanceFrameHook.new()
	hook.draws = true
	var layout: Dictionary = ControlLabelLayout.load_file()
	var expected: Array[Transform3D] = []
	for pose: String in AcceptanceLabelPoses.POSES:
		ControlLabelClearance.place_hands(rig, layout, pose)
		expected.append(left.transform)
	left.transform = before
	var work: AcceptanceLabelPoses = AcceptanceLabelPoses.start(rig, hook, shots, layout)
	_draw_frames(hook, 4)
	var measurements: Dictionary = {}
	var verdict: Array = CHECK.judge(work, measurements)
	var listed: Array[Dictionary] = shots.finish_step()
	var problem: String = ""
	if verdict[0] != AcceptanceReport.RESULT_PASS:
		problem = "the check gave %s" % [verdict]
	elif seen.size() != 2 or not seen[0].is_equal_approx(expected[0]) or not seen[1].is_equal_approx(expected[1]):
		problem = "the hands were at %s when screenshotted, expected %s" % [seen, expected]
	elif listed.size() != 2:
		problem = "the step listed %s" % [listed]
	else:
		for index: int in listed.size():
			var name: String = ["resting_grip", "hands_close"][index]
			var path: String = DIR.path_join(SUITE).path_join("%s_%s.png" % [STEP_ID, name])
			if listed[index].get("name") != name or listed[index].get("path") != path or not FileAccess.file_exists(path):
				problem = "screenshot %d is %s, expected %s" % [index, listed[index], path]
	if problem == "" and (measurements.get("pose_screenshots", {}) as Dictionary).size() != 2:
		problem = "measurements are %s" % measurements
	hook.end()
	_clean()
	(made[0] as Node).free()
	return problem


func test_hands_are_put_back_after_the_poses_and_on_a_cut_short_step() -> String:
	var made: Array = _scene_rig()
	var rig: Node = made[1]
	var right: Node3D = rig.get_node("RightHand") as Node3D
	var before: Transform3D = Transform3D(Basis(Vector3.UP, 0.4), Vector3(0.25, -0.3, -0.2))
	right.transform = before
	var problem: String = ""
	var hook: AcceptanceFrameHook = AcceptanceFrameHook.new()
	hook.draws = true
	var work: AcceptanceLabelPoses = AcceptanceLabelPoses.start(rig, hook, _shots(_image))
	_draw_frames(hook, 4)
	if not work.done or not right.transform.is_equal_approx(before):
		problem = "after both poses the right hand is at %s, was %s" % [right.transform, before]
	hook.end()
	var short: AcceptanceFrameHook = AcceptanceFrameHook.new()
	short.draws = true
	var cut: AcceptanceLabelPoses = AcceptanceLabelPoses.start(rig, short, _shots(_image))
	_draw_frames(short, 1)
	short.end()  # The step timed out with the second pose held.
	if problem == "" and (cut.done or not right.transform.is_equal_approx(before)):
		problem = "a cut-short step left the right hand at %s, done %s" % [right.transform, cut.done]
	if problem == "" and CHECK.judge(cut, {})[0] != AcceptanceReport.RESULT_FAIL:
		problem = "a cut-short hold was not failed"
	_clean()
	(made[0] as Node).free()
	return problem


func test_headless_lists_both_skipped_and_the_check_is_skipped() -> String:
	var made: Array = _scene_rig()
	var hook: AcceptanceFrameHook = AcceptanceFrameHook.new()
	hook.draws = false
	var shots: AcceptanceScreenshots = _shots(_image)
	var work: AcceptanceLabelPoses = AcceptanceLabelPoses.start(made[1], hook, shots)
	for _frame: int in 4:
		hook.advance()
	var verdict: Array = CHECK.judge(work, {})
	var listed: Array[Dictionary] = shots.finish_step()
	hook.end()
	_clean()
	(made[0] as Node).free()
	if verdict[0] != AcceptanceReport.RESULT_SKIPPED:
		return "headless, the check gave %s" % [verdict]
	if listed.size() != 2 or listed[0].has("path") or listed[1].has("path") \
			or not listed[0].has("skipped") or not listed[1].has("skipped"):
		return "headless, the step listed %s" % [listed]
	return ""


func test_no_rig_is_skipped_not_passed() -> String:
	var hook: AcceptanceFrameHook = AcceptanceFrameHook.new()
	var work: AcceptanceLabelPoses = AcceptanceLabelPoses.start(null, hook, _shots(_image))
	var verdict: Array = CHECK.judge(work, {})
	return "" if verdict[0] == AcceptanceReport.RESULT_SKIPPED else "no rig gave %s" % [verdict]
