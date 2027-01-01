class_name CrewHandover
extends RefCounted

## Miners who go from one pilot's crew to another's (#3333, COOP-8, CRW-5,
## decision record 0031): `give` takes them out of one profile and `receive` puts
## them into the other. Both change everything or nothing, and neither saves.
## When that may happen, and what a cut in between means, is for the deal that
## calls them.
##
## A miner on the way is `{"role": String, "rank": int, "story": String}`. The id
## stays behind, as ids are unique only within one profile.

const KEYS: Array[String] = [Profile.CREW_ROLE, Profile.CREW_RANK, Profile.CREW_STORY]

## The miners `give` took out, in the order asked for.
var miners: Array[Dictionary] = []
## Why it took nobody; "" when it did.
var error: String = ""


## Takes the crew members `ids` out of `profile`, each with the story they tell
## there. Everyone who stays keeps theirs (`CrewPlaces`).
static func give(profile: Profile, ids: Array[String], stories: CrewStories) -> CrewHandover:
	if CrewRankSpread.needed(profile):
		return _refused("the crew has no ranks yet")
	if stories == null or stories.error != "":
		return _refused("no stories to send along%s" % ("" if stories == null else ": " + stories.error))
	var index_of: Dictionary[String, int] = {}
	for i: int in profile.crew.size():
		index_of[String(profile.crew[i][Profile.CREW_ID])] = i
	var leaving: Dictionary[int, bool] = {}
	for id: String in ids:
		if not index_of.has(id):
			return _refused("no crew member \"%s\"" % id)
		if leaving.has(index_of[id]):
			return _refused("crew member \"%s\" is named twice" % id)
		leaving[index_of[id]] = true
	var told: Array[String] = stories.of_crew(profile)
	var handover: CrewHandover = CrewHandover.new()
	for i: int in leaving:
		var member: Dictionary = profile.crew[i]
		handover.miners.append({Profile.CREW_ROLE: String(member[Profile.CREW_ROLE]),
			Profile.CREW_RANK: Profile.rank_of(member), Profile.CREW_STORY: told[i]})
	take_out(profile, leaving)
	return handover


## Takes the crew members at the indexes `leaving` out of `profile`, for a caller that
## knows already what they tell.
static func take_out(profile: Profile, leaving: Dictionary[int, bool]) -> void:
	_empty_places(profile, leaving)
	var places: Array[int] = leaving.keys()
	places.sort()
	places.reverse()
	for i: int in places:
		profile.crew.remove_at(i)


## Adds `arrivals` at the end of `profile`'s crew, as rescued miners join, each
## with a new id. Returns "" or the reason nobody joined. They may come from
## another headset, so nothing in them is trusted. `ranks` is the shipped file's
## when null.
static func receive(profile: Profile, arrivals: Array[Dictionary], roles: CrewRoles, ranks: CrewRanks = null) -> String:
	if CrewRankSpread.needed(profile):
		return "the crew has no ranks yet"
	var wrong: String = problem(arrivals, roles, ranks)
	if wrong == "":
		join(profile, arrivals)
	return wrong


## Why `arrivals` can join no crew here; "" when they can. `ranks` is the shipped
## file's when null.
static func problem(arrivals: Array[Dictionary], roles: CrewRoles, ranks: CrewRanks = null) -> String:
	var known: CrewRanks = ranks if ranks != null else CrewRanks.shipped()
	if roles == null or roles.error != "" or known.error != "":
		return "no crew roles or ranks to read the miners with"
	for i: int in arrivals.size():
		var wrong: String = _problem(arrivals[i], roles, known)
		if wrong != "":
			return "miner %d: %s" % [i + 1, wrong]
	return ""


## Adds `arrivals`, which `problem` found nothing wrong with, to a crew with ranks.
static func join(profile: Profile, arrivals: Array[Dictionary]) -> void:
	var ids: Array[String] = CrewRoster.new_ids(profile, arrivals.size())
	for i: int in arrivals.size():
		profile.crew.append({Profile.CREW_ID: ids[i], Profile.CREW_ROLE: String(arrivals[i][Profile.CREW_ROLE]),
			Profile.CREW_RANK: int(arrivals[i][Profile.CREW_RANK]),
			Profile.CREW_STORY: String(arrivals[i][Profile.CREW_STORY])})


## Notes the places of those in `leaving` (indexes in the crew) who have one.
static func _empty_places(profile: Profile, leaving: Dictionary[int, bool]) -> void:
	var empty: Dictionary[int, bool] = {}
	for gone: Dictionary in profile.empty_places:
		empty[int(gone[CrewPlaces.PLACE])] = true
	var place: int = 0  # Counted along here, as a list of every miner's takes longer than all the rest.
	for i: int in profile.crew.size():
		var member: Dictionary = profile.crew[i]
		if member.has(Profile.CREW_STORY):
			continue
		while empty.has(place):
			place += 1
		if leaving.has(i):
			profile.empty_places.append(CrewPlaces.entry(place, String(member[Profile.CREW_ROLE])))
		place += 1
	profile.empty_places.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a[CrewPlaces.PLACE] < b[CrewPlaces.PLACE])


static func _problem(miner: Dictionary, roles: CrewRoles, ranks: CrewRanks) -> String:
	for key: Variant in miner:
		if not KEYS.has(str(key)):
			return "unknown key \"%s\"" % str(key)
	if typeof(miner.get(Profile.CREW_ROLE)) != TYPE_STRING or not roles.has_role(String(miner[Profile.CREW_ROLE])):
		return "unknown role \"%s\"" % str(miner.get(Profile.CREW_ROLE))
	var rank: Variant = miner.get(Profile.CREW_RANK)
	if not Profile.whole_number(rank) or int(rank) < 1 or int(rank) > ranks.count():
		return "unknown rank %s, the highest is %d" % [str(rank), ranks.count()]
	if typeof(miner.get(Profile.CREW_STORY)) != TYPE_STRING:
		return "no story"
	var unfit: String = CrewStories.unfit(String(miner[Profile.CREW_STORY]))
	return "" if unfit == "" else "the story %s" % unfit


static func _refused(reason: String) -> CrewHandover:
	var handover: CrewHandover = CrewHandover.new()
	handover.error = reason
	return handover
