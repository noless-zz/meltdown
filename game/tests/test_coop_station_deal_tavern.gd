extends "res://tests/hub_renewal_checks.gd"

## The new ship and card after a deal beside the base that follows it (#3367; PRF-2,
## COOP-8): in the main scene, where the tavern is drawn anew in the dark as well.

const SHIP: String = "ship"
const CARD: String = "card"
const BASE: String = "base"
const TAVERN: String = "tavern"
const IN_ORDER: Array[String] = [BASE, BASE, BASE, SHIP, CARD, TAVERN]

var _now: Array[String] = []


func test_the_ship_and_card_share_no_frame_with_the_base() -> String:
	var problem: String = _ready_to_deal()
	var did: Array[Array] = []
	for frame: int in AFTER_MAX:
		did.append(_one_frame())
	if problem == "" and did.any(func(now: Array) -> bool: return now.size() > 1):
		problem = "one frame did %s" % [did.filter(func(now: Array) -> bool: return now.size() > 1)]
	var order: Array = did.filter(func(now: Array) -> bool: return not now.is_empty()).map(func(now: Array) -> String: return now[0])
	if problem == "" and order.slice(0, IN_ORDER.size()) != IN_ORDER:
		problem = "it went %s" % [order]
	return _done(problem)


## A second deal is over while the tavern is still being drawn for the first.
func test_a_deal_during_the_dark_waits_for_the_tavern() -> String:
	var problem: String = _ready_to_deal()
	if problem == "" and not _until(_hub.visit.working):
		problem = "the tavern is never drawn again"
	_hub.coop.deals.moved = true
	_hub.coop.cards.renew(_hub.coop)
	var did: Array[String] = []
	for frame: int in AFTER_MAX:
		var now: Array[String] = _one_frame()
		if problem == "" and now.size() > 1:
			problem = "one frame did %s" % [now]
		did.append_array(now)
	if problem == "" and (did.count(SHIP) != 1 or did.count(CARD) != 1 or did.count(BASE) != 3):
		problem = "it went %s" % [did]
	if problem == "" and did.find(BASE) < did.rfind(TAVERN):
		problem = "the base did not wait: %s" % [did]
	return _done(problem)


## The scene's pilot gives a miner away and both have approved; what takes long is watched.
func _ready_to_deal() -> String:
	var problem: String = _open(1)
	if problem == "":
		problem = _meet(1)
	if problem == "":
		problem = _agree([HubTransfer.MINERS, "kind:%s:1" % _hub.run.roles.ids[2], HubTransfer.MORE, HubTransfer.BACK,
			HubTransfer.BACK] as Array[String], [] as Array[String])
	var ship: Callable = _hub.coop._ship
	_hub.coop._ship = func() -> String:
		_now.append(SHIP)
		return ship.call()
	var card: Callable = _hub.coop.cards._own
	_hub.coop.cards._own = func() -> BaseCard:
		_now.append(CARD)
		return card.call()
	return problem


func _one_frame() -> Array[String]:
	_now = []
	var base: int = _hub.renewal._steps.size()
	var tavern: int = _hub.visit._steps.size()
	_step()
	OS.delay_usec(200)
	if _hub.renewal._steps.size() != base:
		_now.append(BASE)
	if _hub.visit._steps.size() < tavern:
		_now.append(TAVERN)
	return _now
