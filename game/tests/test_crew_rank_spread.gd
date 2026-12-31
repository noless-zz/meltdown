extends RefCounted

## The crew saved before ranks existed gets ranks and roles once (CRW-4, #2592,
## decision record 0017, ARC-1). The fixture is a version 3 profile, as the build
## before this one wrote it.

const FIXTURE: String = "res://tests/fixtures/pre_rank_profile.json"
const DIR: String = "user://test_crew_rank_spread"


func _roles() -> CrewRoles:
	return CrewRoles.parse_json(FileAccess.get_file_as_string(CrewRoles.ROLES_FILE))


func _weights() -> Array[int]:
	var weights: Array[int] = []
	for id: String in _roles().ids:
		weights.append(_roles().weight(id))
	return weights


## A crew of `size` as a version 3 file holds it, all Surveyors.
func _old(size: int) -> Profile:
	var crew: Array[Dictionary] = []
	for i: int in size:
		crew.append({Profile.CREW_ID: "crew-%d" % (i + 1), Profile.CREW_ROLE: "surveyor"})
	return Profile.parse_json(JSON.stringify({"version": 3, "banked": {}, "crafted": [], "crew": crew}))


func _tally(profile: Profile, key: String) -> Dictionary:
	var tally: Dictionary = {}
	for member: Dictionary in profile.crew:
		tally[member[key]] = tally.get(member[key], 0) + 1
	return tally


func test_a_save_from_before_ranks_loads_with_everyone_spread() -> String:
	var old: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FIXTURE))
	var store: ProfileStore = ProfileStore.new(FIXTURE)
	var profile: Profile = store.load_profile()
	if store.message != "" or profile.version != Profile.VERSION:
		return "message '%s', version %d" % [store.message, profile.version]
	if profile.count_of("ore") != 3 or profile.crafted != ["needle_gun"]:
		return "the rest of the save changed: %s" % profile.to_json()
	var old_crew: Array = old["crew"]
	if profile.crew.size() != old_crew.size():
		return "%d miners of %d" % [profile.crew.size(), old_crew.size()]
	for i: int in old_crew.size():
		if profile.crew[i][Profile.CREW_ID] != old_crew[i]["id"]:
			return "miner %d is now %s" % [i, profile.crew[i]]
	# 20 miners: 50, 30, 15 and 5 percent; roles by weight 30, 25, 25, 20.
	if _tally(profile, Profile.CREW_RANK) != {1: 10, 2: 6, 3: 3, 4: 1}:
		return "ranks %s" % _tally(profile, Profile.CREW_RANK)
	if _tally(profile, Profile.CREW_ROLE) != {"surveyor": 6, "shield_tech": 5, "cargo_rigger": 5, "reactor_hand": 4}:
		return "roles %s" % _tally(profile, Profile.CREW_ROLE)
	return ""


func test_the_same_profile_is_always_dealt_the_same() -> String:
	var store: ProfileStore = ProfileStore.new(FIXTURE)
	store.draw_seed = func() -> int: return 5  # Drawn anew each load; the ranks are not.
	store.draw_number = store.draw_seed
	var first: Profile = store.load_profile()
	if store.load_profile().to_json() != first.to_json():
		return "two loads differ"
	var hands: Dictionary[String, bool] = {}
	for size: int in range(20, 30):
		var profile: Profile = _old(size)
		CrewRankSpread.apply(profile, _roles(), CrewRanks.shipped())
		var hand: String = ""
		for i: int in 20:
			hand += str(profile.crew[i][Profile.CREW_RANK])
		hands[hand] = true
	return "" if hands.size() > 1 else "different crews are all dealt one order"


func test_a_changed_profile_is_never_changed_again() -> String:
	DirAccess.make_dir_recursive_absolute(DIR)
	var store: ProfileStore = ProfileStore.new(DIR + "/meltdown_profile.json")
	var profile: Profile = ProfileStore.new(FIXTURE).load_profile()
	CrewRoster.add_rescued(profile, _roles(), 5, 6, 1)  # A new rescue must not be dealt over either.
	var saved: bool = store.save(profile)
	var read: Profile = ProfileStore.new(store.path).load_profile()
	DirAccess.remove_absolute(store.path)
	if not saved or read.to_json() != profile.to_json():
		return "saved %s, read back %s" % [saved, read.to_json()]
	if read.crew[-1][Profile.CREW_RANK] != 4:
		return "the new rescue is %s" % read.crew[-1]
	if CrewRankSpread.needed(read) or CrewRankSpread.apply(read, _roles(), CrewRanks.shipped()) != "":
		return "it still asks for ranks"
	return "" if read.to_json() == profile.to_json() else "a second deal changed it"


func test_every_crew_size_keeps_to_the_shares() -> String:
	for weights: Array[int] in [CrewRanks.shipped().shares, _weights()]:
		var total: int = 0
		for weight: int in weights:
			total += weight
		for size: int in range(0, 301):
			var parts: Array[int] = CrewRankSpread.counts(size, weights)
			var sum: int = 0
			for i: int in parts.size():
				sum += parts[i]
				if absi(parts[i] * total - size * weights[i]) > total:
					return "%d miners by %s give %s" % [size, weights, parts]
				if size >= weights.size() and parts[i] < 1:
					return "%d miners leave part %d empty: %s" % [size, i, parts]
			if sum != size:
				return "%d miners became %d" % [size, sum]
	return ""


func test_a_crew_of_four_has_every_rank_and_role() -> String:
	var profile: Profile = _old(4)
	var reason: String = CrewRankSpread.apply(profile, _roles(), CrewRanks.shipped())
	if reason != "" or _tally(profile, Profile.CREW_RANK).size() != 4 or _tally(profile, Profile.CREW_ROLE).size() != 4:
		return "'%s' %s" % [reason, profile.crew]
	return ""


func test_unreadable_data_files_leave_the_crew_for_a_later_load() -> String:
	var profile: Profile = _old(6)
	var before: String = profile.to_json()
	for reason: String in [CrewRankSpread.apply(profile, CrewRoles.parse_json("{}"), CrewRanks.shipped()),
			CrewRankSpread.apply(profile, null, CrewRanks.shipped()),
			CrewRankSpread.apply(profile, _roles(), CrewRanks.parse_json("{}")),
			CrewRankSpread.apply(profile, _roles(), null)]:
		if reason == "" or profile.to_json() != before:
			return "'%s' left %s" % [reason, profile.to_json()]
	# Saved like this, the file still asks for its ranks.
	return "" if CrewRankSpread.needed(Profile.parse_json(before)) else "the mark was lost"
