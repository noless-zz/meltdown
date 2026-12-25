extends RefCounted

## The miners' stories shown at the home base (#2939; CRW-5, CMF-3, CMF-8,
## PRF-1): pointing at a miner or standing by him shows his own words, one sign
## at a time, readable where it opens, in the tavern and never behind its wall.

const FRAME: float = 1.0 / 72.0
const ROLES: Array[String] = ["surveyor", "shield_tech", "cargo_rigger", "reactor_hand"]
## Before the doorway in the main room, facing it: the Crew's place until #3065.
const BY_THE_DOORWAY: Vector3 = Vector3(-2.25, 0.0, 1.3)

var _room: HubRoom = null
var _stories: HubStories = null
var _profile: Profile = null


func _make(count: int) -> void:
	_room = HubRoom.new()
	_stories = HubStories.for_room(_room)
	_profile = Profile.new()
	for i: int in count:
		_profile.crew.append({Profile.CREW_ID: "crew-%d" % (i + 1), Profile.CREW_ROLE: ROLES[i % ROLES.size()], Profile.CREW_RANK: 1})
	_room.seat_crew(CrewRoster.roles_of(_profile), CrewRoster.ranks_of(_profile))
	_stories.open(_profile, _roles())


static func _roles() -> CrewRoles:
	return CrewRoles.parse_json(FileAccess.get_file_as_string(CrewRoles.ROLES_FILE))


func _done(problem: String) -> String:
	_room.free()
	return problem


static func _look(from: Vector3, to: Vector3) -> Transform3D:
	return Transform3D(Basis.looking_at(to - from), from)


func _rest(eye: Transform3D, aim: Variant, seconds: float = 1.0) -> void:
	for i: int in ceili(seconds / FRAME):
		_stories.follow(eye, aim, FRAME)


func _doorway_eye() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, deg_to_rad(90.0)), BY_THE_DOORWAY)


## The hand of a pilot whose eye is at `eye`.
static func _hand(eye: Transform3D) -> Vector3:
	return eye * Vector3(0.2, -0.35, -0.3)


## What is wrong with the sign as read from `eye`, or "".
func _sign_problem(eye: Vector3) -> String:
	var sign: HubStorySign = _stories.sign
	var screen: Dictionary = HubScreenLook.load_file()
	var sizes: Array[Dictionary] = HubScreenMeasure.label_sizes(sign, _room, screen["cap_height_ratio"],
		screen["vertical_fov_deg"], screen["eye_height_px"])
	if not sign.visible or sizes.size() != 1:
		return "the sign shows %d labels" % sizes.size()
	var distance: float = eye.distance_to(sign.position)
	var deg: float = HubScreenMeasure.angle_deg(sizes[0]["cap_m"], distance)
	var px: float = HubScreenMeasure.pixels(sizes[0]["cap_m"], distance, screen["vertical_fov_deg"], screen["eye_height_px"])
	if deg < float(screen["min_text_deg"]) or px < float(screen["min_text_px"]):
		return "the letters are %.2f° and %.1f px at %.1f m" % [deg, px, distance]
	if sign.basis.z.normalized().dot((eye - sign.position).normalized()) < 0.999:
		return "the sign does not face the pilot"
	for corner: Vector2 in [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(-0.5, 0.5), Vector2(0.5, 0.5)]:
		var at: Vector3 = sign.transform * Vector3(corner.x * sign.size_m.x, corner.y * sign.size_m.y, 0.0)
		if not _stories.finder.sight.inside.has_point(at):
			return "a corner of the sign is out of the tavern at %s" % at
		if not _stories.finder.sight.clear(eye, at):
			return "the wall hides a corner of the sign at %s" % at
	var pointer: Node3D = sign.get_node("Pointer") as Node3D
	if pointer.visible:  # From the plate's edge to his side, as seen from the eye.
		var end: Vector3 = sign.transform * pointer.transform * Vector3(0.5, 0.0, 0.0)
		var chest: Vector3 = _stories.finder.chest(_stories.shown)
		if (end - eye).angle_to(chest - eye) > (sign.position - eye).angle_to(chest - eye) * 0.5:
			return "the sign's line does not lead to its miner"
	return ""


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


func test_nothing_shows_through_the_wall() -> String:
	_make(1000)
	var problem: String = ""
	var places: HubPlaces = HubPlaces.load_for(_room.spec)
	for p: int in places.places.size():
		var eye: Vector3 = places.eye(p).origin
		for i: int in range(0, 1000, 7):
			_stories.hide()
			var hand: Vector3 = eye + Vector3(0.0, -0.3, 0.0)
			_rest(_look(eye, _stories.finder.chest(i)), _look(hand, _stories.finder.chest(i)), 0.3)
			if _stories.sign.visible and not _stories.finder.sight.clear(hand, _stories.finder.chest(_stories.shown), HubTavernFinder.BODY_M) and problem == "":
				problem = "from %s the wall does not hide miner %d" % [places.places[p]["station"], _stories.shown]
			if _stories.sign.visible and problem == "":
				problem = _sign_problem(eye)
	return _done(problem)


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


func test_a_sweep_over_the_crowd_shows_nothing() -> String:
	_make(1000)
	var eye: Vector3 = Vector3(-3.3, 0.0, 0.7)
	for i: int in 60:  # Half round in 0.8 s.
		var facing: Vector3 = Vector3.LEFT.rotated(Vector3.UP, deg_to_rad(float(i) * 3.0 - 90.0))
		_stories.follow(_look(eye, eye + Vector3.RIGHT), _look(eye, eye + facing), FRAME)
		if _stories.sign.visible:
			return _done("a story shows in a sweep, at frame %d" % i)
	return _done("")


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


func test_a_walkers_sign_goes_with_him() -> String:
	_make(200)
	var crowd: HubTavernCrowd = _room.crowd
	var walker: HubTavernWalker = null
	var seat: Vector3 = Vector3.ZERO
	for i: int in 72 * 60:
		crowd.advance(FRAME, seat)
		for each: HubTavernWalker in crowd.walkers.list:
			if each.walking and each.way.size() > each.next + 3 and crowd.walkers.left[each.home] == 1:
				walker = each
		if walker != null:
			break
	if walker == null:
		return _done("nobody walks")
	var start: Vector2 = crowd.spots[walker.home]
	var eye: Vector3 = Vector3.ZERO
	for turn: int in 16:  # Somewhere 3 m off with nobody in between.
		var off: Vector2 = Vector2.from_angle(TAU * float(turn) / 16.0) * 3.0
		eye = Vector3(start.x + off.x, 0.0, start.y + off.y)
		if _stories.finder.sight.inside.has_point(eye) \
				and _stories.finder.pointed(eye, _stories.finder.chest(walker.home) - eye, eye, 8.0) == walker.home:
			break
	var first: Vector3 = Vector3.INF
	var last: Vector3 = Vector3.INF
	var jump: float = 0.0
	for i: int in 72:
		crowd.advance(FRAME, seat)
		_stories.follow(_look(eye, _stories.finder.chest(walker.home)), _look(eye, _stories.finder.chest(walker.home)), FRAME)
		if _stories.shown == walker.home and _stories.sign.visible:
			var problem: String = _sign_problem(eye)
			if problem != "":
				return _done(problem)
			jump = maxf(jump, _stories.sign.position.distance_to(last) if last != Vector3.INF else 0.0)
			last = _stories.sign.position
			if first == Vector3.INF:
				first = last
	if first == Vector3.INF:
		return _done("the walker's story never showed")
	var walked: float = start.distance_to(crowd.spots[walker.home])
	if walked < 0.3 or first.distance_to(last) < walked * 0.5:
		return _done("he walked %.2f m, his sign %.2f m" % [walked, first.distance_to(last)])
	return _done("" if jump < 0.1 else "the sign jumped %.2f m in a frame" % jump)


func test_the_whole_hall_finds_a_miner_in_time_and_a_place_for_each_sign() -> String:
	_make(1000)
	var problem: String = ""
	var most_usec: int = 0
	var shown: int = 0
	var none: int = 0
	for stand: Vector3 in [Vector3(-4.4, 0.0, 0.5), Vector3(-15.0, 0.0, -1.0), Vector3(-26.9, 0.0, -14.0), Vector3(-10.7, 0.0, 9.5)]:
		for turn: int in 72:
			var facing: Vector3 = Vector3.LEFT.rotated(Vector3.UP, TAU * float(turn) / 72.0) + Vector3.DOWN * 0.05
			var usec: int = 1000000
			for again: int in 5:  # The least of a few: the test shares its processor.
				var from: int = Time.get_ticks_usec()
				_stories.finder.pointed(stand, facing, stand, _stories._look.point_reach_m)
				_stories.finder.near(stand, facing, _stories._look.near_m, _stories._look.near_cone_deg)
				usec = mini(usec, Time.get_ticks_usec() - from)
			most_usec = maxi(most_usec, usec)
			_stories.hide()
			_rest(_look(stand, stand + facing), _look(stand, stand + facing), 0.6)
			if _stories.shown < 0:
				continue
			shown += 1
			if not _stories.sign.visible:
				none += 1
			elif problem == "":
				problem = _sign_problem(stand)
	print("  finding a miner among 1000: at most %d us; %d stories, %d without a place" % [most_usec, shown, none])
	if problem == "" and shown < 100:
		problem = "only %d of 288 aims into a full hall meet a miner" % shown
	if problem == "" and none > 0:
		problem = "%d of %d signs found no place" % [none, shown]
	if problem == "" and most_usec > 200:
		problem = "finding a miner takes %d us" % most_usec
	return _done(problem)


## The slow way, over every miner, agrees with the squares.
func test_the_squares_miss_nobody() -> String:
	_make(1000)
	for i: int in 72 * 40:
		_room.crowd.advance(FRAME, Vector3.ZERO)
	var finder: HubTavernFinder = _stories.finder
	var eye: Vector3 = Vector3(-15.0, 0.0, -1.0)
	for turn: int in 120:
		var facing: Vector3 = Vector3.LEFT.rotated(Vector3.UP, TAU * float(turn) / 120.0)
		var along: Vector2 = Vector2(facing.x, facing.z).normalized()
		var least: float = INF
		var first: int = -1
		for i: int in 1000:
			var to: Vector2 = _room.crowd.spots[i] - Vector2(eye.x, eye.z)
			if to.dot(along) > 0.0 and to.dot(along) <= 8.0 and absf(to.cross(along)) <= HubTavernFinder.BODY_M \
					and finder._top(i) > 1.2 and to.dot(along) < least:
				least = to.dot(along)
				first = i
		var found: int = finder.pointed(eye, facing, eye, 8.0)
		if first >= 0 and found != first and found != HubTavernFinder.NOBODY:
			return _done("turn %d finds miner %d, not %d" % [turn, found, first])
		if first >= 0 and found == HubTavernFinder.NOBODY:
			var chest: Vector3 = Vector3(eye.x + along.x * (least - 0.32), 0.0, eye.z + along.y * (least - 0.32))
			if not finder.sight.blocked(eye, chest):
				return _done("turn %d misses miner %d at %.1f m" % [turn, first, least])
	return _done("")
