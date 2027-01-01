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

## Set when a deal is coming that takes miners from the crew: `begin_frame` then reads it.
var crew_due: bool = false
## Whether a step has written the save since `begin_frame`, which is enough for one frame.
var wrote: bool = false

var _stories: CrewStories
var _roles: CrewRoles
var _ranks: CrewRanks
var _components: ComponentList
## What the crew last asked about tells; null before.
var _told: CrewTold = null


## `ranks` is the shipped file's when null.
func _init(stories: CrewStories, roles: CrewRoles, components: ComponentList, ranks: CrewRanks = null) -> void:
	_stories = stories
	_roles = roles
	_components = components
	_ranks = ranks if ranks != null else CrewRanks.shipped()


## Works out what `profile`'s miners tell, unless that is known. With a crew of 1000 it
## takes as long as the rest of a step, so a caller who sees a deal coming asks for it on
## an earlier frame. A step asks by itself for a crew that is not the one known.
func know_crew(profile: Profile) -> void:
	if _stories != null and _stories.error == "" and (_told == null or not _told.fits(profile)):
		_told = CrewTold.of(profile, _stories)


## A new frame, before any step of it, for `profile`'s deals.
func begin_frame(profile: Profile) -> void:
	wrote = false
	if crew_due:
		crew_due = false
		know_crew(profile)


## Step 1, on the first pilot's save. Everything that could stop a later step here
## is asked now, before anything has moved.
func set_aside(profile: Profile, store: ProfileStore, deal: PilotDeal) -> String:
	var problem: String = _problem(profile, deal)
	if problem != "":
		return problem
	var earlier: PilotDeal = profile.deals.pending_with(deal.other)
	if earlier != null:
		return "" if earlier.same_as(deal) else "an earlier deal with this pilot is not settled yet"
	var changed: Profile = profile.copy()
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
	var changed: Profile = profile.copy()
	problem = _take(changed, deal.gives)
	if problem != "":
		return problem
	_put(changed, deal.gets)
	changed.deals.add_note(deal)
	return _save(profile, changed, store)


## Step 3 and the next contact, on the first pilot's save: ends the deal pending
## with pilot `other`, whose notes for this pilot are `noted`
## (`DealBook.noted_with`).
func settle(profile: Profile, store: ProfileStore, other: int, noted: Array[int]) -> String:
	var deal: PilotDeal = profile.deals.pending_with(other)
	if deal == null:
		return ""
	var goods: DealGoods = deal.gets if noted.has(deal.number) else deal.gives
	var problem: String = "the crew has no ranks yet" if CrewRankSpread.needed(profile) else _unknown(goods)
	if problem != "":
		return problem
	var changed: Profile = profile.copy()
	_put(changed, goods)
	changed.deals.pending.erase(deal)
	return _save(profile, changed, store)


## Drops the notes for pilot `other`, on the second pilot's save, but for a deal
## that is still pending there: `still_pending` is its number, or `StorySeed.NONE`.
func forget_notes(profile: Profile, store: ProfileStore, other: int, still_pending: int) -> String:
	var kept: Array[Dictionary] = profile.deals.notes.filter(func(note: Dictionary) -> bool:
		return note[PilotDeal.OTHER] != other or note[PilotDeal.NUMBER] == still_pending)
	if kept.size() == profile.deals.notes.size():
		return ""
	var changed: Profile = profile.copy()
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
	return CrewHandover.problem(goods.miners, _roles, _ranks)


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
	know_crew(profile)
	# The list names miners by what both pilots see of them, as an id means nothing
	# to the other. Whichever of two alike goes makes no difference to anybody.
	var alike: Dictionary[Array, Array] = _told.alike(profile, goods.miners)
	var leaving: Dictionary[int, bool] = {}
	for miner: Dictionary in goods.miners:
		var places: Array = alike[CrewTold.key_of(miner, miner[Profile.CREW_STORY])]
		if places.is_empty():
			return "no %s of rank %d with that story in the crew" % [miner[Profile.CREW_ROLE], miner[Profile.CREW_RANK]]
		leaving[places.pop_front()] = true
	CrewHandover.take_out(profile, leaving)
	return ""


## Adds `goods`, which `_unknown` found nothing wrong with, to `profile`.
static func _put(profile: Profile, goods: DealGoods) -> void:
	CrewHandover.join(profile, goods.miners)
	profile.bank(goods.components)


## Writes `changed`, and only then changes `profile`, which the base goes on using.
func _save(profile: Profile, changed: Profile, store: ProfileStore) -> String:
	if not store.save(changed):
		return store.message
	wrote = true
	profile.banked.assign(changed.banked)
	profile.crew.assign(changed.crew)
	profile.empty_places.assign(changed.empty_places)
	profile.deals = changed.deals
	return ""
