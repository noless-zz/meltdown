class_name CrewRankSpread
extends RefCounted

## The one-time change to a crew saved before ranks existed (CRW-4, #2592,
## decision record 0017, choice 4): every miner gets a rank by the shares in
## `CrewRanks` and a role dealt again by the weights in `CrewRoles`. No miner is
## added or lost, and ids and order stay.
##
## The profile's version is the mark that it was done: `Profile.parse_json`
## leaves an unranked crew at `Profile.RANKLESS_VERSION`, and `apply` moves it to
## `Profile.VERSION`. The seed comes from the crew itself (ARC-1), so a profile
## that is loaded again before its first save gets the same ranks and roles.

## Mixed into the seeds, so ranks and roles are dealt apart and neither shares a
## random stream with another system.
const RANK_SALT: String = "crew_rank_spread"
const ROLE_SALT: String = "crew_role_spread"


## True when `profile`'s crew was saved before ranks existed.
static func needed(profile: Profile) -> bool:
	return profile.version <= Profile.RANKLESS_VERSION


## Deals ranks and roles to `profile`'s crew once. Does nothing to a profile
## that already has ranks. Returns "" or the reason it refused, the profile then
## being unchanged, so a later load with good data files can still do it.
static func apply(profile: Profile, roles: CrewRoles, ranks: CrewRanks) -> String:
	if not needed(profile):
		return ""
	if roles == null or roles.error != "" or roles.ids.is_empty():
		return "no crew roles to deal%s" % ("" if roles == null else ": " + roles.error)
	if ranks == null or ranks.error != "" or ranks.count() == 0:
		return "no crew ranks to deal%s" % ("" if ranks == null else ": " + ranks.error)
	var weights: Array[int] = []
	for id: String in roles.ids:
		weights.append(roles.weight(id))
	var size: int = profile.crew.size()
	var dealt_ranks: Array[int] = _dealt(counts(size, ranks.shares), _seed(profile, RANK_SALT))
	var dealt_roles: Array[int] = _dealt(counts(size, weights), _seed(profile, ROLE_SALT))
	for i: int in size:
		profile.crew[i][Profile.CREW_RANK] = dealt_ranks[i] + 1
		profile.crew[i][Profile.CREW_ROLE] = roles.ids[dealt_roles[i]]
	profile.version = Profile.VERSION
	return ""


## `size` split by `weights`, each part within one of its exact share, and none
## empty when `size` is at least the number of parts. Whole-number arithmetic
## only, so every platform splits alike.
static func counts(size: int, weights: Array[int]) -> Array[int]:
	var total: int = 0
	for weight: int in weights:
		total += weight
	var parts: Array[int] = []
	var left: int = size
	for weight: int in weights:
		@warning_ignore("integer_division")
		parts.append(size * weight / total)
		left -= parts[-1]
	# What rounding down left over goes to the parts furthest below their share.
	for i: int in left:
		parts[_furthest(parts, weights, size, total, false)] += 1
	if size >= weights.size():
		while parts.has(0):
			parts[_furthest(parts, weights, size, total, true)] -= 1
			parts[parts.find(0)] += 1
	return parts


## Index of the part furthest below its exact share, or with `above` the one
## furthest above it that has one to spare. The first wins a tie.
static func _furthest(parts: Array[int], weights: Array[int], size: int, total: int, above: bool) -> int:
	var best: int = -1
	var best_gap: int = 0
	for i: int in parts.size():
		if above and parts[i] < 2:
			continue
		var gap: int = size * weights[i] - parts[i] * total
		if above:
			gap = -gap
		if best == -1 or gap > best_gap:
			best = i
			best_gap = gap
	return best


## One part index per miner, as many of each as `parts` says, in a seeded order.
static func _dealt(parts: Array[int], deal_seed: int) -> Array[int]:
	var deck: Array[int] = []
	for i: int in parts.size():
		for copy: int in parts[i]:
			deck.append(i)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = deal_seed
	for i: int in range(deck.size() - 1, 0, -1):
		var other: int = rng.randi_range(0, i)
		var held: int = deck[i]
		deck[i] = deck[other]
		deck[other] = held
	return deck


static func _seed(profile: Profile, salt: String) -> int:
	var made_of: Array[String] = [salt]
	for member: Dictionary in profile.crew:
		made_of.append(String(member[Profile.CREW_ID]))
		made_of.append(String(member[Profile.CREW_ROLE]))
	return hash(made_of)
