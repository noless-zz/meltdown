extends RefCounted

## What a visitor sees of a pilot's base, and that record as bytes (#3291, COOP-7).

const FittingTests := preload("res://tests/test_fitting.gd")
const STORY_SEED: int = 2147483647


static func _roles() -> CrewRoles:
	return CrewRoles.parse_json(FileAccess.get_file_as_string(CrewRoles.ROLES_FILE))


## A pilot with `miners` miners of every role and rank, mixed.
static func _profile(miners: int) -> Profile:
	var profile: Profile = Profile.new()
	var roles: CrewRoles = _roles()
	for i: int in miners:
		@warning_ignore("integer_division")
		profile.crew.append({Profile.CREW_ID: "crew-%d" % (i + 1), Profile.CREW_ROLE: roles.pick(i),
			Profile.CREW_RANK: (i * 7 + i / 5) % CrewRanks.shipped().count() + 1})
	profile.story_seed = STORY_SEED
	profile.bank({"scrap_alloy": 41})
	profile.crafted = ["needle_gun", "mine_scanner"]
	for i: int in ProfileStats.KEYS.size():
		profile.stats.set(ProfileStats.KEYS[i], 1000000007 * (i * 3 + 1))
	return profile


## Every slot filled, one gun twice.
static func _fitting() -> Fitting:
	var fitting: Fitting = Fitting.new()
	fitting.primary = ["needle_gun", "needle_gun"]
	var tree: UpgradeTree = FittingTests._tree()
	for upgrade: UpgradeDef in tree.upgrades:
		if upgrade.kind == "secondary" and fitting.secondary.has(""):
			fitting.secondary[fitting.secondary.find("")] = upgrade.id
		elif upgrade.kind == "module" and fitting.utility.size() < Fitting.UTILITY_MAX:
			fitting.utility.append(upgrade.id)
		elif Fitting.PART_KEYS.has(upgrade.kind):
			fitting.parts[upgrade.kind] = upgrade.id
	return fitting


static func _card(miners: int = 9) -> BaseCard:
	return BaseCard.of(_profile(miners), _fitting(), _roles())


static func _read(bytes: PackedByteArray) -> BaseCard:
	return BaseCardBytes.read(bytes, _roles(), FittingTests._tree())


## "" when `bytes` are refused with a reason holding `why` ("" for any) and nothing is kept.
static func _refused(bytes: PackedByteArray, why: String) -> String:
	var card: BaseCard = _read(bytes)
	if card.error == "" or (why != "" and not card.error.contains(why)):
		return "wanted a refusal with \"%s\", got \"%s\"" % [why, card.error]
	return "" if card.equals(BaseCard.failed(card.error)) else "a refused card kept something"


## `bytes` with the one `from` in them replaced by `to`, a text of the same length.
static func _swapped(bytes: PackedByteArray, from: String, to: String) -> PackedByteArray:
	var changed: PackedByteArray = bytes.duplicate()
	@warning_ignore("integer_division")
	var at: int = bytes.hex_encode().find(from.to_ascii_buffer().hex_encode()) / 2
	for i: int in to.length():
		changed[at + i] = to.unicode_at(i)
	return changed


func test_a_card_holds_what_a_visitor_sees() -> String:
	var profile: Profile = _profile(40)
	var fitting: Fitting = _fitting()
	var card: BaseCard = BaseCard.of(profile, fitting, _roles())
	if card.error != "":
		return card.error
	for i: int in 40:
		if card.crew_roles[i] != profile.crew[i][Profile.CREW_ROLE] or card.crew_ranks[i] != profile.crew[i][Profile.CREW_RANK]:
			return "miner %d has another role or rank" % (i + 1)
	if card.crew_roles.size() != 40 or card.crew_ranks.size() != 40:
		return "another number of miners"
	if FittingSlots.filled(card.fitting).size() != 4 + Fitting.UTILITY_MAX + Fitting.PART_KEYS.size():
		return "only these slots are filled: %s" % [FittingSlots.filled(card.fitting)]
	if card.fitting.to_json() != fitting.to_json() or card.story_seed != STORY_SEED:
		return "another ship or story seed"
	return "" if card.stats.equals(profile.stats) else "other numbers in the logbook"


func test_nothing_else_of_the_profile_is_in_it() -> String:
	var names: Array[String] = []
	for property: Dictionary in BaseCard.new().get_property_list():
		if int(property["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE:
			names.append(property["name"])
	names.sort()
	if names != ["brought", "crew_ranks", "crew_roles", "empty_places", "error", "fitting", "stats", "story_seed"]:
		return "a card has %s" % [names]
	# What stays at home changes no byte either.
	var profile: Profile = _profile(9)
	profile.bank({"core_glass": 12})
	profile.crafted.append("wide_radar")
	for member: Dictionary in profile.crew:
		member[Profile.CREW_ID] = "other-%s" % member[Profile.CREW_ID]
	var bytes: PackedByteArray = BaseCardBytes.write(BaseCard.of(profile, _fitting(), _roles()))
	return "" if bytes == BaseCardBytes.write(_card()) else "components, unlocks or ids change the bytes"


func test_making_a_card_changes_neither_profile_nor_fitting() -> String:
	var profile: Profile = _profile(30)
	var fitting: Fitting = _fitting()
	var before: Array[String] = [profile.to_json(), fitting.to_json()]
	var card: BaseCard = BaseCard.of(profile, fitting, _roles())
	card.crew_roles[0] = "changed"
	card.crew_ranks[0] = 0
	card.stats.runs_won += 1
	card.fitting.primary[0] = ""
	card.fitting.utility.clear()
	card.fitting.parts["hull"] = ""
	return "" if before == [profile.to_json(), fitting.to_json()] else "the profile or the fitting changed"


func test_a_card_comes_back_from_its_bytes_unchanged() -> String:
	for miners: int in [0, 1, 9, 1000]:
		var card: BaseCard = _card(miners)
		var bytes: PackedByteArray = BaseCardBytes.write(card)
		var back: BaseCard = _read(bytes)
		if back.error != "" or not back.equals(card):
			return "%d miners: %s" % [miners, back.error if back.error != "" else "another card"]
		if back.crew_roles.size() != miners or bytes.size() >= 2048:
			return "%d miners back from %d take %d bytes" % [back.crew_roles.size(), miners, bytes.size()]
	var empty: BaseCard = BaseCard.of(Profile.new(), Fitting.new(), _roles())
	return "" if _read(BaseCardBytes.write(empty)).equals(empty) else "a new pilot's card changed"


func test_a_gap_in_the_slots_stays_a_gap() -> String:
	var fitting: Fitting = Fitting.new()
	fitting.primary[1] = "needle_gun"
	fitting.utility = ["", "mine_scanner", ""]
	var card: BaseCard = BaseCard.of(_profile(1), fitting, _roles())
	var back: BaseCard = _read(BaseCardBytes.write(card))
	if back.fitting.primary != ["", "needle_gun"] or back.fitting.utility != ["", "mine_scanner"]:
		return "%s and %s" % [back.fitting.primary, back.fitting.utility]
	return "" if back.equals(card) else "another card"


func test_ranks_read_as_they_do_at_home() -> String:
	var profile: Profile = _profile(3)
	profile.crew[0].erase(Profile.CREW_RANK)
	profile.crew[1][Profile.CREW_RANK] = 900
	profile.crew[2][Profile.CREW_RANK] = 2
	var card: BaseCard = BaseCard.of(profile, Fitting.new(), _roles())
	if card.crew_ranks != [0, CrewRanks.shipped().count(), 2]:
		return "ranks %s" % [card.crew_ranks]
	return "" if _read(BaseCardBytes.write(card)).equals(card) else "another card"


func test_no_card_is_made_from_what_cannot_be_shown() -> String:
	var profile: Profile = _profile(3)
	profile.crew[1][Profile.CREW_ROLE] = "cook"
	var card: BaseCard = BaseCard.of(profile, _fitting(), _roles())
	if not card.error.contains("cook") or not BaseCardBytes.write(card).is_empty():
		return "an unknown role: \"%s\"" % card.error
	if BaseCard.of(null, _fitting(), _roles()).error == "" or BaseCard.of(profile, null, _roles()).error == "" \
			or BaseCard.of(_profile(1), _fitting(), null).error == "":
		return "a card without a profile, a fitting or roles"
	return "" if BaseCardBytes.read(BaseCardBytes.write(_card()), _roles(), null).error != "" else "read without a tree"


func test_more_kinds_of_miner_than_a_byte_counts_are_not_written() -> String:
	var card: BaseCard = BaseCard.new()
	for kind: int in 256:
		card.crew_roles.append("role_%d" % kind)
		card.crew_ranks.append(1)
	if not BaseCardBytes.write(card).is_empty():
		return "256 kinds were written"
	card.crew_roles.pop_back()
	card.crew_ranks.pop_back()
	return "" if not BaseCardBytes.write(card).is_empty() else "255 kinds were not"


func test_the_stories_are_those_told_at_home() -> String:
	var home: CrewStories = CrewStories.shipped(_roles())
	var seen: Dictionary[String, bool] = {}
	for story_seed: int in [StorySeed.NONE, 1, 77, STORY_SEED]:
		var profile: Profile = _profile(150)
		profile.story_seed = story_seed
		var bytes: PackedByteArray = BaseCardBytes.write(BaseCard.of(profile, _fitting(), _roles()))
		var told: Array[String] = _read(bytes).stories(CrewStories.shipped(_roles()))
		if told.size() != 150 or told.has("") or told != home.of_crew(profile):
			return "seed %d: other stories than at home" % story_seed
		seen[str(told)] = true
	return "" if seen.size() == 4 else "the seed changes no story"


func test_bytes_cut_short_or_too_long_are_refused() -> String:
	var bytes: PackedByteArray = BaseCardBytes.write(_card())
	for size: int in bytes.size():
		var message: String = _refused(bytes.slice(0, size), "")
		if message != "":
			return "%d of %d bytes: %s" % [size, bytes.size(), message]
	bytes.append(0)
	return _refused(bytes, "9 miners but 10 bytes")


func test_unknown_names_are_refused() -> String:
	var bytes: PackedByteArray = BaseCardBytes.write(_card())
	var cases: Dictionary[String, String] = {
		"surveyor": "surveyer", "primary[1]": "primary[2]", "utility[3]": "utility[4]", "engine": "engime"}
	for from: String in cases:
		var message: String = _refused(_swapped(bytes, from, cases[from]), "\"%s\"" % cases[from])
		if message != "":
			return message
	var twice: String = _refused(_swapped(bytes, "primary[1]", "primary[0]"), "twice")
	if twice != "":
		return twice
	return _refused(_swapped(bytes, "surveyor", "surve\nor"), "character 10")


func test_numbers_out_of_range_are_refused() -> String:
	var bytes: PackedByteArray = BaseCardBytes.write(_card(1))
	var newer: PackedByteArray = bytes.duplicate()
	newer[0] = BaseCardBytes.VERSION + 1
	var seed_wrong: PackedByteArray = bytes.duplicate()
	seed_wrong[4] = 255
	var counter: PackedByteArray = bytes.duplicate()
	counter[12] = 255
	# The end is: the kind's rank, no empty places (4), no stories (1) brought by nobody (4), four bytes of count, the one miner.
	var rank: PackedByteArray = bytes.duplicate()
	rank[-15] = CrewRanks.shipped().count() + 1
	var kind: PackedByteArray = bytes.duplicate()
	kind[-1] = 1
	var many: PackedByteArray = bytes.duplicate()
	many[-2] = 255
	for message: String in [_refused(newer, "version %d" % newer[0]), _refused(seed_wrong, "story seed"),
			_refused(counter, "runs_started"), _refused(rank, "unknown rank 5"), _refused(kind, "of kind 2 of 1"),
			_refused(many, "miners but 1 bytes")]:
		if message != "":
			return message
	return ""


func test_an_upgrade_not_known_here_leaves_its_slot_empty() -> String:
	var bytes: PackedByteArray = BaseCardBytes.write(_card())
	var expected: BaseCard = _card()
	expected.fitting.parts["hull"] = ""
	var hull: String = _fitting().parts["hull"]
	var strange: BaseCard = _read(_swapped(bytes, hull, "zz_newer_plating".rpad(hull.length(), "z").left(hull.length())))
	if strange.error != "" or not strange.equals(expected):
		return "an unknown upgrade: \"%s\", hull \"%s\"" % [strange.error, strange.fitting.parts["hull"]]
	# One that is known, but goes in no slot of that kind here.
	var odd: BaseCard = _card()
	odd.fitting.primary[1] = "mine_scanner"
	var back: BaseCard = _read(BaseCardBytes.write(odd))
	return "" if back.error == "" and back.fitting.primary == ["needle_gun", ""] else "a module in a gun's slot: %s" % [back.fitting.primary]


func test_damaged_bytes_never_crash() -> String:
	var bytes: PackedByteArray = BaseCardBytes.write(_card())
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = 3291
	var roles: CrewRoles = _roles()
	var tree: UpgradeTree = FittingTests._tree()
	var refused: int = 0
	for _i: int in 1500:
		var damaged: PackedByteArray = bytes.duplicate()
		for _j: int in random.randi_range(1, 3):
			damaged[random.randi_range(0, damaged.size() - 1)] = random.randi_range(0, 255)
		var card: BaseCard = BaseCardBytes.read(damaged, roles, tree)
		if card.error != "":
			refused += 1
		elif not BaseCardBytes.read(BaseCardBytes.write(card), roles, tree).equals(card):
			return "a card that was accepted does not survive its own bytes"
	return "" if refused > 200 else "only %d of 1500 were refused" % refused
