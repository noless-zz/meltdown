class_name BaseCard
extends RefCounted

## What a visitor sees of a pilot's base (#3291, COOP-7, MP-1, CRW-2). Every
## base is the same room, so a teammate's headset needs only what differs: who
## is in the crew, what is fitted on the ship and the Logbook's numbers.
##
## It is a copy: changing the profile or the fitting later does not change a
## card, and a card never changes them. Nothing else of the profile is in it, so
## components, unlocks and miners' ids stay at home. `BaseCardBytes` writes it
## for sending. Pure data, no simulation state (MP-2).

## Each miner's role, in crew order: the place in the crew decides the story.
var crew_roles: Array[String] = []
## Each miner's rank, in the order of `crew_roles`; 0 for one not dealt one yet.
var crew_ranks: Array[int] = []
## What the miners' stories are given out from (`CrewStories`).
var story_seed: int = StorySeed.NONE
## The stories of miners from another base, by index in `crew_roles` (#3333); "" for
## one who tells none, as when theirs did not fit on the card (`BaseCardFit`).
var brought: Dictionary[int, String] = {}
## The places of miners who went to another pilot (`CrewPlaces`); they are not in
## the crew, but the others' stories depend on them.
var empty_places: Array[Dictionary] = []
## Upgrade id in every slot, "" where the ship file's own choice stays.
var fitting: Fitting = Fitting.new()
## The Logbook's numbers.
var stats: ProfileStats = ProfileStats.new()
## Why there is no card; the rest is then empty. "" for a good one.
var error: String = ""


## The card of the base `profile` and `fitting` make. A miner whose role `roles`
## does not know refuses it: leaving them out would change the stories of
## everyone after them. The same goes for one who left. A rank over the highest
## of `ranks` (the shipped file's when null) counts as the highest, as it does at
## home.
static func of(profile: Profile, fitted: Fitting, roles: CrewRoles, ranks: CrewRanks = null) -> BaseCard:
	if profile == null or fitted == null:
		return failed("no profile or no fitting to show")
	var known: CrewRanks = ranks if ranks != null else CrewRanks.shipped()
	if roles == null or roles.error != "" or known.error != "":
		return failed("no crew roles or ranks to read the crew with")
	var crew_error: String = CrewRoster.check(profile, roles)
	if crew_error == "":
		crew_error = CrewPlaces.problem(profile.empty_places, CrewRoster.own_roles_of(profile).size())
	for gone: Dictionary in profile.empty_places:
		if crew_error == "" and not roles.has_role(gone[CrewPlaces.ROLE]):
			crew_error = "an empty place has unknown role \"%s\"" % gone[CrewPlaces.ROLE]
	if crew_error != "":
		return failed(crew_error)
	var card: BaseCard = BaseCard.new()
	card.crew_roles = CrewRoster.roles_of(profile)
	for rank: int in CrewRoster.ranks_of(profile):
		card.crew_ranks.append(mini(rank, known.count()))
	card.story_seed = profile.story_seed
	card.brought = CrewRoster.brought_of(profile)
	card.empty_places = CrewPlaces.read(profile.empty_places)
	for slot: String in FittingSlots.filled(fitted):
		FittingSlots.put(card.fitting, slot, FittingSlots.get_id(fitted, slot))
	card.stats = ProfileStats.from_dict(profile.stats.to_dict())
	return card


static func failed(reason: String) -> BaseCard:
	var card: BaseCard = BaseCard.new()
	card.error = reason
	return card


func copy() -> BaseCard:
	var card: BaseCard = BaseCard.new()
	card.crew_roles = crew_roles.duplicate()
	card.crew_ranks = crew_ranks.duplicate()
	card.story_seed = story_seed
	card.brought = brought.duplicate()
	card.empty_places = empty_places.duplicate(true)
	card.fitting = FittingSlots.copy(fitting)
	card.stats = ProfileStats.from_dict(stats.to_dict())
	card.error = error
	return card


## Each miner's story in crew order, the ones the pilot sees at home (CRW-5).
func stories(from: CrewStories) -> Array[String]:
	return from.of_roles(story_seed, crew_roles, brought, empty_places)


func equals(other: BaseCard) -> bool:
	return other != null and error == other.error and crew_roles == other.crew_roles \
		and crew_ranks == other.crew_ranks and story_seed == other.story_seed \
		and brought == other.brought and empty_places == other.empty_places \
		and fitting.to_json() == other.fitting.to_json() and stats.equals(other.stats)
