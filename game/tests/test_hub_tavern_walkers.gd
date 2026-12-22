extends "res://tests/hub_tavern_walk_checks.gd"

## Some of the tavern's standing miners walk from group to group (#2789, part of
## #2521 and #2520; CRW-1, CRW-2, CMF-8, PRF-1, ARC-3, ARC-4, DEV-7). Over ten
## minutes and at every crew size nobody walks into anyone or anything, jumps,
## gets lost or is drawn twice; the same crew and times walk the same way; no
## walkers is the hall as it was; and the pilot is never walked up to.

const FULL: int = 1000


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
