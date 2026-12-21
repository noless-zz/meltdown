extends RefCounted

## The crew counted by role also counts each role's ranks (#2715, CRW-1, CRW-2,
## CRW-4): the counts add up to the role's count, an entry without a rank is
## rank 1 and one past the ranks file's last is the last, the totals are still
## what adding the members up one by one gives, and a crew of 1000 is counted once for each `CrewCount`, not again for each
## row or card (#2649).

const PageRows: GDScript = preload("res://tests/test_hub_page_rows_keep.gd")
const Keep: GDScript = preload("res://tests/test_hub_station_keep.gd")
const FULL: int = 1000


func _roles() -> CrewRoles:
	return CrewRoles.parse_json(FileAccess.get_file_as_string(CrewRoles.ROLES_FILE))


## `size` miners, roles and ranks out of step; every fifth has no rank at all.
func _crew(size: int) -> Profile:
	var roles: CrewRoles = _roles()
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 2715
	var profile: Profile = Profile.new()
	for i: int in size:
		var member: Dictionary = {Profile.CREW_ID: "crew-%d" % i, Profile.CREW_ROLE: roles.ids[rng.randi() % roles.ids.size()]}
		if i % 5 != 0:
			member[Profile.CREW_RANK] = 1 + rng.randi() % 5  # Rank 5 is past the shipped file's last.
		profile.crew.append(member)
	return profile


func test_a_roles_ranks_add_up_to_its_count_and_no_rank_is_rank_one() -> String:
	var profile: Profile = Profile.new()
	for rank: Variant in [null, 2, 1, null, 4, 2, 4]:
		var member: Dictionary = {Profile.CREW_ID: "crew-%d" % profile.crew.size(), Profile.CREW_ROLE: "surveyor"}
		if rank != null:
			member[Profile.CREW_RANK] = rank
		profile.crew.append(member)
	profile.crew.append({Profile.CREW_ID: "crew-x", Profile.CREW_ROLE: "shield_tech", Profile.CREW_RANK: 3})
	var groups: Array[Dictionary] = CrewGroups.of(profile, _roles())
	if groups.size() != 2:
		return "%d groups" % groups.size()
	if groups[0]["ranks"] != [3, 2, 0, 2] or groups[0]["count"] != 7:
		return "the surveyors count %s ranks, %d in all; expected [3, 2, 0, 2] and 7" % [groups[0]["ranks"], groups[0]["count"]]
	if groups[1]["ranks"] != [0, 0, 1]:
		return "the shield technician counts %s" % [groups[1]["ranks"]]
	return ""


func test_a_full_crews_ranks_add_up_and_its_totals_are_member_by_member() -> String:
	var profile: Profile = _crew(FULL)
	var roles: CrewRoles = _roles()
	var ranks: CrewRanks = CrewRanks.shipped()
	var hundredths: Dictionary[String, int] = {}
	var counted: Dictionary[String, Array] = {}
	for member: Dictionary in profile.crew:
		var role: String = member[Profile.CREW_ROLE]
		var rank: int = Profile.rank_of(member)
		hundredths[role] = hundredths.get(role, 0) + ranks.scaled(roles.benefit_amount(role), rank)
		var held: Array = counted.get(role, [0, 0, 0, 0])
		held[mini(rank, ranks.count()) - 1] += 1  # Past the last rank counts as the last.
		counted[role] = held
	for group: Dictionary in CrewGroups.of(profile, roles):
		var role: String = group["role"]
		var held: Array = (group["ranks"] as Array).duplicate()
		held.resize(4)
		held = held.map(func(n: Variant) -> int: return 0 if n == null else int(n))
		if held != counted[role]:
			return "%s counts ranks %s, the crew holds %s" % [role, group["ranks"], counted[role]]
		var sum: int = 0
		for n: int in held:
			sum += n
		if sum != int(group["count"]):
			return "%s's ranks add to %d, its count is %d" % [role, sum, group["count"]]
		var expected: int = mini(CrewRanks.rounded(hundredths[role]), roles.cap(group["stat"]))
		if int(group["total"]) != expected:
			return "%s totals %d, member by member %d" % [role, group["total"], expected]
	return ""


func test_a_full_crews_ranks_are_counted_once_per_crew_count_not_per_card() -> String:
	var hub: HubText = PageRows._crewed(Keep._hub(), FULL)
	for i: int in hub.model.profile.crew.size():
		hub.model.profile.crew[i][Profile.CREW_RANK] = 1 + i % 4
	hub.model.forget_crew()
	var before: int = hub.model.crew_counts
	var groups: Array[Dictionary] = hub.model.crew_groups()
	for ask: int in 20:  # As a frame of the stations and every row and card would ask.
		for group: Dictionary in groups:
			var card: Dictionary = HubCrewFigures.card(hub.model, HubBoard.CREW_PREFIX + str(group["role"]))
			if (card["ranks"] as Array).size() != 4:
				return "the card for %s shows %s" % [group["role"], card["ranks"]]
		HubCrewFigures.figures(hub.model, "")
		hub.model.summary()
	var counts: int = hub.model.crew_counts - before
	return "" if counts == 1 else "the crew was counted %d times, not once" % counts
