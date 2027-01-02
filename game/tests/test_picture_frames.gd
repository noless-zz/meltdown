extends RefCounted

## No acceptance step saves a picture in the frame that changed the scene (#3232, #3248,
## #3303; DEV-6, DEV-8, GFX-2): its words would be missing. `PictureFrameScan` reads the
## checks of every step of every suite. A step's `screenshot_at_ticks` are not its concern:
## for those the runner saves the last frame that was drawn.

const SUITES_DIR: String = "res://acceptance/suites"
## The checks left as they are, and why. One that no longer draws in the frame of a
## change must leave the list.
const LEFT: Dictionary[String, String] = {
	"coop_watch": "the frames it flies first only bring the picture of the mine to the room's screen; the menu opened a step before",
	"gate_lip": "walls and a gate; no words in view",
	"glass_clear": "its cockpit is missing whole, not only the words, and what it judges has to change with it: #3407",
	"guide_lights_brighter": "it changes the strips of light only, and saves no picture",
	"guide_lights_drawn": "it moves only the renderer's camera, and the mine has no words",
	"hazards_look": "rocks, a door and a fire; no words in view",
	"headlight_far_lights": "a wall and the lamp; no words in view",
	"launch_iris": "the iris fills the view and has no words; it opens over frames the check counts",
	"rock_soften": "it changes the walls' material only; the signs in the tunnel stood before",
	"ship_model": "the ship has no words; the cockpit's stood before",
	"skin_from_storage": "it changes the walls' skin only; the cockpit's words stood before",
	"tavern_triangles": "it stands miners and pilots in the tavern; the boards' words stood before",
	"tunnel_rings": "it moves only the renderer's camera, and the mine has no words",
	"wall_calm": "it changes the walls' material only; the cockpit's words stood before",
	"wall_centres": "a wall and its lights; no words in view",
}
const SCRATCH: String = "user://picture_frames_test"
const SCRATCH_CHECKS: Dictionary[String, String] = {
	"in_judge": "static func _judge(_s: AcceptanceStep, runner: AcceptanceRunner, _m: Dictionary) -> Array:
	return _each(func(file: String) -> String: return _shoot(runner, file))
static func _each(shoot: Callable) -> Array:
	return [shoot.call(\"a.png\")]
static func _shoot(runner: AcceptanceRunner, file: String) -> String:
	return AcceptancePicture.note(runner, \"m6\", file)",
	"in_one_step": "static func frame_work() -> Dictionary[String, Callable]:
	return {\"in_one_step\": _start}
static func _start(_s: AcceptanceStep, runner: AcceptanceRunner, frames: AcceptanceFrameHook) -> void:
	AcceptanceDrawnBase.begin(\"in_one_step\", runner, frames).run(frames, [_step.bind(runner)] as Array[Callable])
static func _step(runner: AcceptanceRunner) -> String:
	_fly(runner)
	return AcceptancePicture.note(runner, \"m6\", \"a.png\")
static func _fly(runner: AcceptanceRunner) -> void:
	runner.main.call(\"advance_frame\", 0.01)
static func _judge(_s: AcceptanceStep, _r: AcceptanceRunner, _m: Dictionary) -> Array:
	return []",
	"picture_first": "static func frame_work() -> Dictionary[String, Callable]:
	return {\"picture_first\": _start}
static func _start(_s: AcceptanceStep, runner: AcceptanceRunner, frames: AcceptanceFrameHook) -> void:
	_fly(runner)
	frames.next_drawn_frame(func(_drawn: bool, _at: int) -> void: _step(runner))
static func _step(runner: AcceptanceRunner) -> void:
	AcceptancePicture.note(runner, \"m6\", \"a.png\")
	_fly(runner)
static func _fly(runner: AcceptanceRunner) -> void:
	runner.main.call(\"advance_frame\", 0.01)
static func _judge(_s: AcceptanceStep, _r: AcceptanceRunner, _m: Dictionary) -> Array:
	return []",
}


func test_no_step_takes_its_picture_in_the_frame_of_the_change() -> String:
	var scan: PictureFrameScan = PictureFrameScan.new()
	var steps: Dictionary[String, String] = {}
	for file: String in DirAccess.get_files_at(SUITES_DIR):
		if not file.ends_with(".json"):
			continue
		var suite: AcceptanceSuite = AcceptanceSuite.load_file(SUITES_DIR.path_join(file))
		if suite.error != "":
			return "%s: %s" % [file, suite.error]
		for step: AcceptanceStep in suite.steps:
			for check: String in step.checks:
				if AcceptanceCheckFiles.judges().has(check) and not steps.has(check):
					steps[check] = "%s/%s" % [suite.name, step.id]
	var late: PackedStringArray = []
	for check: String in steps:
		var where: String = scan.found_in(check)
		if where != "" and not LEFT.has(check):
			late.append("%s (%s, in %s)" % [steps[check], check, where])
		elif where == "" and LEFT.has(check):
			return "%s no longer takes its picture in the frame of a change: take it off the list" % check
	for check: String in LEFT:
		if not steps.has(check):
			return "no step has the check %s, which is on the list" % check
	return "" if late.is_empty() else "the picture is taken in the frame of the change by %s" % ", ".join(late)


func test_the_scan_tells_a_picture_after_a_change_from_one_before_it() -> String:
	DirAccess.make_dir_recursive_absolute(SCRATCH)
	for check: String in SCRATCH_CHECKS:
		var out: FileAccess = FileAccess.open(SCRATCH.path_join(check + ".gd"), FileAccess.WRITE)
		out.store_string("extends RefCounted\nstatic func judges() -> Dictionary[String, Callable]:\n\treturn {\"%s\": _judge}\n%s\n" % [
			check, SCRATCH_CHECKS[check]])
		out.close()
	AcceptanceCheckFiles.use_dir(SCRATCH)
	var problem: String = AcceptanceCheckFiles.problem()
	var found: Dictionary[String, String] = {}
	if problem == "":
		var scan: PictureFrameScan = PictureFrameScan.new()
		for check: String in SCRATCH_CHECKS:
			found[check] = scan.found_in(check)
	AcceptanceCheckFiles.use_dir(AcceptanceCheckFiles.CHECKS_DIR)
	for check: String in SCRATCH_CHECKS:
		DirAccess.remove_absolute(SCRATCH.path_join(check + ".gd"))
	DirAccess.remove_absolute(SCRATCH)
	if problem != "":
		return problem
	var want: Dictionary[String, String] = {"in_judge": "its judge", "in_one_step": "_step of in_one_step.gd", "picture_first": ""}
	return "" if found == want else "the scan says %s, not %s" % [found, want]
