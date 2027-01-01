extends RefCounted

## An agreed list changes both saves, between any two pilots of a lobby (#3336,
## COOP-8, MP-1), and every headset then has the two's new card and ship.


func test_the_host_and_a_joiner() -> String:
	return _whole("host", 0, 1, false)


func test_two_joiners_by_room_code() -> String:
	return _whole("code", 1, 2, true)


## The one with the higher lobby id opens the list, so they are second.
func test_whoever_opened_the_list() -> String:
	return _whole("turned", 2, 0, false)


func test_two_deals_one_after_the_other() -> String:
	var bases: CoopDealBases = CoopDealBases.new("two")
	var problem: String = bases.meet()
	var before: Array[String] = bases.total()
	for deal: int in 2:
		if problem == "":
			problem = bases.agree(0, 1)
		if problem == "" and not bases.until(func() -> bool: return bases.told(0).size() + bases.told(1).size() == 2 * deal + 2 \
				and bases.all_clear()):
			problem = "deal %d never ended: %s, %s" % [deal + 1, bases.told(0), bases.told(1)]
	if problem == "" and bases.told(0) + bases.told(1) != ["done", "done", "done", "done"]:
		problem = "they were told %s and %s" % [bases.told(0), bases.told(1)]
	if problem == "" and (bases.total() != before or not bases.settled()):
		problem = "goods lost or doubled"
	return bases.done(problem)


## A list with something that is not there: the save of whoever has not got it refuses.
func test_what_a_pilot_does_not_have_moves_nothing() -> String:
	for poor: int in 2:
		var bases: CoopDealBases = CoopDealBases.new("poor")
		var problem: String = bases.meet()
		if problem == "":
			problem = bases.agree(0, 1)
		var before: Array[String] = bases.total()
		var apart: Array[Array] = [bases.goods(0), bases.goods(1)]
		# As when they built something meanwhile, too late for the terminal to take it off the list.
		if problem == "" and not bases.until(func() -> bool: return bases.desk(poor).is_settling() or bases.desk(poor).deal == null):
			problem = "the list never settled"
		bases.profile_of(poor).banked.clear()
		if problem == "" and not bases.until(func() -> bool: return bases.told(0) == ["nothing"] and bases.told(1) == ["nothing"] \
				and bases.all_clear()):
			problem = "they were told %s and %s" % [bases.told(0), bases.told(1)]
		# The other's save is as it was; this one's was never written without the goods.
		if problem == "" and (bases.goods(1 - poor) != apart[1 - poor] or not bases.settled()):
			problem = "pilot %d's save has changed" % (1 - poor)
		if problem == "" and poor == 1 and bases.total() != before:
			problem = "goods lost or doubled"
		if bases.done(problem) != "":
			return "pilot %d has nothing: %s" % [poor, problem]
	return ""


## The first pilot has more long stories from elsewhere than a card holds, so no headset
## could visit them (#3371).
func test_a_base_with_too_many_stories_can_be_visited_after_a_deal() -> String:
	var bases: CoopDealBases = CoopDealBases.new("stories")
	for i: int in 45:
		bases.profile_of(0).crew.append({Profile.CREW_ID: "crew-%d" % (i + 5), Profile.CREW_ROLE: "surveyor", Profile.CREW_RANK: 1,
			Profile.CREW_STORY: ("%d. " % i).rpad(CrewStories.TEXT_MAX_LENGTH - 1, "a") + "."})
	var problem: String = bases.meet()
	if problem == "":
		problem = bases.agree(0, 1)
	var came: String = bases.miner(1, 1)["story"] if problem == "" else ""
	if problem == "" and not bases.until(func() -> bool: return bases.settled() and bases.told(0) == ["done"] and bases.told(1) == ["done"]):
		problem = "it was never done: %s, %s" % [bases.told(0), bases.told(1)]
	var fit: BaseCardFit = BaseCardFit.of(bases.pilots[0].hub.base_card(), CoopLobbyCards.MAX_BYTES)
	if problem == "" and (fit.left_out == 0 or fit.left_out == 45):
		problem = "%d stories left out, so this proves nothing" % fit.left_out
	for i: int in [1, 2]:
		var there: CoopStation = bases.station(i)
		if problem == "" and not bases.until(func() -> bool: return there.cards.of(there.lobby, 1).equals(fit.card)):
			problem = "pilot %d reads another card: %s" % [i, there.cards.of(there.lobby, 1).error]
		if problem == "" and not there.cards.of(there.lobby, 1).brought.values().has(came):
			problem = "pilot %d does not read the newcomer's story" % i
	return bases.done(problem)


func _whole(tag: String, one: int, two: int, by_code: bool) -> String:
	var bases: CoopDealBases = CoopDealBases.new(tag, by_code)
	var third: int = 3 - one - two
	var problem: String = bases.meet()
	var before: Array[String] = bases.total()
	var others: Array[String] = bases.goods(third)
	var ships: Array[String] = []
	for i: int in 3:
		ships.append(bases.pilots[i].hub.coop_ship())
	if problem == "":
		problem = bases.agree(one, two)
	var given: Dictionary = bases.miner(one, 0) if problem == "" else {}
	if problem == "" and not bases.until(func() -> bool: return bases.settled() and not bases.told(one).is_empty() \
			and not bases.told(two).is_empty()):
		problem = "it was never done: %s, %s" % [bases.told(one), bases.told(two)]
	if problem == "" and not bases.until(func() -> bool: return _all_new(bases)):
		problem = "not every headset has the new cards and ships"
	if problem != "":
		return bases.done(problem)
	if bases.told(one) != ["done"] or bases.told(two) != ["done"] or not bases.told(third).is_empty():
		problem = "they were told %s, %s and %s" % [bases.told(one), bases.told(two), bases.told(third)]
	elif bases.total() != before or bases.goods(third) != others:
		problem = "goods lost or doubled"
	elif bases.profile_of(one).banked != {"scrap_alloy": 6 + one, "cell_salts": 10} or bases.miner(two, 3) != given:
		problem = "the goods did not change hands: %s" % bases.profile_of(one).banked
	elif bases.pilots[one].hub.coop_ship() == ships[one] or bases.pilots[two].hub.coop_ship() == ships[two]:
		problem = "the ships carry the same as before, so this proves nothing"
	return bases.done(problem)


## Whether the host's lobby has each pilot's ship as it is now, and each headset each
## other's card.
static func _all_new(bases: CoopDealBases) -> bool:
	for i: int in 3:
		var hub: HubWiring = bases.pilots[i].hub
		if bases.station(0).lobby.find(bases.station(i).lobby.my_id).ship != hub.coop_ship():
			return false
		for other: int in 3:
			var there: CoopStation = bases.station(other)
			if not there.cards.of(there.lobby, bases.station(i).lobby.my_id).equals(hub.base_card()):
				return false
	return true
