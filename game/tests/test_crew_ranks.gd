extends RefCounted

## Miner rank (CRW-4, #2592, decision record 0017): the ranks file, the rank a
## rescue gives, and the benefits it raises under the caps (CRW-3).

const SHIPPED_LEVELS: Array[int] = [1, 1, 2, 2, 3, 3, 4, 4]


func _roles() -> CrewRoles:
	return CrewRoles.parse_json(FileAccess.get_file_as_string(CrewRoles.ROLES_FILE))


func _crew(role: String, ranks: Array[int]) -> Profile:
	var profile: Profile = Profile.new()
	for rank: int in ranks:
		profile.crew.append({Profile.CREW_ID: "crew-%d" % (profile.crew.size() + 1),
			Profile.CREW_ROLE: role, Profile.CREW_RANK: rank})
	return profile


func test_the_shipped_file_holds_the_bands_of_record_0017() -> String:
	var ranks: CrewRanks = CrewRanks.shipped()
	if ranks.error != "" or ranks.count() != 4 or ranks.shares != [50, 30, 15, 5]:
		return "error '%s', %d ranks, shares %s" % [ranks.error, ranks.count(), ranks.shares]
	for rank: int in range(1, 5):
		if ranks.scaled(1, rank) != 75 + 25 * rank:
			return "rank %d adds %d hundredths" % [rank, ranks.scaled(1, rank)]
	return ""


func test_a_rescue_at_every_level_saves_its_bands_rank() -> String:
	var levels: Dictionary[int, int] = {50: 4}  # Deeper than any run goes today.
	for i: int in SHIPPED_LEVELS.size():
		levels[i + 1] = SHIPPED_LEVELS[i]
	for level: int in levels:
		var profile: Profile = Profile.new()
		var reason: String = CrewRoster.add_rescued(profile, _roles(), 12345, level - 1, 2)
		if reason != "":
			return "level %d refused: %s" % [level, reason]
		var read: Profile = Profile.parse_json(profile.to_json())
		if read.error != "" or read.crew != profile.crew or read.crew.size() != 2:
			return "level %d read back %s '%s'" % [level, read.crew, read.error]
		for member: Dictionary in read.crew:
			if member.get(Profile.CREW_RANK) != levels[level]:
				return "level %d saved rank %s" % [level, member.get(Profile.CREW_RANK)]
	return ""


func test_each_rank_raises_the_role_amount_rounded_to_the_nearest_whole() -> String:
	# Role, ranks of the crew, and the total of the role's stat (record 0017's table).
	var cases: Array[Array] = [
		["shield_tech", [1], 5], ["shield_tech", [2], 6], ["shield_tech", [3], 8], ["shield_tech", [4], 9],
		["shield_tech", [1, 2, 3], 19], ["shield_tech", [2, 2], 13], ["shield_tech", [4, 4], 18],
		["cargo_rigger", [1], 1], ["cargo_rigger", [2], 1], ["cargo_rigger", [3], 2], ["cargo_rigger", [4], 2],
		["reactor_hand", [1, 4], 14], ["surveyor", [1], 1], ["surveyor", [4], 1],
	]
	for case: Array in cases:
		var ranks: Array[int] = []
		ranks.assign(case[1])
		var profile: Profile = _crew(case[0], ranks)
		var stat: String = _roles().benefit_stat(case[0])
		var totals: Dictionary = CrewBenefits.totals(profile, _roles())
		if totals != {stat: case[2]}:
			return "%s of ranks %s give %s, expected %d" % [case[0], ranks, totals, case[2]]
		var group: Dictionary = CrewGroups.of(profile, _roles())[0]
		if group["total"] != case[2]:
			return "the hub lists %d for %s of ranks %s" % [group["total"], case[0], ranks]
	return ""


func test_a_miner_without_a_rank_counts_as_rank_1() -> String:
	var profile: Profile = _crew("shield_tech", [1])
	profile.crew[0].erase(Profile.CREW_RANK)
	var totals: Dictionary = CrewBenefits.totals(profile, _roles())
	return "" if totals == {"shield_max": 5} else "totals %s" % totals


func test_a_thousand_miners_of_every_rank_stay_at_the_caps() -> String:
	var roles: CrewRoles = _roles()
	var profile: Profile = Profile.new()
	for i: int in 1000:
		@warning_ignore("integer_division")
		var rank: int = i / 4 % 4 + 1
		profile.crew.append({Profile.CREW_ID: "crew-%d" % i, Profile.CREW_ROLE: roles.ids[i % 4], Profile.CREW_RANK: rank})
	var totals: Dictionary = CrewBenefits.totals(profile, roles)
	if totals.size() != roles.caps().size():
		return "totals %s" % totals
	for stat: String in roles.caps():
		if totals[stat] != roles.cap(stat):
			return "%s is %d, cap %d" % [stat, totals[stat], roles.cap(stat)]
	return ""


func test_bad_ranks_files_are_errors_naming_the_key() -> String:
	var good: String = "{\"rank\": 1, \"from_level\": 1, \"benefit_percent\": 100, \"share\": 5}"
	var second: String = "{\"rank\": 2, \"from_level\": 3, \"benefit_percent\": 125, \"share\": 5}"
	if CrewRanks.parse_json("{\"ranks\": [%s, %s]}" % [good, second]).error != "":
		return "the good file was refused"
	# The entries and what the error must name.
	var cases: Array[Array] = [
		["", "ranks"], ["3", "rank 1"],
		[good.replace("\"share\": 5", "\"share\": 0"), "share"],
		[good.replace("\"share\": 5", "\"shore\": 5"), "shore"],
		[good.replace(", \"share\": 5", ""), "share"],
		[good.replace("\"from_level\": 1", "\"from_level\": 2"), "from_level"],
		[good.replace("100", "true"), "benefit_percent"],
		[good.replace("100", "110.5"), "benefit_percent"],
		[good + "," + good, "rank 2"],
		[good + "," + second.replace("\"from_level\": 3", "\"from_level\": 1"), "from_level"],
		[good + "," + second.replace("125", "90"), "benefit_percent"],
	]
	for case: Array in cases:
		var ranks: CrewRanks = CrewRanks.parse_json("{\"ranks\": [%s]}" % case[0])
		if not ranks.error.contains(case[1]) or ranks.count() != 0:
			return "%s gave '%s' and %d ranks" % [case[0], ranks.error, ranks.count()]
	var profile: Profile = Profile.new()
	if CrewRoster.add_rescued(profile, _roles(), 1, 0, 1, CrewRanks.parse_json("{}")) == "" or not profile.crew.is_empty():
		return "a rescue joined without readable ranks"
	return ""


func test_a_bad_rank_in_a_profile_is_an_error() -> String:
	for bad: String in ["0", "-1", "1.5", "\"2\"", "true", "null"]:
		var profile: Profile = Profile.parse_json(
			"{\"version\": 4, \"banked\": {}, \"crafted\": [], \"crew\": [{\"id\": \"crew-1\", \"role\": \"surveyor\", \"rank\": %s}]}" % bad)
		if not profile.error.contains("rank"):
			return "rank %s gave '%s'" % [bad, profile.error]
	return ""
