extends RefCounted

## Six base checks take their pictures after the frames that changed the scene
## have been drawn (#2834, DEV-6, CRW-2). Taken inside the changing frame, the
## Logbook billboard was black and the words on the hangar door were missing.
##
## Each check must work over drawn frames (`AcceptanceDrawnBase`), and every
## function that photographs must be one of its steps, with nothing before the
## picture that changes the scene, itself or through a function of the file.

const STORY: GDScript = preload("res://tests/test_story_pictures_drawn.gd")
const CHECK_FILE: String = "res://acceptance/checks/%s_check.gd"
const CHECKS: Array[String] = ["crew_ranks", "base_ship", "base_launch", "door_first_mine", "door_three_shafts", "hub_room"]
## Where the door checks' picture step is.
const DOOR_STEP: String = "LAUNCH_CHECK.shoot_door.bind("
const PICTURE: String = "_view("
## Calls that change what is drawn: frames flown, a station or button used, the
## ship's canopy, the crowd, the base opened or closed.
const CHANGES: Array[String] = ["_frame(", "_tap(", "lose_run(", "judge_open_room(", "arrive(", "wait_for_arrival(",
	"wait_opened(", "choose_station(", ".press(", "set_waiting(", "redraw(", "HubRoomShip.follow(", "settle(", ".seat(",
	"open_for(", ".close()"]


func test_the_six_checks_work_over_drawn_frames() -> String:
	for check: String in CHECKS:
		if not AcceptanceCheckFiles.frame_work().has(check):
			return "%s photographs in the frame that changes the scene: %s" % [check, AcceptanceCheckFiles.problem()]
	return ""


func test_no_check_photographs_in_the_frame_it_changed_the_scene() -> String:
	for check: String in CHECKS:
		var source: String = FileAccess.get_file_as_string(CHECK_FILE % check)
		if not source.contains(PICTURE) and source.contains(DOOR_STEP):
			continue  # Its only picture is base_launch's step, judged there.
		var problem: String = picture_problem(source)
		if problem != "":
			return "%s: %s" % [check, problem]
	return ""


## The lint itself, on made-up checks.
func test_a_picture_after_a_change_in_the_same_frame_is_caught() -> String:
	var picture: String = "\tLAYOUT_CHECK._view(base.runner, room)\n"
	var good: String = picture_problem(_source(picture + "\t_wear(base)\n"))
	if good != "":
		return "a picture before the change was refused: %s" % good
	var cases: Dictionary[String, String] = {
		_source("\thub.stations.redraw()\n" + picture): "redraw(",
		_source("\t_wear(base)\n" + picture): "HubRoomShip.follow(",
		_source(picture, "_other"): "not a step",
		_source(""): "no picture",
	}
	for source: String in cases:
		if not picture_problem(source).contains(cases[source]):
			return "'%s' was due, not '%s', for:\n%s" % [cases[source], picture_problem(source), source]
	return ""


## What is wrong with how `source` takes its pictures, or "".
static func picture_problem(source: String) -> String:
	var bodies: Dictionary[String, String] = STORY._functions(source)
	var steps: PackedStringArray = _steps(str(bodies.get("_start", "")))
	var pictures: int = 0
	for name: String in bodies:
		var at: int = bodies[name].find(PICTURE)
		if at < 0:
			continue
		pictures += 1
		if not steps.has(name):
			return "%s photographs but is not a step, so no frame is drawn before it" % name
		var change: String = _change_in(bodies[name].substr(0, at), bodies, [name])
		if change != "":
			return "%s calls %s before its picture, in the same frame" % [name, change]
	return "" if pictures > 0 else "it takes no picture"


## The first of `CHANGES` that `code` calls, or that a function of `bodies` it calls does; or "".
static func _change_in(code: String, bodies: Dictionary[String, String], seen: Array[String]) -> String:
	for change: String in CHANGES:
		if code.contains(change):
			return change
	for name: String in bodies:
		if not seen.has(name) and RegEx.create_from_string("(?<![\\w.])%s\\(" % name).search(code) != null:
			seen.append(name)
			var found: String = _change_in(bodies[name], bodies, seen)
			if found != "":
				return found
	return ""


## The functions `_start` binds as steps; what it leaves for the step's end is none.
static func _steps(start: String) -> PackedStringArray:
	var names: PackedStringArray = []
	for found: RegExMatch in RegEx.create_from_string("(?<!on_end\\()\\b(\\w+)\\.bind\\(").search_all(start):
		names.append(found.get_string(1))
	return names


static func _source(body: String, name: String = "_shot") -> String:
	return "static func _start(step, runner, frames) -> void:\n" \
		+ "\tbase.run(frames, [_shot.bind(base)] as Array[Callable])\n\n\n" \
		+ "static func _wear(base) -> String:\n\tHubRoomShip.follow(ship)\n\treturn \"\"\n\n\n" \
		+ "static func %s(base) -> String:\n%s\treturn \"\"\n" % [name, body]
