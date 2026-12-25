extends RefCounted

## Where the miners' stories may show at the home base (#2939; CRW-5, CMF-8),
## judged without asking the code that decides it: a miner who has walked off is
## found where he is now, the wall beside the tavern's doorway hides everybody
## behind it, and no story stays while the game is paused or a station is in use.
## What a story looks like is `test_hub_stories.gd`'s.

const Stories := preload("res://tests/test_hub_stories.gd")
const Stations := preload("res://tests/test_hub_stations.gd")
const FRAME: float = 1.0 / 72.0
const REST_S: float = 1.0
## This far from his own place a walker is in none of the squares round it that
## the aims below look into.
const WALKED_OFF_M: float = 4.0
## The main room's left wall and the doorway in it, from `data/hub/room.json`.
## Written out here, so the wall is not judged by `HubTavernSight`'s own numbers.
const WALL_X: float = -3.5
const DOOR_FROM_Z: float = 0.1
const DOOR_TO_Z: float = 1.3
const DOOR_ID: String = "tavern_doorway"
## Farther from the doorway's edge than half a miner: nothing of him shows through it.
const BEHIND_M: float = 0.5
## Before the doorway in the main room, where the Crew's console was read until #3065.
const BY_THE_DOORWAY: Vector3 = Vector3(-2.25, 0.0, 1.3)
## Past the wall and its frame, inside the tavern.
const INSIDE_X: float = -3.75

var _room: HubRoom = null
var _stories: HubStories = null


func _make(count: int) -> void:
	_room = HubRoom.new()
	_stories = HubStories.for_room(_room)
	var profile: Profile = _crew(count)
	_room.seat_crew(CrewRoster.roles_of(profile), CrewRoster.ranks_of(profile))
	_stories.open(profile, Stories._roles())


static func _crew(count: int) -> Profile:
	var profile: Profile = Profile.new()
	for i: int in count:
		profile.crew.append({Profile.CREW_ID: "crew-%d" % (i + 1), Profile.CREW_ROLE: Stories.ROLES[i % Stories.ROLES.size()], Profile.CREW_RANK: 1})
	return profile


func _done(problem: String) -> String:
	_room.free()
	return problem


## The miner whose story shows after a rest with this eye and aim.
func _asked(eye: Transform3D, aim: Variant) -> int:
	_stories.hide()
	for i: int in ceili(REST_S / FRAME):
		_stories.follow(eye, aim, FRAME)
	return _stories.shown


func test_a_miner_who_has_walked_off_tells_his_story_where_he_is() -> String:
	_make(200)
	var crowd: HubTavernCrowd = _room.crowd
	var pointed: Dictionary[int, bool] = {}
	var stood_by: Dictionary[int, bool] = {}
	for second: int in 120:
		for i: int in 72:
			crowd.advance(FRAME, Vector3.ZERO)
		for walker: HubTavernWalker in crowd.walkers.list:
			var i: int = walker.home
			var own: Vector3 = crowd.places[i]["position"]
			var off: Vector2 = crowd.spots[i] - Vector2(own.x, own.z)
			if off.length() < WALKED_OFF_M:
				continue
			# From the side of his own place, so that the aim leads away from it.
			var chest: Vector3 = _stories.finder.chest(i)
			var back: Vector3 = -Vector3(off.x, 0.0, off.y).normalized()
			for turn: int in [0, 30, -30, 60, -60]:
				var side: Vector3 = back.rotated(Vector3.UP, deg_to_rad(float(turn)))
				var eye: Vector3 = chest + side * 1.5
				var away: Transform3D = Stories._look(eye, eye + side)
				if not pointed.has(i) and _asked(away, Stories._look(eye, chest)) == i:
					pointed[i] = _stories.sign.words() == _stories.told[i]
				if not stood_by.has(i) and _asked(Stories._look(chest + side * 0.7, chest), null) == i:
					stood_by[i] = _stories.sign.words() == _stories.told[i]
		if pointed.size() >= 3 and stood_by.size() >= 3:
			break
	print("  walked off: %d pointed at, %d stood by" % [pointed.size(), stood_by.size()])
	if pointed.size() < 3 or stood_by.size() < 3:
		return _done("of the miners %.0f m from their places %d can be pointed at and %d stood by" % [WALKED_OFF_M, pointed.size(), stood_by.size()])
	return _done("" if not pointed.values().has(false) and not stood_by.values().has(false) else "a walker tells another's story")


func test_the_wall_beside_the_doorway_hides_the_miners_behind_it() -> String:
	_make(1000)
	var door: Dictionary = {}
	for prop: Dictionary in _room.spec.props:
		if prop["id"] == DOOR_ID:
			door = prop
	var middle: Vector3 = door["position"]
	var half: float = (door["size"] as Vector3).x * 0.5
	if absf(middle.x - WALL_X) > 0.1 or not is_equal_approx(middle.z - half, DOOR_FROM_Z) or not is_equal_approx(middle.z + half, DOOR_TO_Z):
		return _done("the doorway has moved; write its new place in this test")
	var places: HubPlaces = HubPlaces.load_for(_room.spec)
	var reach: float = HubStoryLook.load_file().point_reach_m
	var hidden: Dictionary[String, int] = {}
	var eyes: Dictionary[String, Vector3] = {"doorway": BY_THE_DOORWAY}
	for p: int in places.places.size():
		if places.places[p]["room"] == HubRoomFloor.MAIN:  # The tavern's bar has no wall before it (#3065).
			eyes[str(places.places[p]["station"])] = places.eye(p).origin
	for station: String in eyes:
		var hand: Vector3 = eyes[station] + Vector3(0.0, -0.3, 0.0)
		var away: Transform3D = Stories._look(eyes[station], eyes[station] + Vector3.RIGHT)
		for i: int in 1000:
			var chest: Vector3 = _stories.finder.chest(i)
			if chest.distance_to(hand) > reach - 0.5:
				continue
			var at_wall: Vector3 = hand.lerp(chest, (WALL_X - hand.x) / (chest.x - hand.x))
			if at_wall.z > DOOR_FROM_Z - BEHIND_M and at_wall.z < DOOR_TO_Z + BEHIND_M:
				continue
			# The same aim from just past the wall meets a miner, so only the wall is in the way.
			var past: Vector3 = hand.lerp(chest, (INSIDE_X - hand.x) / (chest.x - hand.x))
			if chest.x > INSIDE_X - 0.5 or _asked(Stories._look(past, past + Vector3.RIGHT), Stories._look(past, chest)) < 0:
				continue
			hidden[station] = int(hidden.get(station, 0)) + 1
			var shown: int = _asked(away, Stories._look(hand, chest))
			if shown >= 0 or _stories.sign.visible:
				return _done("from %s miner %d tells his story through the wall at z %.2f" % [station, shown, at_wall.z])
	print("  aims the wall stops, by station: %s" % hidden)
	return _done("" if int(hidden.get("doorway", 0)) >= 10 else "too few miners behind the wall to judge by: %s" % hidden)


func test_a_pause_and_a_station_in_use_put_the_story_away() -> String:
	var hub: HubWiring = HubWiring.new()
	hub.panel = HubPanel.new()
	hub.text = Stations._hub(_crew(4))
	hub.stations = Stations._open(hub.text)
	hub.room = hub.stations.get_parent() as HubRoom
	hub.stories = HubStories.for_room(hub.room)
	var profile: Profile = hub.text.model.profile
	hub.room.seat_crew(CrewRoster.roles_of(profile), CrewRoster.ranks_of(profile))
	hub.stories.open(profile, Stories._roles())
	var camera: Camera3D = Camera3D.new()
	hub.set("_camera", camera)
	var at: Vector2 = hub.room.crowd.spots[1]
	camera.transform = Stories._look(Vector3(at.x + 0.8, 0.0, at.y), Vector3(at.x, 0.0, at.y))
	var problem: String = _check_put_away(hub)
	Stations._free(hub.stations)
	hub.panel.free()
	camera.free()
	return problem


static func _check_put_away(hub: HubWiring) -> String:
	_frames(hub, 72, false)
	if hub.stories.shown != 1 or not hub.stories.sign.visible:
		return "standing by miner 1 at the base shows %d" % hub.stories.shown
	_frames(hub, 1, true)
	if hub.stories.sign.visible:
		return "the story stays while the game is paused"
	_frames(hub, 72, false)
	if not hub.stories.sign.visible:
		return "the story does not come back after the pause"
	HubStationSelect.select(hub.stations, "crew")
	_frames(hub, 1, false)
	if hub.stations.in_use != "crew":
		return "the Crew station is not in use"
	return "" if not hub.stories.sign.visible else "the story stays while a station is in use"


static func _frames(hub: HubWiring, count: int, paused: bool) -> void:
	for i: int in count:
		var values: Dictionary = ControllerSampler.idle_values()
		values["buttons"] = {}
		hub.read(values)
		hub.stations.advance(FRAME)
		hub.update(paused, Transform3D.IDENTITY, FRAME)
