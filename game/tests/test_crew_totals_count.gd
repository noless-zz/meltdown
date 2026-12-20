extends RefCounted

## The crew's totals counted by role and rank in one walk (#2727, PRF-2, CRW-1,
## CRW-3, CRW-4) give what adding the miners up one by one gave, and report the
## same problems, whatever the crew holds and in whatever order.

const FULL: int = 1000


## `CrewRanks` that notes every amount it was asked to scale.
class CountingRanks:
	extends CrewRanks

	var asked: Array[String] = []

	func scaled(amount: int, rank: int) -> int:
		asked.append("%d of rank %d" % [amount, rank])
		return super(amount, rank)

	static func shipped_copy() -> CountingRanks:
		var copy: CountingRanks = CountingRanks.new()
		copy._from_levels = CrewRanks.shipped()._from_levels
		copy._percents = CrewRanks.shipped()._percents
		return copy


func _roles() -> CrewRoles:
	return CrewRoles.parse_json(FileAccess.get_file_as_string(CrewRoles.ROLES_FILE))


func _miner(number: int, role: Variant, rank: Variant) -> Dictionary:
	return {Profile.CREW_ID: "crew-%d" % number, Profile.CREW_ROLE: role, Profile.CREW_RANK: rank}


## `size` miners, roles and ranks in no step with each other.
func _crew(size: int) -> Array[Dictionary]:
	var roles: CrewRoles = _roles()
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 2727
	var crew: Array[Dictionary] = []
	for i: int in size:
		crew.append(_miner(i + 1, roles.ids[rng.randi_range(0, roles.ids.size() - 1)], rng.randi_range(1, 4)))
	return crew


func _profile(crew: Array[Dictionary]) -> Profile:
	var profile: Profile = Profile.new()
	profile.crew = crew
	return profile


## Named crews with something wrong, or at least unusual, in them.
func _odd_crews() -> Dictionary[String, Array]:
	var odd: Dictionary[String, Dictionary] = {
		"unknown role": _miner(90, "dowser", 2),
		"empty role": _miner(90, "", 2),
		"role not a string": _miner(90, 3, 2),
		"role a list": _miner(90, ["shield_tech"], 2),
		"id not a string": {Profile.CREW_ID: 90, Profile.CREW_ROLE: "shield_tech", Profile.CREW_RANK: 2},
		"empty id": {Profile.CREW_ID: "", Profile.CREW_ROLE: "shield_tech", Profile.CREW_RANK: 2},
		"repeated id": _miner(1, "shield_tech", 2),
		"rank 0": _miner(90, "shield_tech", 0),
		"rank below 0": _miner(90, "shield_tech", -3),
		"rank above the highest": _miner(90, "shield_tech", 9),
		"rank a whole float": _miner(90, "shield_tech", 3.0),
		"rank a fraction": _miner(90, "shield_tech", 2.5),
		"rank a string": _miner(90, "shield_tech", "3"),
		"rank true": _miner(90, "shield_tech", true),
		"no rank": {Profile.CREW_ID: "crew-90", Profile.CREW_ROLE: "shield_tech"},
		"no role": {Profile.CREW_ID: "crew-90", Profile.CREW_RANK: 2},
		"no id": {Profile.CREW_ROLE: "shield_tech", Profile.CREW_RANK: 2},
		"another key for the rank": {Profile.CREW_ID: "crew-90", Profile.CREW_ROLE: "shield_tech", "level": 2},
		"a key too many": _miner(90, "shield_tech", 2).merged({"name": "Ada"}),
		"nothing": {},
	}
	var crews: Dictionary[String, Array] = {}
	for label: String in odd:
		var crew: Array[Dictionary] = [_miner(1, "cargo_rigger", 3), odd[label], _miner(2, "reactor_hand", 1)]
		crews[label] = crew
	var every: Array[Dictionary] = _crew(20)
	every.append_array(odd.values())
	crews["all of them"] = every
	return crews


## The totals as they were added up before #2727: every miner read in full, then
## each one's own amount scaled and added.
static func _one_by_one(profile: Profile, roles: CrewRoles, problems: Array[String], ranks: CrewRanks) -> Dictionary:
	var reason: String = CrewRoster.check(profile, roles)
	if reason != "":
		problems.append(reason)
	if ranks.error != "":
		problems.append("crew ranks add nothing: %s" % ranks.error)
	var sums: Dictionary[String, int] = {}
	for member: Dictionary in profile.crew:
		var role: Variant = member.get(Profile.CREW_ROLE, "")
		if typeof(role) != TYPE_STRING or not roles.has_role(role):
			continue
		var stat: String = roles.benefit_stat(role)
		sums[stat] = sums.get(stat, 0) + ranks.scaled(roles.benefit_amount(role), Profile.rank_of(member))
	var stats: Array[String] = []
	stats.assign(sums.keys())
	stats.sort()
	var result: Dictionary = {}
	for stat: String in stats:
		result[stat] = mini(CrewRanks.rounded(sums[stat]), roles.cap(stat))
	return result


## "" when the count equals the one-by-one sum for `crew` as listed, reversed and shuffled.
func _compare(label: String, crew: Array[Dictionary], roles: CrewRoles, ranks: CrewRanks) -> String:
	var reversed: Array[Dictionary] = crew.duplicate()
	reversed.reverse()
	var mixed: Array[Dictionary] = []
	for i: int in crew.size():  # Every other miner first, so nothing here is unseeded.
		mixed.insert(i if i % 2 == 0 else 0, crew[i])
	var first: Dictionary = CrewBenefits.totals(_profile(crew), roles, [], ranks)
	for order: Array[Dictionary] in [crew, reversed, mixed] as Array[Array]:
		var wanted_problems: Array[String] = []
		var wanted: Dictionary = _one_by_one(_profile(order), roles, wanted_problems, ranks)
		var problems: Array[String] = []
		var totals: Dictionary = CrewBenefits.totals(_profile(order), roles, problems, ranks)
		if totals != wanted or totals.keys() != wanted.keys():
			return "%s: totals %s, one by one %s" % [label, totals, wanted]
		if problems != wanted_problems:
			return "%s: problems %s, one by one %s" % [label, problems, wanted_problems]
		if totals != first:
			return "%s: the order changed %s to %s" % [label, first, totals]
	return ""


## The shipped roles with the caps out of reach, so a wrong sum cannot hide under one.
func _uncapped() -> CrewRoles:
	var roles: CrewRoles = _roles()
	for stat: String in roles.caps():
		roles._caps[stat] = 1000000
	return roles


func test_whole_crews_of_every_size_count_as_one_by_one() -> String:
	for size: int in [0, 1, 4, FULL]:
		for roles: CrewRoles in [_roles(), _uncapped()] as Array[CrewRoles]:
			var problem: String = _compare("%d miners" % size, _crew(size), roles, CrewRanks.shipped())
			if problem != "":
				return problem
	return ""


func test_odd_entries_count_and_are_reported_as_one_by_one() -> String:
	var crews: Dictionary[String, Array] = _odd_crews()
	for label: String in crews:
		for roles: CrewRoles in [_roles(), _uncapped()] as Array[CrewRoles]:
			var problem: String = _compare(label, crews[label], roles, CrewRanks.shipped())
			if problem != "":
				return problem
	return ""


func test_unreadable_ranks_count_every_miner_as_rank_1() -> String:
	var unreadable: CrewRanks = CrewRanks.parse_json("{}")
	if unreadable.error == "":
		return "the empty ranks file was accepted"
	return _compare("unreadable ranks", _crew(40), _uncapped(), unreadable)


func test_an_amount_is_scaled_once_for_each_role_and_rank() -> String:
	var ranks: CountingRanks = CountingRanks.shipped_copy()
	var roles: CrewRoles = _roles()
	var crew: Array[Dictionary] = _crew(FULL)
	crew.append(_miner(FULL + 1, "shield_tech", 9))  # Counts with the highest rank.
	crew.append({Profile.CREW_ID: "crew-0", Profile.CREW_ROLE: "shield_tech"})
	CrewBenefits.totals(_profile(crew), roles, [], ranks)
	var most: int = roles.ids.size() * ranks.count()
	if ranks.asked.is_empty() or ranks.asked.size() > most:
		return "%d amounts scaled for %d roles and ranks" % [ranks.asked.size(), most]
	return ""


func test_counting_changes_nothing_on_the_profile() -> String:
	var profile: Profile = _profile(_crew(50))
	var before: String = profile.to_json()
	CrewBenefits.totals(profile, _roles())
	return "" if profile.to_json() == before else "the count changed the profile"
