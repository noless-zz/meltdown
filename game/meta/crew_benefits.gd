class_name CrewBenefits
extends RefCounted

## Adds up what the profile's crew gives a run and applies it to a ship's data
## (CRW-1, CRW-3, #1041). Each role names one benefit, and a miner's rank raises
## its amount (CRW-4, #2592); the crew's amounts are summed per stat, rounded to
## a whole number and clamped to the stat's cap from the roles file, so a
## large crew widens options without trivialising early levels (CRW-3).
##
## Pure functions over plain data: the same crew and roles always give the
## same totals whatever order the crew is listed in (ARC-1). The shield goes
## into the ship's data (`apply_to_ship`); the salvage slots and the seconds
## before meltdown reach the simulation as a `CrewBonus` (`bonus`), installed
## by `RunLevelRules` before a run level's first tick (#1386); the map reveal
## is read by the map (#1393). A lost run never changes the crew, so nothing
## here touches run state (RUN-7).

## Benefit stat that raises the ship's `max_shield`.
const SHIELD_STAT: String = "shield_max"
## Ship data key the shield benefit adds to.
const SHIELD_KEY: String = "max_shield"
## Benefit stat that adds slots to the salvage hold.
const SALVAGE_STAT: String = "salvage_slots"
## Benefit stat that adds seconds to the meltdown countdown.
const MELTDOWN_STAT: String = "meltdown_seconds"
## Every key of a whole crew entry, the only shape `_count` takes its short way for.
const ENTRY_KEYS: Array[String] = [Profile.CREW_ID, Profile.CREW_ROLE, Profile.CREW_RANK]
## The same for one who came from another pilot (#3367).
const ARRIVAL_KEYS: Array[String] = [Profile.CREW_ID, Profile.CREW_ROLE, Profile.CREW_RANK, Profile.CREW_STORY]


## Stat to summed amount for the profile's crew, each clamped to its cap in
## `roles`, keys sorted. An empty crew gives `{}`. A member whose role is
## unknown, or whose entry is malformed, is skipped; the reason from
## `CrewRoster.check` is appended to `problems` so the caller can report it
## instead of the run crashing. `ranks` is the shipped file's when null.
static func totals(profile: Profile, roles: CrewRoles, problems: Array[String] = [],
		ranks: CrewRanks = null) -> Dictionary:
	if roles == null or roles.error != "":
		problems.append("no crew roles to read%s" % ("" if roles == null else ": " + roles.error))
		return {}
	if profile == null:
		problems.append("no profile to read")
		return {}
	var known: CrewRanks = ranks if ranks != null else CrewRanks.shipped()
	# Miners by role and rank, `top` places a role. Ranks above the highest known one
	# share its place, because `CrewRanks.scaled` gives them the same amount.
	var top: int = maxi(known.count(), 1)
	var counts: PackedInt32Array = PackedInt32Array()
	counts.resize(roles.ids.size() * top)
	if not _count(profile.crew, roles, top, counts):
		var reason: String = CrewRoster.check(profile, roles)
		if reason != "":
			problems.append(reason)
	if known.error != "":
		problems.append("crew ranks add nothing: %s" % known.error)
	var sums: Dictionary[String, int] = {}  # In hundredths, rounded once at the end.
	for i: int in counts.size():
		if counts[i] == 0:
			continue
		@warning_ignore("integer_division")
		var role: String = roles.ids[i / top]
		var stat: String = roles.benefit_stat(role)
		sums[stat] = sums.get(stat, 0) + counts[i] * known.scaled(roles.benefit_amount(role), i % top + 1)
	var stats: Array[String] = []
	stats.assign(sums.keys())
	stats.sort()
	var result: Dictionary = {}
	for stat: String in stats:
		result[stat] = mini(CrewRanks.rounded(sums[stat]), roles.cap(stat))
	return result


## Copy of `ship_data` (the parsed ship file) with the crew's shield bonus
## added to its `max_shield`, kept inside `ShipTuning.RANGES`. Only the shield
## lives in the ship file; see `bonus` for the rest. `ship_data` is never edited.
static func apply_to_ship(ship_data: Dictionary, crew_totals: Dictionary) -> Dictionary:
	var ship: Dictionary = ship_data.duplicate(true)
	if not crew_totals.has(SHIELD_STAT) or not ship.has(SHIELD_KEY):
		return ship
	var bounds: Array = ShipTuning.RANGES[SHIELD_KEY]
	var raised: float = float(ship[SHIELD_KEY]) + float(crew_totals[SHIELD_STAT])
	ship[SHIELD_KEY] = clampf(raised, float(bounds[0]), float(bounds[1]))
	return ship


## The salvage slots and seconds before meltdown of `crew_totals` (already
## capped by `totals`) as the simulation's `CrewBonus`. Zero without either;
## a value core refuses comes back with `error` set and is not installed.
static func bonus(crew_totals: Dictionary) -> CrewBonus:
	return CrewBonus.of(int(crew_totals.get(SALVAGE_STAT, 0)), int(crew_totals.get(MELTDOWN_STAT, 0)))


## Adds each miner with a known role to `counts` (see `totals`). True when every
## entry was seen to be one `CrewRoster.check` accepts; false when only `check`
## can tell. The base counts 1000 miners in the frame it opens (#2727, PRF-2), so
## the walk asks of an entry only what a whole one needs and leaves naming what is
## wrong to `check`, which alone takes several times as long as this walk.
static func _count(crew: Array[Dictionary], roles: CrewRoles, top: int, counts: PackedInt32Array) -> bool:
	var places: Dictionary = {}  # Role to where its rank 1 is counted. Untyped, so a bad role may be asked for.
	for i: int in roles.ids.size():
		places[roles.ids[i]] = i * top
	var seen: Dictionary = {}
	var fit: Dictionary = {}  # The stories seen to fit, as many miners tell the same.
	var whole: bool = true
	for member: Dictionary in crew:
		if (member.size() == ENTRY_KEYS.size() and member.has_all(ENTRY_KEYS)) or _is_arrival(member, fit):
			var id: Variant = member[Profile.CREW_ID]
			var role: Variant = member[Profile.CREW_ROLE]
			var rank: Variant = member[Profile.CREW_RANK]
			var place: int = places.get(role, -1)
			if place >= 0 and role is String and id is String and rank is int and rank >= 1:
				seen[id] = true
				counts[place + mini(rank, top) - 1] += 1
				continue
		whole = false
		var named: String = _role_of(member)
		if places.has(named):
			counts[places[named] + clampi(Profile.rank_of(member), 1, top) - 1] += 1
	return whole and seen.size() == crew.size() and not seen.has("")


## Whether `member` has the keys of one from another pilot and a story `check` accepts.
static func _is_arrival(member: Dictionary, fit: Dictionary) -> bool:
	if member.size() != ARRIVAL_KEYS.size() or not member.has_all(ARRIVAL_KEYS):
		return false
	var story: Variant = member[Profile.CREW_STORY]
	if fit.has(story):
		return true
	if story is not String or CrewStories.unfit(story) != "":
		return false
	fit[story] = true
	return true


## Role id of a crew entry, or "" when the entry has none.
static func _role_of(entry: Variant) -> String:
	if typeof(entry) != TYPE_DICTIONARY:
		return ""
	var member: Dictionary = entry
	var role: Variant = member.get(Profile.CREW_ROLE, "")
	return role if typeof(role) == TYPE_STRING else ""
