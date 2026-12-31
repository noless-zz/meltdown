extends RefCounted

## Miners who leave for another pilot's crew or come from one (#3333, COOP-8,
## CRW-5): whoever goes or comes, every miner keeps telling the same story.

const RANDOM_STEPS: int = 200


static func _roles() -> CrewRoles:
	return CrewRoles.parse_json(FileAccess.get_file_as_string(CrewRoles.ROLES_FILE))


static func _stories() -> CrewStories:
	return CrewStories.shipped(_roles())


## A pilot with `miners` rescued miners.
static func _pilot(story_seed: int, miners: int) -> Profile:
	var profile: Profile = Profile.new()
	profile.story_seed = story_seed
	CrewRoster.add_rescued(profile, _roles(), story_seed, 2, miners)
	return profile


static func _ids(profile: Profile) -> Array[String]:
	var ids: Array[String] = []
	for member: Dictionary in profile.crew:
		ids.append(String(member[Profile.CREW_ID]))
	return ids


## Hands the miners at `indexes` over; "" or what went wrong.
static func _move(from: Profile, to: Profile, indexes: Array[int]) -> String:
	var ids: Array[String] = []
	for i: int in indexes:
		ids.append(String(from.crew[i][Profile.CREW_ID]))
	var given: CrewHandover = CrewHandover.give(from, ids, _stories())
	return given.error if given.error != "" else CrewHandover.receive(to, given.miners, _roles())


func test_those_who_stay_keep_their_stories_in_whatever_order_others_leave() -> String:
	for order: Array[int] in [[0, 0, 0], [9, 8, 7], [4, 0, 6], [5, 4, 4]] as Array[Array]:
		var profile: Profile = _pilot(11, 10)
		var expected: Array[String] = _stories().of_crew(profile)
		for i: int in order:
			var problem: String = _move(profile, _pilot(5, 0), [i])
			expected.remove_at(i)
			if problem != "" or _stories().of_crew(profile) != expected:
				return "order %s, after miner %d: %s" % [order, i + 1, problem if problem != "" else "another story"]
	return ""


func test_later_rescues_have_the_stories_they_would_have_had() -> String:
	var untouched: Profile = _pilot(11, 10)
	var changed: Profile = _pilot(11, 10)
	var problem: String = _move(changed, _pilot(5, 0), [2, 9, 0])
	if problem == "":
		problem = _move(_pilot(77, 6), changed, [1, 3])
	for profile: Profile in [untouched, changed]:
		CrewRoster.add_rescued(profile, _roles(), 8, 3, 30)
	if problem != "" or changed.crew.size() != 39:
		return "%d crew: %s" % [changed.crew.size(), problem]
	var wanted: Array[String] = _stories().of_crew(untouched).slice(10)
	return "" if _stories().of_crew(changed).slice(9) == wanted else "a later rescue tells another story"


func test_several_given_at_once_equal_one_after_the_other() -> String:
	var at_once: Profile = _pilot(11, 10)
	var one_by_one: Profile = _pilot(11, 10)
	var there: Array[Profile] = [_pilot(5, 2), _pilot(5, 2)]
	var problem: String = _move(at_once, there[0], [7, 1, 4])
	for i: int in [7, 1, 3]:  # The fifth miner is the fourth once the second has gone.
		if problem == "":
			problem = _move(one_by_one, there[1], [i])
	if problem != "":
		return problem
	if at_once.to_json() != one_by_one.to_json():
		return "the giver differs"
	return "" if there[0].to_json() == there[1].to_json() else "the receiver differs"


func test_a_newcomer_joins_last_with_role_rank_story_and_a_new_id() -> String:
	var from: Profile = _pilot(11, 10)
	var to: Profile = _pilot(5, 3)
	var member: Dictionary = from.crew[1].duplicate()
	var story: String = _stories().of_crew(from)[1]
	var before: Array[String] = _stories().of_crew(to)
	var problem: String = _move(from, to, [1])
	if problem != "":
		return problem
	if to.crew[-1] != {"id": "crew-4", "role": member["role"], "rank": member["rank"], "story": story}:
		return "joined as %s" % [to.crew[-1]]
	if _ids(from).has(String(member["id"])) or from.crew.size() != 9:
		return "still at home"
	return "" if _stories().of_crew(to) == before + ([story] as Array[String]) else "other stories in the new base"


func test_a_miner_handed_on_and_back_tells_the_same_story() -> String:
	var pilots: Array[Profile] = [_pilot(11, 10), _pilot(5, 3), _pilot(77, 0)]
	var story: String = _stories().of_crew(pilots[0])[6]
	var at_home: Array[String] = _stories().of_crew(pilots[0])
	at_home.remove_at(6)
	var index: int = 6
	for leg: Array in [[0, 1], [1, 2], [2, 0], [0, 1]]:
		var to: Profile = pilots[leg[1]]
		var problem: String = _move(pilots[leg[0]], to, [index])
		if problem != "":
			return problem
		index = to.crew.size() - 1
		if _stories().of_crew(to)[index] != story:
			return "from pilot %d to %d another story" % [leg[0] + 1, leg[1] + 1]
	# Only the first of the legs took one of a pilot's own rescues away.
	if pilots[0].empty_places != [{"place": 6, "role": pilots[1].crew[-1]["role"]}] \
			or not pilots[1].empty_places.is_empty() or not pilots[2].empty_places.is_empty():
		return "empty places %s, %s and %s" % [pilots[0].empty_places, pilots[1].empty_places, pilots[2].empty_places]
	return "" if _stories().of_crew(pilots[0]) == at_home else "those at home changed"


## Two pilots give, get and rescue in a seeded order, are saved and loaded now
## and then, and what everyone tells is kept beside the crews.
func test_two_hundred_gives_and_rescues_change_no_story() -> String:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = 3333
	var stories: CrewStories = _stories()
	var pilots: Array[Profile] = [_pilot(11, 12), _pilot(5, 7)]
	var told: Array[Array] = [stories.of_crew(pilots[0]), stories.of_crew(pilots[1])]
	var gives: int = 0
	for step: int in RANDOM_STEPS:
		var from: int = random.randi_range(0, 1)
		var problem: String = ""
		if random.randi_range(0, 2) > 0 and not pilots[from].crew.is_empty():
			var i: int = random.randi_range(0, pilots[from].crew.size() - 1)
			problem = _move(pilots[from], pilots[1 - from], [i])
			told[1 - from].append(told[from].pop_at(i))
			gives += 1
		else:
			problem = CrewRoster.add_rescued(pilots[from], _roles(), step, step % 8, 1)
			told[from].append(stories.of_crew(pilots[from])[-1])
		if step % 10 == 9:
			pilots[from] = Profile.parse_json(pilots[from].to_json())
			problem += pilots[from].error
		for pilot: int in 2:
			if problem == "" and stories.of_crew(pilots[pilot]) != told[pilot]:
				problem = "pilot %d's miners tell other stories" % (pilot + 1)
			if problem == "" and Profile.crew_error(pilots[pilot].crew) != "":
				problem = Profile.crew_error(pilots[pilot].crew)
		if problem != "":
			return "step %d: %s" % [step + 1, problem]
	return "" if gives > 80 and gives < 170 else "%d gives in %d steps" % [gives, RANDOM_STEPS]


func test_a_give_that_cannot_be_changes_nothing() -> String:
	var profile: Profile = _pilot(11, 4)
	var before: String = profile.to_json()
	var cases: Array[Array] = [
		[["crew-1", "crew-9"], _stories(), "no crew member \"crew-9\""],
		[["crew-1", "crew-1"], _stories(), "twice"],
		[["crew-1"], null, "no stories"],
		[["crew-1"], CrewStories.parse_json("[]", _roles()), "no stories to send along: top level"],
	]
	for case: Array in cases:
		var ids: Array[String] = []
		ids.assign(case[0])
		var given: CrewHandover = CrewHandover.give(profile, ids, case[1])
		if not given.error.contains(case[2]) or not given.miners.is_empty() or profile.to_json() != before:
			return "%s: \"%s\"" % [case[2], given.error]
	return ""


func test_a_miner_who_cannot_be_read_lets_nobody_join() -> String:
	var good: Dictionary = {"role": "surveyor", "rank": 2, "story": "One. Two."}
	var profile: Profile = _pilot(11, 4)
	var before: String = profile.to_json()
	var cases: Array[Array] = [
		["role", "cook", "unknown role \"cook\""], ["role", 3, "unknown role"], ["rank", 0, "unknown rank 0"],
		["rank", CrewRanks.shipped().count() + 1, "unknown rank"], ["rank", 1.5, "unknown rank"], ["rank", "2", "unknown rank"],
		["story", 7, "no story"], ["story", "a".repeat(121), "at most 120"], ["story", "One.\nTwo.", "character 10"],
		["id", "crew-1", "unknown key \"id\""],
	]
	for case: Array in cases:
		var bad: Dictionary = good.duplicate()
		bad[case[0]] = case[1]
		var refused: String = CrewHandover.receive(profile, [good, bad], _roles())
		if not refused.contains(case[2]) or not refused.begins_with("miner 2: ") or profile.to_json() != before:
			return "%s: \"%s\"" % [case, refused]
	if CrewHandover.receive(profile, [good], null) == "" or profile.to_json() != before:
		return "joined without crew roles"
	return CrewHandover.receive(profile, [good], _roles())


func test_a_crew_still_waiting_for_ranks_neither_gives_nor_gets() -> String:
	var old: Profile = Profile.parse_json("{\"version\": 3, \"banked\": {}, \"crafted\": [], \"crew\": [{\"id\": \"crew-1\", \"role\": \"surveyor\"}]}")
	var given: CrewHandover = CrewHandover.give(old, ["crew-1"], _stories())
	var refused: String = CrewHandover.receive(old, [{"role": "surveyor", "rank": 1, "story": ""}], _roles())
	return "" if given.error != "" and refused != "" and old.crew.size() == 1 else "its layout cannot hold either"


func test_nothing_but_the_stories_counts_the_ones_who_left() -> String:
	var profile: Profile = _pilot(11, 10)
	var problem: String = _move(profile, _pilot(5, 0), [0, 3])
	var same: Profile = Profile.new()
	for member: Dictionary in profile.crew:
		same.crew.append(member.duplicate())
	if problem != "" or CrewBenefits.totals(profile, _roles()) != CrewBenefits.totals(same, _roles()):
		return "other benefits %s" % problem
	return "" if CrewGroups.of(profile, _roles()) == CrewGroups.of(same, _roles()) else "other groups on the Crew page"
