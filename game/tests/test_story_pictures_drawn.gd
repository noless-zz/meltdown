extends RefCounted

## The `dig_ends`, `leave_story` and `run_place` pictures are taken after the
## frames that changed the scene have been drawn (#2804, DEV-6, RUN-1). Taken
## inside the changing frame, the DEPTH readout had no letters, the gauge stood
## where the last drawn frame left it and the panels showed one blank card.
##
## Each check must work over drawn frames (`AcceptanceDrawnBase`), every
## function that photographs must be one of the steps given to `run`, so drawn
## frames come before it, and inside it nothing may change the scene before the
## picture is taken.

const CHECK_FILES: Dictionary[String, String] = {
	"dig_ends": "res://acceptance/checks/dig_ends_check.gd",
	"leave_story": "res://acceptance/checks/leave_story_check.gd",
	"run_place": "res://acceptance/checks/run_place_check.gd",
}
## Calls that change what is drawn: a frame flown, the choice opened or closed, the base opened.
const CHANGES: Array[String] = ["_frame(", "open_choice(", "open_panel(", ".close()", "open_for("]
const PICTURE: String = "photograph("
## The pictures each check saves: ten in all.
const PICTURES: Dictionary[String, int] = {"dig_ends": 2, "leave_story": 6, "run_place": 2}


func test_the_three_checks_work_over_drawn_frames() -> String:
	for check: String in CHECK_FILES:
		if not AcceptanceCheckFiles.frame_work().has(check):
			return "%s photographs in the frame that changes the scene: %s" % [check, AcceptanceCheckFiles.problem()]
	return ""


func test_no_check_photographs_in_the_frame_it_changed_the_scene() -> String:
	for check: String in CHECK_FILES:
		var problem: String = picture_problem(FileAccess.get_file_as_string(CHECK_FILES[check]))
		if problem != "":
			return "%s: %s" % [check, problem]
	return ""


func test_each_check_saves_its_pictures() -> String:
	for check: String in CHECK_FILES:
		var found: int = FileAccess.get_file_as_string(CHECK_FILES[check]).count(PICTURE)
		if found != PICTURES[check]:
			return "%s takes %d pictures, not %d" % [check, found, PICTURES[check]]
	return ""


## The lint itself: a frame flown before the picture, or a picture taken in a
## function that is not a step, is caught.
func test_a_picture_after_a_change_in_the_same_frame_is_caught() -> String:
	var good: String = _source("\tbase.measured[\"a\"] = LOOK_CHECK.photograph(base.runner, \"a\")\n\tLOOK_CHECK._frame(main, {})\n")
	if picture_problem(good) != "":
		return "a picture before the change was refused: %s" % picture_problem(good)
	var flown: String = _source("\tLOOK_CHECK._frame(main, {})\n\tLOOK_CHECK.photograph(base.runner, \"a\")\n")
	if not picture_problem(flown).contains("_frame("):
		return "a frame flown before the picture was not caught: '%s'" % picture_problem(flown)
	var closed: String = _source("\tchoice.close()\n\tLOOK_CHECK.photograph(base.runner, \"a\")\n")
	if not picture_problem(closed).contains(".close()"):
		return "the choice closed before the picture was not caught: '%s'" % picture_problem(closed)
	var hidden: String = _source("\tLOOK_CHECK.photograph(base.runner, \"a\")\n", "_other")
	if not picture_problem(hidden).contains("not a step"):
		return "a picture outside the steps was not caught: '%s'" % picture_problem(hidden)
	return ""


## What is wrong with how `source` takes its pictures, or "".
static func picture_problem(source: String) -> String:
	var steps: PackedStringArray = _steps(source)
	if steps.is_empty():
		return "no steps are given to AcceptanceDrawnBase.run"
	var bodies: Dictionary[String, String] = _functions(source)
	for name: String in bodies:
		var body: String = bodies[name]
		var at: int = body.find(PICTURE)
		if at < 0:
			continue
		if not steps.has(name):
			return "%s photographs but is not a step, so no frame is drawn before it" % name
		for change: String in CHANGES:
			var changed: int = body.find(change)
			if changed >= 0 and changed < at:
				return "%s calls %s before its picture, in the same frame" % [name, change]
	return ""


## The names of the functions bound in the list given to `base.run`.
static func _steps(source: String) -> PackedStringArray:
	var names: PackedStringArray = []
	var at: int = source.find("base.run(")
	if at < 0:
		return names
	var list: String = source.substr(at, source.find("as Array[Callable]", at) - at)
	var regex: RegEx = RegEx.create_from_string("(\\w+)\\.bind\\(")
	for found: RegExMatch in regex.search_all(list):
		names.append(found.get_string(1))
	return names


## Each `static func`'s body by name.
static func _functions(source: String) -> Dictionary[String, String]:
	var bodies: Dictionary[String, String] = {}
	var name: String = ""
	for line: String in source.split("\n"):
		if line.begins_with("static func "):
			name = line.trim_prefix("static func ").get_slice("(", 0)
			bodies[name] = ""
		elif line != "" and not line.begins_with("\t") and not line.begins_with(" "):
			name = ""
		elif name != "":
			bodies[name] += line + "\n"
	return bodies


static func _source(body: String, name: String = "_shot") -> String:
	return "static func _start(step, runner, frames) -> void:\n" \
		+ "\tbase.run(frames, [_shot.bind(base)] as Array[Callable])\n\n\n" \
		+ "static func %s(base) -> String:\n%s\treturn \"\"\n" % [name, body]
