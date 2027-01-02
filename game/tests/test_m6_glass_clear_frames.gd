extends RefCounted

## The m6 `glass_clear` step over its frames (#3407, DEV-6, CMF-8, ARC-3): each preset's
## cockpit has stood for a frame before it is drawn, so its glass is in the picture, and
## the step notices glass that is missing or twice as dark. `Renderer` stands in for the
## real one, which draws nothing headless.

const STEP_ID: String = "glass_clear"
const SCRATCH: String = "user://meltdown_test_glass_clear_frames"
const FRAME_LIMIT: int = 20000
const PRESETS: Array[int] = [1, 2, 3, 4]


## Draws a ramp of grey, seen through the glass the scene had as the last frame ended.
class Renderer extends RefCounted:
	var comfort: ComfortWiring = null
	## The presets whose glass is drawn letting through half the light it should, and not at all.
	var dark: Array[int] = []
	var missing: Array[int] = []
	## For each picture, the preset whose cockpit stood in it, or 0.
	var pictures: Array[int] = []
	var _stood: int = 0

	func frame_ended() -> void:
		_stood = comfort.cockpit_frame.part("Solid").get_instance_id()

	func grab() -> Variant:
		var there: bool = comfort.cockpit_frame.part("Solid").get_instance_id() == _stood
		pictures.append(comfort.number if there else 0)
		var glass: MultiMeshInstance3D = comfort.cockpit_frame.part("Glass")
		var through: Vector3 = Vector3.ONE
		if there and glass.visible and not missing.has(comfort.number):
			through = (glass.material_override as ShaderMaterial).get_shader_parameter("filter_color")
			through *= 0.5 if dark.has(comfort.number) else 1.0
		var image: Image = Image.create_empty(64, 64, false, Image.FORMAT_RGB8)
		for x: int in 64:
			var grey: float = lerpf(0.1, 0.5, x / 63.0)
			var seen: Color = Color(grey, grey, grey).srgb_to_linear()
			image.fill_rect(Rect2i(x, 0, 1, 64), Color(seen.r * through.x, seen.g * through.y, seen.b * through.z).linear_to_srgb())
		return image


## A flown step, kept until `done`.
class Flight extends RefCounted:
	var renderer: Renderer = Renderer.new()
	var runner: AcceptanceRunner = AcceptanceRunner.new()
	var before: int = 0

	func _init() -> void:
		var suite: AcceptanceSuite = AcceptanceSuite.load_named("m6")[0]
		suite.steps = suite.steps.filter(func(step: AcceptanceStep) -> bool: return step.id == STEP_ID)
		runner.quit_callback = func(_code: int) -> void: pass
		var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
		main.get_node("XRRig").call("build")
		main.call("_ready")
		runner.setup(main, [suite] as Array[AcceptanceSuite], null)
		runner.screenshots.dir = SCRATCH
		runner.screenshots.grab = renderer.grab
		renderer.comfort = main.get("comfort")
		before = renderer.comfort.number

	## Runs until the step is over or `enough` says so.
	func fly(enough: Callable = Callable()) -> void:
		for frame: int in FRAME_LIMIT:
			if runner.finished or (enough.is_valid() and enough.call()):
				return
			runner.process_frame()
			renderer.frame_ended()

	func message() -> String:
		return "\n".join(runner.messages)

	func done() -> void:
		for path: String in runner.report_paths:
			DirAccess.remove_absolute(path)
		runner.main.free()
		runner.free()
		var folder: String = SCRATCH.path_join(STEP_ID)
		for file: String in DirAccess.get_files_at(folder):
			DirAccess.remove_absolute(folder.path_join(file))
		DirAccess.remove_absolute(folder)
		DirAccess.remove_absolute(SCRATCH)


func test_each_cockpit_stood_before_both_its_pictures_and_shipped_glass_passes() -> String:
	var flight: Flight = Flight.new()
	flight.fly()
	var problem: String = ""
	if flight.renderer.pictures != [1, 1, 2, 2, 3, 3, 4, 4]:
		problem = "the cockpits in the pictures are %s" % [flight.renderer.pictures]
	elif flight.runner.reports.is_empty() or not flight.runner.reports[0].passed():
		problem = flight.message()
	elif flight.renderer.comfort.number != flight.before:
		problem = "the step left preset %d, not %d" % [flight.renderer.comfort.number, flight.before]
	else:
		var measured: Dictionary = flight.runner.reports[0].steps[0]["measurements"]
		for number: int in PRESETS:
			var pair: Dictionary = measured.get("preset_%d" % number, {})
			if float(pair.get("glass_seen", 0.0)) <= 0.0 or not FileAccess.file_exists(str(pair.get("shot_on", ""))) \
					or not FileAccess.file_exists(str(pair.get("shot_off", ""))):
				problem = "preset %d noted %s" % [number, pair]
	flight.done()
	return problem


func test_glass_twice_as_dark_or_not_drawn_fails_the_step_and_is_named() -> String:
	var flight: Flight = Flight.new()
	flight.renderer.dark = [1, 3]
	flight.renderer.missing = [4]
	flight.fly()
	var passed: bool = flight.runner.reports.is_empty() or flight.runner.reports[0].passed()
	var said: String = str(flight.runner.reports[0].steps[0]["message"]) if not passed else flight.message()
	flight.done()
	if passed:
		return "the step did not fail: %s" % said
	var unseen: String = "its glass changes no pixel"
	for number: int in PRESETS:
		var part: String = said.get_slice("preset %d " % number, 1).get_slice(";", 0) if said.contains("preset %d " % number) else ""
		if (part == "") != (number == 2) or part.contains(unseen) != (number == 4):
			return "of preset %d it says \"%s\" in: %s" % [number, part, said]
	return ""


func test_a_step_cut_short_puts_the_preset_back() -> String:
	var flight: Flight = Flight.new()
	flight.fly(func() -> bool: return flight.renderer.pictures.size() == 2)
	var during: int = flight.renderer.comfort.number
	flight.runner.frame_hook().end()
	var after: int = flight.renderer.comfort.number
	var before: int = flight.before
	flight.done()
	if during == before:
		return "the step was not cut short on another preset; the test shows nothing"
	return "" if after == before else "preset %d is left, not %d" % [after, before]
