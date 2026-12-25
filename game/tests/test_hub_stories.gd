extends "res://tests/hub_story_checks.gd"

## The miners' stories shown at the home base (#2939; CRW-5, CMF-3, CMF-8,
## PRF-1): pointing at a miner or standing by him shows his own words, one sign
## at a time, readable where it opens, in the tavern and never behind its wall.
## The same in a full hall is `test_hub_stories_hall.gd`'s.

## Before the doorway in the main room, facing it: the Crew's place until #3065.
const BY_THE_DOORWAY: Vector3 = Vector3(-2.25, 0.0, 1.3)


func _doorway_eye() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, deg_to_rad(90.0)), BY_THE_DOORWAY)


func test_the_shipped_look_is_read_and_a_fault_is_named() -> String:
	var text: String = FileAccess.get_file_as_string(HubStoryLook.DEFAULT_FILE)
	var look: HubStoryLook = HubStoryLook.parse_json(text)
	if look.error != "":
		return look.error
	if not is_equal_approx(look.cap_height_ratio, float(HubScreenLook.load_file()["cap_height_ratio"])):
		return "the sign and the screens measure letters differently"
	for key: String in HubStoryLook.RANGES.keys() + HubStoryLook.COLOR_KEYS:
		var data: Dictionary = JSON.parse_string(text)
		data[key] = "no"
		if not HubStoryLook.parse_json(JSON.stringify(data)).error.contains(key):
			return "a bad %s is not named" % key
	return ""


func test_from_the_doorway_pointing_shows_that_miners_own_story() -> String:
	_make(4)
	var eye: Transform3D = _doorway_eye()
	var expected: Array[String] = CrewStories.shipped(_roles()).of_crew(_profile)
	var told: int = 0
	for i: int in 4:
		_stories.hide()
		_rest(eye, _look(_hand(eye), _stories.finder.chest(i)))
		if _stories.shown < 0:
			continue
		told += 1
		if _stories.shown != i or _stories.sign.words() != expected[i] or expected[i] == "":
			return _done("pointing at miner %d shows %d: \"%s\"" % [i, _stories.shown, _stories.sign.words()])
		var problem: String = _sign_problem(eye.origin)
		if problem != "":
			return _done("miner %d: %s" % [i, problem])
	return _done("" if told >= 2 else "only %d of 4 miners can be asked from the doorway" % told)


func test_standing_by_a_miner_shows_his_story_and_walking_off_ends_it() -> String:
	_make(4)
	var at: Vector2 = _room.crowd.spots[1]
	var eye: Transform3D = _look(Vector3(at.x + 0.8, 0.0, at.y), Vector3(at.x, 0.0, at.y))
	_rest(eye, null, 0.2)
	if _stories.sign.visible:
		return _done("the story shows before the pilot has stopped")
	_rest(eye, null)
	if _stories.shown != 1:
		return _done("standing by miner 1 shows %d" % _stories.shown)
	var problem: String = _sign_problem(eye.origin)
	if problem != "":
		return _done(problem)
	_rest(_look(eye.origin, eye.origin + Vector3.RIGHT), null, FRAME)
	if _stories.sign.visible:
		return _done("the story stays with the pilot's back to the miner")
	_rest(eye, null)
	_rest(eye.translated(Vector3(1.0, 0.0, 0.0)), null, FRAME)
	return _done("" if not _stories.sign.visible else "the story stays when the pilot walks off")


func test_pointing_wins_over_standing_close_and_gives_way_again() -> String:
	_make(4)
	var at: Vector2 = _room.crowd.spots[1]
	var eye: Transform3D = _look(Vector3(at.x + 0.8, 0.0, at.y), Vector3(at.x, 0.0, at.y))
	_rest(eye, null)
	_rest(eye, _look(_hand(eye), _stories.finder.chest(0)))
	if _stories.shown != 0 or _stories.sign.words() != _stories.told[0]:
		return _done("pointing at miner 0 beside miner 1 shows %d" % _stories.shown)
	_rest(eye, null)
	return _done("" if _stories.shown == 1 else "the hand down, %d shows" % _stories.shown)


func test_a_miner_without_a_story_shows_nothing() -> String:
	_make(4)
	_stories.told[1] = ""
	_stories.told.resize(3)
	var eye: Transform3D = _doorway_eye()
	for i: int in [1, 3]:
		_rest(eye, _look(_hand(eye), _stories.finder.chest(i)))
		var at: Vector2 = _room.crowd.spots[i]
		_rest(_look(Vector3(at.x + 0.8, 0.0, at.y), Vector3(at.x, 0.0, at.y)), null)
		if _stories.sign.visible:
			return _done("miner %d has no story and shows \"%s\"" % [i, _stories.sign.words()])
	return _done("")
