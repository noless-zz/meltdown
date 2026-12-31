class_name DealSteps
extends RefCounted

## The steps that carry out an approved deal between two saves, so that a cut at
## any moment loses and doubles nothing (#3334, COOP-8, MP-8, decision record
## 0031, "When a headset drops out in the middle"):
##
## 1. `set_aside`: the first pilot's goods leave their store and wait in the save.
## 2. `complete`: the second pilot gives, takes and notes the deal's number. This
##    one write decides that the deal is done.
## 3. `settle`: the first pilot takes what they get, as the note is there. At a
##    later contact the same call asks the note again, and without one the goods
##    come back.
## 4. `forget_notes`: the second pilot's note goes once the first has settled.
##
## Each step is one write of one save. It returns "" or the reason it did nothing,
## and the profile in memory then is as it was, like the file. A step done again
## changes nothing.
##
## Two things only the caller can know. The first pilot may ask for the note only
## when step 2 can no longer happen, so the second never does it for a deal whose
## connection has gone. And no step of a deal may be sent again once its note is
## forgotten, as nothing then tells it from a new one.

var _stories: CrewStories
var _roles: CrewRoles
var _ranks: CrewRanks
var _components: ComponentList


## `ranks` is the shipped file's when null.
func _init(stories: CrewStories, roles: CrewRoles, components: ComponentList, ranks: CrewRanks = null) -> void:
	_stories = stories
	_roles = roles
	_components = components
	_ranks = ranks if ranks != null else CrewRanks.shipped()


## Step 1, on the first pilot's save. Everything that could stop a later step here
## is asked now, before anything has moved.
func set_aside(profile: Profile, store: ProfileStore, deal: PilotDeal) -> String:
	var problem: String = _problem(profile, deal)
	if problem != "":
		return problem
	var earlier: PilotDeal = profile.deals.pending_with(deal.other)
	if earlier != null:
		return "" if earlier.same_as(deal) else "an earlier deal with this pilot is not settled yet"
	var changed: Profile = _copy(profile)
	problem = _take(changed, deal.gives)
	if problem != "":
		return problem
	# A copy: the caller may go on changing its own.
	changed.deals.pending.append(PilotDeal.read(deal.to_dict()))
	return _save(profile, changed, store)


## Step 2, on the second pilot's save, with the deal as they see it.
func complete(profile: Profile, store: ProfileStore, deal: PilotDeal) -> String:
	var problem: String = _problem(profile, deal)
	if problem != "":
		return problem
	if profile.deals.noted_with(deal.other).has(deal.number):
		return ""
	var changed: Profile = _copy(profile)
	problem = _take(changed, deal.gives)
	if problem == "":
		problem = _put(changed, deal.gets)
	if problem != "":
		return problem
	changed.deals.add_note(deal)
	return _save(profile, changed, store)


## Step 3 and the next contact, on the first pilot's save: ends the deal pending
## with pilot `other`, whose notes for this pilot are `noted`
## (`DealBook.noted_with`).
func settle(profile: Profile, store: ProfileStore, other: int, noted: Array[int]) -> String:
	var deal: PilotDeal = profile.deals.pending_with(other)
	if deal == null:
		return ""
	var changed: Profile = _copy(profile)
	var problem: String = _put(changed, deal.gets if noted.has(deal.number) else deal.gives)
	if problem != "":
		return problem
	changed.deals.pending.erase(changed.deals.pending_with(other))
	return _save(profile, changed, store)


## Drops the notes for pilot `other`, on the second pilot's save, but for a deal
## that is still pending there: `still_pending` is its number, or `StorySeed.NONE`.
func forget_notes(profile: Profile, store: ProfileStore, other: int, still_pending: int) -> String:
	var kept: Array[Dictionary] = profile.deals.notes.filter(func(note: Dictionary) -> bool:
		return note[PilotDeal.OTHER] != other or note[PilotDeal.NUMBER] == still_pending)
	if kept.size() == profile.deals.notes.size():
		return ""
	var changed: Profile = _copy(profile)
	changed.deals.notes = kept
	return _save(profile, changed, store)


## Why `profile` cannot take part in `deal`, whatever it has in store.
func _problem(profile: Profile, deal: PilotDeal) -> String:
	if CrewRankSpread.needed(profile):
		return "the crew has no ranks yet"
	if profile.lasting_number == StorySeed.NONE:
		return "the profile has no lasting number"
	# As after copying a save to a second headset: a third copy could answer for it.
	if profile.lasting_number == deal.other:
		return "both pilots have the same save"
	var problem: String = PilotDeal.problem(deal.to_dict())
	if problem != "":
		return "the deal's %s" % problem
	for goods: DealGoods in [deal.gives, deal.gets]:
		problem = _unknown(goods)
		if problem != "":
			return problem
	return ""


## What in `goods` this build does not have. Asked of both sides, so that goods
## set aside can always be taken back and what was agreed always be taken.
func _unknown(goods: DealGoods) -> String:
	if _components == null or _components.error != "":
		return "no components to read the deal with"
	var known: Array[String] = _components.ids()
	for id: String in goods.components:
		if not known.has(id):
			return "unknown component \"%s\"" % id
	return CrewHandover.receive(Profile.new(), goods.miners, _roles, _ranks)


## Takes `goods` out of `profile`.
func _take(profile: Profile, goods: DealGoods) -> String:
	for id: String in goods.components:
		if profile.count_of(id) < goods.components[id]:
			return "%d of \"%s\" to give, but only %d banked" % [goods.components[id], id, profile.count_of(id)]
	profile.spend(goods.components)
	if goods.miners.is_empty():
		return ""
	if _stories == null or _stories.error != "":
		return "no stories to know the miners by"
	# The list names miners by what both pilots see of them, as an id means nothing
	# to the other. Whichever of two alike goes makes no difference to anybody.
	var told: Array[String] = _stories.of_crew(profile)
	var ids: Array[String] = []
	for miner: Dictionary in goods.miners:
		var id: String = _find(profile, told, miner, ids)
		if id == "":
			return "no %s of rank %d with that story in the crew" % [miner[Profile.CREW_ROLE], miner[Profile.CREW_RANK]]
		ids.append(id)
	return CrewHandover.give(profile, ids, _stories).error


## The id of a crew member like `miner` who is not in `taken`; "" for none.
static func _find(profile: Profile, told: Array[String], miner: Dictionary, taken: Array[String]) -> String:
	for i: int in profile.crew.size():
		var member: Dictionary = profile.crew[i]
		if member[Profile.CREW_ROLE] == miner[Profile.CREW_ROLE] and Profile.rank_of(member) == miner[Profile.CREW_RANK] \
				and told[i] == miner[Profile.CREW_STORY] and not taken.has(member[Profile.CREW_ID]):
			return member[Profile.CREW_ID]
	return ""


## Adds `goods` to `profile`.
func _put(profile: Profile, goods: DealGoods) -> String:
	var problem: String = _unknown(goods)
	if problem == "":
		problem = CrewHandover.receive(profile, goods.miners, _roles, _ranks)
	if problem == "":
		profile.bank(goods.components)
	return problem


## A profile to try a step on, by way of the text it is saved as.
static func _copy(profile: Profile) -> Profile:
	return Profile.parse_json(profile.to_json())


## Writes `changed`, and only then changes `profile`, which the base goes on using.
static func _save(profile: Profile, changed: Profile, store: ProfileStore) -> String:
	if not store.save(changed):
		return store.message
	profile.banked.assign(changed.banked)
	profile.crew.assign(changed.crew)
	profile.empty_places.assign(changed.empty_places)
	profile.deals = changed.deals
	return ""
