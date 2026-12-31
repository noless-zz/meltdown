class_name DealGoods
extends RefCounted

## What one pilot hands over in a deal at the transfer terminal (#3334, COOP-8,
## decision record 0031): counts of banked components, and miners as
## `CrewHandover` sends them. Either may be empty.
##
## `problem` asks only for the form, as goods lie in the save and will come from
## another headset. Whether a component, role or rank exists is for `DealSteps`.

const COMPONENTS: String = "components"
const MINERS: String = "miners"
const KEYS: Array[String] = [COMPONENTS, MINERS]
## Far more than a pilot ever banks, and far below what a save can still count,
## so that no list can make a save unreadable.
const MOST_OF_A_KIND: int = 1000000

## Component id to a count of at least 1.
var components: Dictionary[String, int] = {}
## Each `{"role": String, "rank": int, "story": String}`.
var miners: Array[Dictionary] = []


static func of(counts: Dictionary[String, int], crew: Array[Dictionary] = []) -> DealGoods:
	var goods: DealGoods = DealGoods.new()
	goods.components = counts.duplicate()
	goods.miners = crew.duplicate(true)
	return goods


func to_dict() -> Dictionary:
	return {COMPONENTS: components.duplicate(), MINERS: miners.duplicate(true)}


## What is wrong with `value` as the goods of one pilot; "" when nothing is.
static func problem(value: Variant) -> String:
	if typeof(value) != TYPE_DICTIONARY:
		return "must be an object with \"%s\" and \"%s\"" % [COMPONENTS, MINERS]
	var goods: Dictionary = value
	for key: Variant in goods:
		if not KEYS.has(str(key)):
			return "has unknown key \"%s\"" % str(key)
	if typeof(goods.get(COMPONENTS)) != TYPE_DICTIONARY:
		return "key \"%s\" must map component ids to counts" % COMPONENTS
	var counts: Dictionary = goods[COMPONENTS]
	for id: Variant in counts:
		if typeof(id) != TYPE_STRING or String(id).is_empty():
			return "key \"%s\" must map component ids to counts" % COMPONENTS
		if not Profile.whole_number(counts[id]) or float(counts[id]) < 1.0 or float(counts[id]) > MOST_OF_A_KIND:
			return "component \"%s\" must have a whole count of 1 to %d" % [id, MOST_OF_A_KIND]
	if typeof(goods.get(MINERS)) != TYPE_ARRAY:
		return "key \"%s\" must be a list of miners" % MINERS
	var crew: Array = goods[MINERS]
	for i: int in crew.size():
		var wrong: String = _miner_problem(crew[i])
		if wrong != "":
			return "miner %d %s" % [i + 1, wrong]
	return ""


## Goods of their own from `value`, which `problem` found nothing wrong with, with
## whole numbers as such: JSON gives them as floats.
static func read(value: Dictionary) -> DealGoods:
	var goods: DealGoods = DealGoods.new()
	for id: String in value[COMPONENTS]:
		goods.components[id] = int(value[COMPONENTS][id])
	for miner: Dictionary in value[MINERS]:
		goods.miners.append({Profile.CREW_ROLE: String(miner[Profile.CREW_ROLE]),
			Profile.CREW_RANK: int(miner[Profile.CREW_RANK]), Profile.CREW_STORY: String(miner[Profile.CREW_STORY])})
	return goods


static func _miner_problem(value: Variant) -> String:
	if typeof(value) != TYPE_DICTIONARY:
		return "must be an object"
	var miner: Dictionary = value
	for key: Variant in miner:
		if not CrewHandover.KEYS.has(str(key)):
			return "has unknown key \"%s\"" % str(key)
	if typeof(miner.get(Profile.CREW_ROLE)) != TYPE_STRING or String(miner[Profile.CREW_ROLE]).is_empty():
		return "has no \"%s\"" % Profile.CREW_ROLE
	if not Profile.whole_number(miner.get(Profile.CREW_RANK)) or float(miner[Profile.CREW_RANK]) < 1.0:
		return "must have a whole \"%s\" of at least 1" % Profile.CREW_RANK
	if typeof(miner.get(Profile.CREW_STORY)) != TYPE_STRING:
		return "has no \"%s\"" % Profile.CREW_STORY
	var unfit: String = CrewStories.unfit(String(miner[Profile.CREW_STORY]))
	return "" if unfit == "" else "has a \"%s\" that %s" % [Profile.CREW_STORY, unfit]
