class_name PilotDeal
extends RefCounted

## A list both pilots approved at the transfer terminal, as one of them sees it
## (#3334, COOP-8, decision record 0031).

const NUMBER: String = "number"
const OTHER: String = "with"
const GIVES: String = "gives"
const GETS: String = "gets"
const KEYS: Array[String] = [NUMBER, OTHER, GIVES, GETS]

## The deal's own number, the same for both pilots. Drawn for each deal
## (`StorySeed.draw`) and never used for a second one.
var number: int = StorySeed.NONE
## The other pilot's lasting number (`Profile.lasting_number`).
var other: int = StorySeed.NONE
var gives: DealGoods = DealGoods.new()
var gets: DealGoods = DealGoods.new()


static func of(deal_number: int, other_pilot: int, given: DealGoods, got: DealGoods) -> PilotDeal:
	var deal: PilotDeal = PilotDeal.new()
	deal.number = deal_number
	deal.other = other_pilot
	deal.gives = given
	deal.gets = got
	return deal


## The same deal as the other pilot sees it, `own` being this pilot's number.
func seen_by_other(own: int) -> PilotDeal:
	return of(number, own, gets, gives)


func same_as(deal: PilotDeal) -> bool:
	return to_dict() == deal.to_dict()


func to_dict() -> Dictionary:
	return {NUMBER: number, OTHER: other, GIVES: gives.to_dict(), GETS: gets.to_dict()}


## What is wrong with the form of `value` as a deal; "" when nothing is.
static func problem(value: Variant) -> String:
	if typeof(value) != TYPE_DICTIONARY:
		return "must be an object"
	var deal: Dictionary = value
	for key: Variant in deal:
		if not KEYS.has(str(key)):
			return "has unknown key \"%s\"" % str(key)
	for key: String in [NUMBER, OTHER]:
		if StorySeed.read(deal.get(key)) == StorySeed.NONE:
			return "key \"%s\" must be a whole number of %d to %d" % [key, StorySeed.MIN, StorySeed.MAX]
	for key: String in [GIVES, GETS]:
		var wrong: String = DealGoods.problem(deal.get(key))
		if wrong != "":
			return "key \"%s\": %s" % [key, wrong]
	return ""


## The deal in `value`, which `problem` found nothing wrong with.
static func read(value: Dictionary) -> PilotDeal:
	return of(int(value[NUMBER]), int(value[OTHER]), DealGoods.read(value[GIVES]), DealGoods.read(value[GETS]))
