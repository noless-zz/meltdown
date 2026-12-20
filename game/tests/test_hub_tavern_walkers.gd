extends RefCounted

## Some of the tavern's standing miners walk from group to group (#2789, part of
## #2521 and #2520; CRW-1, CRW-2, CMF-8, PRF-1, ARC-3, ARC-4, DEV-7). Over ten
## minutes and at every crew size nobody walks into anyone or anything, jumps,
## gets lost or is drawn twice; the same crew and times walk the same way; no
## walkers is the hall as it was; and the pilot is never walked up to.

const ROLES: Array[String] = ["surveyor", "shield_tech", "cargo_rigger", "reactor_hand"]
const CROWD_TESTS: GDScript = preload("res://tests/test_hub_tavern_crowd_frames.gd")
const FULL: int = 1000
const TEN_MINUTES_S: float = 600.0
## Frames of uneven length, as the headset's are.
const FRAMES: Array[float] = [1.0 / 72.0, 1.0 / 90.0, 1.0 / 36.0, 1.0 / 20.0, 0.1]
## Nobody stands here: the pilot's seat, far from the hall.
const SEAT: Vector3 = Vector3.ZERO
const ROUNDING_M: float = 0.003


func _roles(count: int) -> Array[String]:
	var roles: Array[String] = []
	for i: int in count:
		roles.append(ROLES[i % ROLES.size()])
	return roles


func _crowd(count: int, changed: Dictionary = {}) -> HubTavernCrowd:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(HubTavernCrowdSpec.DEFAULT_FILE))
	(data["standing"] as Dictionary).merge(changed, true)
	var crowd: HubTavernCrowd = HubTavernCrowd.build(HubRoomSpec.load_shipped(), HubRoom.LAYER_BIT,
		HubTavernCrowdSpec.parse(JSON.stringify(data)))
	crowd.seat(_roles(count))
	crowd.settle()
	return crowd


## Who is not a walker, as they are drawn, by 1 m squares.
func _still(crowd: HubTavernCrowd) -> Dictionary[Vector2i, PackedInt32Array]:
	var still: Dictionary[Vector2i, PackedInt32Array] = {}
	for i: int in crowd.shown():
		if not crowd.walkers.list.any(func(walker: HubTavernWalker) -> bool: return walker.home == i):
			var square: Vector2i = Vector2i(crowd.spots[i].floor())
			var held: PackedInt32Array = still.get(square, PackedInt32Array())
			held.append(i)
			still[square] = held
	return still


## "" when walker `home` is clear of everybody and everything.
func _clear(crowd: HubTavernCrowd, floor_there: HubTavernWalkFloor, home: int, still: Dictionary[Vector2i, PackedInt32Array]) -> String:
	var at: Vector2 = crowd.spots[home]
	var apart: float = float(crowd.spec.standing["apart_m"]) - ROUNDING_M
	var square: Vector2i = Vector2i(at.floor())
	for x: int in [-1, 0, 1]:
		for y: int in [-1, 0, 1]:
			for other: int in still.get(square + Vector2i(x, y), PackedInt32Array()):
				if float(crowd.places[other]["seat"]) == 0.0 and crowd.spots[other].distance_to(at) < apart:
					return "%.3f m from miner %d" % [crowd.spots[other].distance_to(at), other]
	for other: HubTavernWalker in crowd.walkers.list:
		if other.home != home and crowd.spots[other.home].distance_to(at) < apart:
			return "%.3f m from walker %d" % [crowd.spots[other.home].distance_to(at), other.home]
	return "" if floor_there.room_allows(at) else "in a prop, a seat's clearance, a kept area or the wall"


func _floor(crowd: HubTavernCrowd) -> HubTavernWalkFloor:
	var room: HubRoomSpec = HubRoomSpec.load_shipped()
	var seats: Array[Vector2] = []
	for place: Dictionary in crowd.places:
		if float(place["seat"]) > 0.0:
			seats.append(Vector2(place["position"].x, place["position"].z))
	return HubTavernWalkFloor.new(HubTavernPlaces.standing_rect(crowd.spec, room), crowd.spec.standing,
		HubTavernPlaces.kept_off(crowd.spec, room), seats, HubTavernKeepClear.areas(crowd.spec, room))


## Walks `count` miners for ten minutes; what went wrong, or "". `seen` gets
## how often a walker reached another group and the most written in a frame.
func _ten_minutes(count: int, seen: Dictionary[String, int]) -> String:
	var crowd: HubTavernCrowd = _crowd(count)
	var floor_there: HubTavernWalkFloor = _floor(crowd)
	var still: Dictionary[Vector2i, PackedInt32Array] = {}
	var speed: float = crowd.spec.standing["walk_speed_m_s"]
	var limit: int = int(crowd.spec.standing["walk_writes_per_frame"])
	var problem: String = ""
	var passed: float = 0.0
	var frame: int = 0
	var spots: Dictionary[int, int] = {}
	# How long each has been under way to a group.
	var walked_s: Dictionary[int, float] = {}
	while passed < TEN_MINUTES_S and problem == "":
		var delta: float = FRAMES[frame % FRAMES.size()]
		var before: PackedVector2Array = crowd.spots.duplicate()
		var written: int = crowd.advance(delta, SEAT)
		crowd.work()
		seen["written"] = maxi(seen.get("written", 0), written)
		if written > limit:
			problem = "%d instances written for walkers, over the file's %d" % [written, limit]
		if frame == 10:  # The walkers are chosen by the clock's first tick.
			still = _still(crowd)
		for walker: HubTavernWalker in crowd.walkers.list:
			var gone: float = crowd.spots[walker.home].distance_to(before[walker.home])
			if gone > speed * delta + 0.0005:
				problem = "walker %d went %.3f m in %.3f s" % [walker.home, gone, delta]
			var bad: String = _clear(crowd, floor_there, walker.home, still) if frame >= 10 else ""
			if bad != "":
				problem = "walker %d at %s is %s" % [walker.home, crowd.spots[walker.home], bad]
			walked_s[walker.home] = walked_s.get(walker.home, 0.0) + delta if walker.walking else 0.0
			if walked_s[walker.home] > 120.0:
				problem = "walker %d has been under way for two minutes" % walker.home
			if not walker.walking and spots.get(walker.home, walker.home) != walker.spot:
				seen["arrived"] = seen.get("arrived", 0) + 1
				spots[walker.home] = walker.spot
				if crowd.spots[walker.home].distance_to(Vector2(crowd.places[walker.spot]["position"].x,
						crowd.places[walker.spot]["position"].z)) > speed * 0.1:
					problem = "walker %d stopped short of his place" % walker.home
		if problem == "":
			problem = CROWD_TESTS._each_once(crowd, count)
		passed += delta
		frame += 1
	seen["walkers"] = crowd.walkers.list.size()
	if problem != "":
		problem = "a crew of %d after %.1f s: %s" % [count, passed, problem]
	elif crowd.draw_calls() > 2:
		problem = "the crowd takes %d draw calls" % crowd.draw_calls()
	crowd.free()
	return problem


func test_four_miners_all_sit_and_nobody_walks() -> String:
	var seen: Dictionary[String, int] = {}
	var problem: String = _ten_minutes(4, seen)
	return problem if problem != "" or seen["walkers"] == 0 else "%d of 4 seated miners walk" % seen["walkers"]


func test_sixty_miners_walk_ten_minutes_clear_of_everything() -> String:
	var seen: Dictionary[String, int] = {}
	var problem: String = _ten_minutes(60, seen)
	if problem == "" and seen["walkers"] != 6:
		problem = "%d of 50 standing miners walk, not one in eight" % seen["walkers"]
	# At 30 s a stay and half a minute across the hall, ten minutes hold ten walks each.
	if problem == "" and seen.get("arrived", 0) < 8 * 6:
		problem = "6 walkers reached another group only %d times" % seen.get("arrived", 0)
	return problem


func test_three_hundred_miners_have_the_most_walkers_and_stay_clear() -> String:
	var seen: Dictionary[String, int] = {}
	var problem: String = _ten_minutes(300, seen)
	if problem == "" and (seen["walkers"] != 24 or seen.get("arrived", 0) < 24 * 5):
		problem = "%s" % seen
	return problem


## Between the groups of a full hall no floor is wide enough to pass, so
## hardly anyone can go; what is asked is that nobody squeezes through.
func test_a_full_hall_stays_clear_for_ten_minutes() -> String:
	var seen: Dictionary[String, int] = {}
	var problem: String = _ten_minutes(FULL, seen)
	return problem if problem != "" or seen["walkers"] == 24 else "%d walkers in a full hall, not the most" % seen["walkers"]


func test_the_same_crew_and_times_walk_the_same_way() -> String:
	var first: HubTavernCrowd = _crowd(60)
	var second: HubTavernCrowd = _crowd(60)
	var problem: String = ""
	for frame: int in 6000:
		first.advance(FRAMES[frame % FRAMES.size()], SEAT)
		second.advance(FRAMES[frame % FRAMES.size()], SEAT)
		if problem == "" and first.transforms != second.transforms:
			problem = "the two halls differ at frame %d" % frame
	if problem == "" and first.walkers.left.count(1) == 0:
		problem = "nobody walked, so it proved nothing"
	first.free()
	second.free()
	return problem


func test_no_walkers_is_the_hall_as_it_was() -> String:
	var crowd: HubTavernCrowd = _crowd(60, {"walkers": 0})
	var written: int = 0
	for frame: int in 6000:
		written += crowd.advance(0.1, SEAT)
	var problem: String = "" if written == 0 else "%d instances written with no walkers" % written
	for i: int in 60:
		if problem == "" and crowd.transforms[i] != crowd.placed(i):
			problem = "miner %d left his place" % i
	crowd.free()
	return problem


## The pilot steps into the way of one walker after another, closer and closer, and stays.
func test_a_pilot_in_the_way_is_never_walked_up_to() -> String:
	var crowd: HubTavernCrowd = _crowd(60)
	var pilot: Vector3 = SEAT
	var problem: String = ""
	var stood_for: int = 0
	var blocked: int = 0
	var moved_on: int = 0
	var chosen: HubTavernWalker = null
	for frame: int in 60 * 600:
		if stood_for <= 0:
			if chosen != null and chosen.spot >= 0 and (not chosen.walking or _gap(crowd, chosen, pilot) > 2.0):
				moved_on += 1
			chosen = null
			pilot = SEAT
			for walker: HubTavernWalker in crowd.walkers.list:
				if walker.walking and walker.next < walker.way.size() and chosen == null \
						and walker.at.distance_to(walker.way[walker.next]) > 1.3:
					var ahead: Vector2 = walker.at.move_toward(walker.way[walker.next], 1.25)
					pilot = Vector3(ahead.x, 0.0, ahead.y)
					chosen = walker
					stood_for = 60 * 25
					blocked += 1
		stood_for -= 1
		var before: PackedVector2Array = crowd.spots.duplicate()
		crowd.advance(1.0 / 60.0, pilot)
		for walker: HubTavernWalker in crowd.walkers.list:
			var gap: float = _gap(crowd, walker, pilot)
			var was: float = before[walker.home].distance_to(Vector2(pilot.x, pilot.z))
			if gap < 1.0 - ROUNDING_M and gap < was - 0.0001:
				problem = "walker %d came from %.3f to %.3f m of the pilot" % [walker.home, was, gap]
		if problem != "":
			break
	if problem == "" and (blocked < 10 or moved_on * 3 < blocked * 2):
		problem = "%d walkers were stood in the way of; %d found another way" % [blocked, moved_on]
	crowd.free()
	return problem


func _gap(crowd: HubTavernCrowd, walker: HubTavernWalker, pilot: Vector3) -> float:
	return crowd.spots[walker.home].distance_to(Vector2(pilot.x, pilot.z))


func test_a_walker_faces_where_he_goes_and_turns_into_the_group() -> String:
	var crowd: HubTavernCrowd = _crowd(60)
	var problem: String = ""
	var settled: int = 0
	for frame: int in 60 * 200:
		var before: PackedVector2Array = crowd.spots.duplicate()
		crowd.advance(1.0 / 30.0, SEAT)
		for walker: HubTavernWalker in crowd.walkers.list:
			var gone: Vector2 = crowd.spots[walker.home] - before[walker.home]
			var forward: Vector3 = crowd.transforms[walker.home].basis.orthonormalized() * Vector3.FORWARD
			if gone.length() > 0.01 and Vector2(forward.x, forward.z).angle_to(gone) > deg_to_rad(60.0):
				problem = "walker %d walks %.0f degrees off where he faces" % [
					walker.home, rad_to_deg(Vector2(forward.x, forward.z).angle_to(gone))]
			if not walker.walking and walker.spot != walker.home and walker.due - crowd.walkers._tick < 60:
				settled += 1
				if absf(angle_difference(walker.yaw, float(crowd.places[walker.spot]["yaw"]))) > 0.01:
					problem = "walker %d does not turn into his new group" % walker.home
	crowd.free()
	return problem if problem != "" or settled > 0 else "nobody stayed at another group, so it proved nothing"


## In a hall of more than `max_near`, who walks is a full figure: he may come close.
func test_a_miner_who_walks_off_is_a_full_figure() -> String:
	var crowd: HubTavernCrowd = _crowd(400)
	for frame: int in 60 * 60:
		crowd.advance(1.0 / 30.0, SEAT)
		crowd.work()
	var problem: String = "" if crowd.far_count > 0 and crowd.walkers.left.count(1) > 5 else "nobody far or nobody walked"
	crowd.settle()
	for walker: HubTavernWalker in crowd.walkers.list:
		if crowd.walkers.left[walker.home] == 1 and crowd.writes.sides[walker.home] != HubTavernCrowdWrites.Side.NEAR:
			problem = "walker %d is a stand-in" % walker.home
	if problem == "" and crowd.near_count > crowd.spec.hall.max_near:
		problem = "%d full figures, over max_near" % crowd.near_count
	crowd.free()
	return problem


func test_another_crew_starts_at_its_places_and_the_same_one_walks_on() -> String:
	var crowd: HubTavernCrowd = _crowd(60)
	for frame: int in 60 * 60:
		crowd.advance(1.0 / 30.0, SEAT)
	var away: Array[Transform3D] = crowd.transforms.duplicate()
	var problem: String = "" if crowd.walkers.left.count(1) > 0 else "nobody walked"
	crowd.seat(_roles(60))
	if problem == "" and crowd.transforms != away:
		problem = "opening the base again with the same crew moved the walkers"
	crowd.seat(_roles(61))
	crowd.settle()
	for i: int in 61:
		if problem == "" and crowd.transforms[i] != crowd.placed(i):
			problem = "miner %d of the larger crew is not at his place" % i
	crowd.free()
	return problem


func test_the_walk_is_data_and_bad_numbers_are_refused() -> String:
	var cases: Dictionary[String, Variant] = {"walkers": -1, "walker_one_in": 0, "walk_speed_m_s": "fast", "walk_stay_s": [30, 10],
		"walk_turn_deg_s": 0, "walk_pilot_clear_m": 0.0, "walk_writes_per_frame": 5}
	for key: String in cases:
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(HubTavernCrowdSpec.DEFAULT_FILE))
		data["standing"][key] = cases[key]
		var error: String = HubTavernCrowdSpec.parse(JSON.stringify(data)).error
		if not error.contains("standing.%s" % key):
			return "%s %s gave \"%s\"" % [key, cases[key], error]
	var crowd: HubTavernCrowd = _crowd(60, {"walkers": 3, "walker_one_in": 2})
	crowd.advance(0.1, SEAT)
	var count: int = crowd.walkers.list.size()
	crowd.free()
	return "" if count == 3 else "a file of 3 walkers gave %d" % count


func test_a_way_goes_round_miners_and_never_through_a_closed_row() -> String:
	var floor_there: HubTavernWalkFloor = _floor_of_one()
	if floor_there.way(Vector2(0.5, 0.5), Vector2(3.5, 0.5)).is_empty():
		return "an empty floor has no way across"
	for y: float in [0.1, 0.6, 1.1, 1.6, 2.1, 2.6, 3.1, 3.6]:
		floor_there.stand(Vector2(2.0, y))
	if not floor_there.way(Vector2(0.5, 0.5), Vector2(3.5, 0.5)).is_empty():
		return "a way goes through a closed row of miners"
	floor_there.clear()
	return "" if not floor_there.way(Vector2(0.5, 0.5), Vector2(3.5, 0.5)).is_empty() else "a cleared floor is still closed"


func _floor_of_one() -> HubTavernWalkFloor:
	var nobody: Array[Vector2] = []
	var nothing: Array[Rect2] = []
	return HubTavernWalkFloor.new(Rect2(0.0, 0.0, 4.0, 4.0), {"apart_m": 0.625, "edge_m": 0.0, "prop_clear_m": 0.3, "seat_clear_m": 0.65},
		nothing, nobody, {"points": nobody, "radius": 0.0, "paths": nothing})
