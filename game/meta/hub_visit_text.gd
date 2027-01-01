class_name HubVisitText
extends HubText

## The hub text of another pilot's base while this pilot visits it (#3293,
## COOP-7, CRW-2, MP-2): the crew, the ship and the Logbook of a `BaseCard`,
## drawn by the same stations, room and billboard as the pilot's own.
##
## It stands on a profile and a fitting made from the card and kept nowhere, so
## nothing here can reach the visitor's own save. Nothing can be used either:
## only the Co-op station, the visitor's own lobby (`HubOutside`), can be
## chosen, selected on or pressed, and the hangar door shows no buttons.


## The text that shows `card` with the files the pilot's own text `home` reads;
## its outside stations are `home`'s.
static func of(card: BaseCard, home: HubText) -> HubVisitText:
	var own: HubModel = home.model
	var shown: HubModel = HubModel.create(own.config, profile_of(card), own.roles, own.components, own.tree,
		FittingSlots.copy(card.fitting), own.ship_data)
	shown.parts = own.parts
	var text: HubVisitText = HubVisitText.new(shown)
	text.outside = home.outside
	return text


## Shows `card`, a later one of the same base (#3338), with the station, screen and row
## in use kept.
func take(card: BaseCard) -> void:
	model.profile = profile_of(card)
	model.fitting = FittingSlots.copy(card.fitting)
	HubKeepRenew.after_deal(self)


## A profile with what `card` says of its pilot and nothing else. A miner
## without a rank yet (0 on the card) has none here either.
static func profile_of(card: BaseCard) -> Profile:
	var profile: Profile = Profile.new()
	for i: int in card.crew_roles.size():
		var member: Dictionary = {Profile.CREW_ID: "%s%d" % [CrewRoster.ID_PREFIX, i + 1], Profile.CREW_ROLE: card.crew_roles[i]}
		if card.crew_ranks[i] > 0:
			member[Profile.CREW_RANK] = card.crew_ranks[i]
		if card.brought.has(i):
			member[Profile.CREW_STORY] = card.brought[i]
		profile.crew.append(member)
	profile.story_seed = card.story_seed
	profile.empty_places = CrewPlaces.read(card.empty_places)
	profile.stats = ProfileStats.from_dict(card.stats.to_dict())
	return profile


## Only an outside station can be chosen; any other id is no station here.
func choose_station(id: String) -> void:
	super.choose_station(id if HubOutside.is_outside(id) else "")


func read_ahead(_id: String) -> bool:
	return false


func selected() -> Dictionary:
	return super.selected() if HubOutside.is_outside(station) else {}


func press() -> String:
	return super.press() if HubOutside.is_outside(station) else ""


## No launch, no waiting run and no shaft on a teammate's hangar door.
func door() -> Array[Dictionary]:
	return []
