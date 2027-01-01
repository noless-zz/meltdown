class_name DealStock
extends RefCounted

## What a pilot has to hand over at the transfer terminal, by kind (#3337, COOP-8,
## CRW-3, decision record 0031): each banked component, and the miners by role and
## rank. Two miners of one kind give the same, so a pilot chooses how many and not
## who; the one who joined last goes first.
##
## What an unsettled deal has set aside has left the store already. It is counted
## beside it (`aside`), so that the terminal can show where it is.
##
## Reads the profile and changes nothing (MP-2). `sign_of` says cheaply whether a
## stock is still right, as a crew can be 1000 miners.

const COMPONENT: String = "component"
const CREW: String = "crew"

## Each {"key", "group": COMPONENT or CREW, "id": the component's or role's, "name",
## "rank": 0 for a component, "have", "aside"}: every component, then every kind of
## miner there is, in the files' order, also those the pilot has none of.
var kinds: Array[Dictionary] = []
## The profile's `sign_of` as this was counted.
var sign: String = ""

var _crew: Array[Dictionary] = []


## The name of a kind in a count of goods; `rank` is 0 for a component.
static func key_of(id: String, rank: int = 0) -> String:
	return "%s:%d" % [id, rank]


static func of(profile: Profile, roles: CrewRoles, components: ComponentList, ranks: CrewRanks = null) -> DealStock:
	var known: CrewRanks = ranks if ranks != null else CrewRanks.shipped()
	var stock: DealStock = DealStock.new()
	stock.sign = sign_of(profile, components)
	stock._crew = profile.crew
	var have: Dictionary[String, int] = {}
	for member: Dictionary in profile.crew:
		_add(have, key_of(str(member[Profile.CREW_ROLE]), Profile.rank_of(member)), 1)
	var aside: Dictionary[String, int] = {}
	for deal: PilotDeal in profile.deals.pending:
		var gone: Dictionary[String, int] = counts_of(deal.gives.components, deal.gives.miners)
		for key: String in gone:
			_add(aside, key, gone[key])
	for id: String in components.ids():
		stock._put(COMPONENT, id, components.get_kind(id).display_name, 0, profile.count_of(id), aside)
	for role: String in roles.ids:
		for rank: int in range(1, known.count() + 1):
			stock._put(CREW, role, roles.role_name(role), rank, have.get(key_of(role, rank), 0), aside)
	return stock


## Changes whenever something in `profile` does that a stock counts. Whoever joins
## or leaves a crew changes its size or who is last in it; the whole of the last one,
## as an id may be given again.
static func sign_of(profile: Profile, components: ComponentList) -> String:
	var parts: PackedStringArray = [str(profile.crew.size()),
		str(profile.crew[-1]) if not profile.crew.is_empty() else ""]
	for deal: PilotDeal in profile.deals.pending:
		parts.append(str(deal.number))
	for id: String in components.ids():
		parts.append(str(profile.count_of(id)))
	return " ".join(parts)


## How many of each kind are in some goods, in the order they first come.
static func counts_of(components: Dictionary[String, int], miners: Array[Dictionary]) -> Dictionary[String, int]:
	var counts: Dictionary[String, int] = {}
	for id: String in components:
		_add(counts, key_of(id), components[id])
	for miner: Dictionary in miners:
		_add(counts, key_of(str(miner[Profile.CREW_ROLE]), int(miner[Profile.CREW_RANK])), 1)
	return counts


## The kind called `key`, or {}.
func kind(key: String) -> Dictionary:
	for each: Dictionary in kinds:
		if each["key"] == key:
			return each
	return {}


## The goods with `counts` of each kind, never more than there are, in this stock's
## order whatever the order of `counts`. `stories` has each miner's by their id; one
## who came from another pilot has it with them.
func goods(counts: Dictionary[String, int], stories: Dictionary[String, String]) -> DealGoods:
	var out: DealGoods = DealGoods.new()
	for each: Dictionary in kinds:
		var left: int = mini(counts.get(each["key"], 0), each["have"])
		if left <= 0:
			continue
		if each["group"] == COMPONENT:
			out.components[each["id"]] = left
			continue
		for i: int in range(_crew.size() - 1, -1, -1):
			var member: Dictionary = _crew[i]
			if left == 0:
				break
			if member[Profile.CREW_ROLE] == each["id"] and Profile.rank_of(member) == each["rank"]:
				left -= 1
				out.miners.append({Profile.CREW_ROLE: str(each["id"]), Profile.CREW_RANK: int(each["rank"]),
					Profile.CREW_STORY: str(member.get(Profile.CREW_STORY, stories.get(member[Profile.CREW_ID], "")))})
	return out


func _put(group: String, id: String, name: String, rank: int, have: int, aside: Dictionary[String, int]) -> void:
	var key: String = key_of(id, rank)
	kinds.append({"key": key, "group": group, "id": id, "name": name, "rank": rank, "have": have,
		"aside": aside.get(key, 0)})


static func _add(counts: Dictionary[String, int], key: String, more: int) -> void:
	counts[key] = counts.get(key, 0) + more
