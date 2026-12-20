extends RefCounted

## The fixed pictures kept with every build (#2590, DEV-6, DEV-8, GFX-1): the list names six steps
## the suites hold, each with a picture its step saves, and `--acceptance-pictures-only` leaves out
## only the drawing between pictures. `tools/test_release_pictures.sh` checks the scripts.

const LIST_FILE: String = "res://acceptance/release_pictures.json"
const STEPS: Array[String] = ["wall_centres", "wall_centres_g2", "base_layout", "cockpit_look", "tavern_crowd",
	"shaft_choice_look"]
const WALL_CHECK: GDScript = preload("res://acceptance/checks/wall_centres_check.gd")
const TAVERN_CHECK: GDScript = preload("res://acceptance/checks/tavern_crowd_check.gd")
const FLIGHT: String = "res://acceptance/replays/basic_flight.replay"
const FLIGHT_HASH: int = 861662111
const FRAME_LIMIT: int = 20000


static func _pictures() -> Array:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(LIST_FILE))
	return (data as Dictionary).get("pictures", []) if data is Dictionary else []


## The names `step` saves pictures under, after "<step>_".
static func _saved_by(step: AcceptanceStep) -> Array[String]:
	var names: Array[String] = []
	for tick: int in step.screenshot_ticks:
		names.append(str(tick))
	if step.has_check("wall_centres"):
		names.append_array(WALL_CHECK.CONDITIONS)
	if step.has_check("tavern_crowd"):
		for count: int in TAVERN_CHECK.COUNTS:
			names.append(str(count))
		names.append(TAVERN_CHECK.FULL_SHOT)
	# These two name their pictures in the code that saves them.
	if step.has_check("base_layout") and _source("base_layout").contains("\"%s_seat\" % step.id"):
		names.append("seat")
	if step.has_check("shaft_choice_look") and _source("shaft_choice_look").contains("\"%s_open.png\" % step_id"):
		names.append("open")
	return names


static func _source(check: String) -> String:
	return FileAccess.get_file_as_string("res://acceptance/checks/%s_check.gd" % check)


func test_the_list_names_six_steps_and_a_picture_each_saves() -> String:
	var found: Array[String] = []
	var names: Array[String] = []
	for entry: Dictionary in _pictures():
		var suites: Array[AcceptanceSuite] = AcceptanceSuite.load_named(entry["suite"])
		if AcceptanceSuite.unreadable(suites) != "":
			return AcceptanceSuite.unreadable(suites)
		var held: bool = false
		for step: AcceptanceStep in suites[0].steps:
			if step.id == entry["step"]:
				held = true
				if not _saved_by(step).has(entry["shot"]):
					return "step %s saves %s, not %s" % [step.id, _saved_by(step), entry["shot"]]
		if not held:
			return "suite %s has no step %s" % [entry["suite"], entry["step"]]
		if names.has(entry["name"]):
			return "two pictures are called %s" % entry["name"]
		names.append(entry["name"])
		found.append(entry["step"])
	return "" if found == STEPS else "the list names the steps %s" % [found]


func test_every_frame_is_drawn_unless_the_switch_is_given() -> String:
	if AcceptancePictureOnly.from_launch(PackedStringArray(["--acceptance=m6"])) != null:
		return "drawing is skipped without the switch"
	if AcceptancePictureOnly.from_launch(PackedStringArray(["--acceptance=m6", AcceptancePictureOnly.ARG])) == null:
		return "the switch does nothing"
	return ""


func test_only_the_second_before_a_picture_and_the_end_is_drawn() -> String:
	var lead: int = AcceptancePictureOnly.LEAD_TICKS
	var pictures: Array[int] = [700]
	var wanted: Dictionary[int, bool] = {0: false, 699 - lead: false, 700 - lead: true, 699: true, 700: false,
		2999 - lead: false, 3000 - lead: true, 3000: true}
	for tick: int in wanted:
		if AcceptancePictureOnly.draws(tick, 3000, pictures) != wanted[tick]:
			return "tick %d: drawn should be %s" % [tick, wanted[tick]]
	return ""


func test_skipping_the_drawing_flies_the_same_flight() -> String:
	var told: Array[bool] = []
	var runner: AcceptanceRunner = AcceptanceRunner.new()
	runner.quit_callback = func(_code: int) -> void: pass
	runner.screenshots = AcceptanceScreenshots.new()
	runner.screenshots.pictures_only = AcceptancePictureOnly.new()
	runner.screenshots.pictures_only.draw = func(on: bool) -> void: told.append(on)
	var suites: Array[AcceptanceSuite] = [AcceptanceSuite.parse_json(
		"{\"name\": \"t2590\", \"steps\": [{\"id\": \"fly\", \"replay\": \"%s\", \"checks\": [\"final_hash\"], \"expected_hash\": %d}]}" % [
		FLIGHT, FLIGHT_HASH])]
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	runner.setup(main, suites, null)
	var frames: int = 0
	while not runner.finished and frames < FRAME_LIMIT:
		runner.process_frame()
		frames += 1
	var code: int = runner.exit_code
	var text: String = "\n".join(runner.messages)
	for path: String in runner.report_paths:
		DirAccess.remove_absolute(path)
	main.free()
	runner.free()
	if code != AcceptanceRunner.EXIT_PASS:
		return "the flight did not end on its hash: %s" % text
	if not told.has(false):
		return "every frame was drawn"
	return "" if told[-1] else "the drawing stayed off after the step"
