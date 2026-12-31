extends RefCounted

## The steps of an approved deal between two saves (#3334, COOP-8, MP-8, decision
## record 0031): what each does, what refuses it, and that a cut at any moment
## neither loses nor doubles anything.

const DealPair := preload("res://tests/deal_pair.gd")


## Two pilots after the whole deal, never cut: what each holds in the end.
static func _after_the_deal() -> Array[Array]:
	var pair: DealPair = DealPair.new("whole")
	for i: int in 4:
		pair.step(i)
	return [pair.goods(0), pair.goods(1), [pair.done("")]]


func test_step_1_sets_aside_what_the_first_pilot_gives() -> String:
	var pair: DealPair = DealPair.new("first")
	var before: Array[String] = pair.total()
	var problem: String = pair.step(0) + pair.restart()
	var first: Profile = pair.pilots[0]
	if problem != "" or first.banked != {"scrap_alloy": 6} or first.crew.size() != 3 or first.empty_places.size() != 2:
		return pair.done("banked %s, %d crew %s" % [first.banked, first.crew.size(), problem])
	var open: PilotDeal = first.deals.pending_with(DealPair.NUMBERS[1])
	if open == null or not open.same_as(pair.deal):
		return pair.done("the save does not hold the whole list")
	return pair.done("" if pair.total() == before else "not all of it is set aside")


func test_the_deal_set_aside_is_the_saves_own() -> String:
	var pair: DealPair = DealPair.new("own")
	pair.step(0)
	var text: String = pair.pilots[0].to_json()
	pair.deal.number = 5
	pair.deal.gives.components["scrap_alloy"] = 1
	return pair.done("" if pair.pilots[0].to_json() == text else "a change to the list afterwards changed the save")


func test_step_2_gives_takes_and_notes_in_one_write() -> String:
	var pair: DealPair = DealPair.new("second")
	pair.step(0)
	var problem: String = pair.step(1) + pair.restart()
	var second: Profile = pair.pilots[1]
	if problem != "" or second.banked != {"scrap_alloy": 14, "cell_salts": 6} or second.crew.size() != 6:
		return pair.done("banked %s, %d crew %s" % [second.banked, second.crew.size(), problem])
	if second.deals.noted_with(DealPair.NUMBERS[0]) != [DealPair.DEAL]:
		return pair.done("notes %s" % [second.deals.notes])
	return pair.done("" if pair.miner(1, 4) == pair.deal.gives.miners[0] and pair.miner(1, 5) == pair.deal.gives.miners[1]
		else "the miners came with another role, rank or story")


func test_steps_3_and_4_close_the_deal_on_both_sides() -> String:
	var pair: DealPair = DealPair.new("third")
	var before: Array[String] = pair.total()
	for i: int in 4:
		var problem: String = pair.step(i)
		if problem != "":
			return pair.done("step %d: %s" % [i + 1, problem])
	pair.restart()
	var first: Profile = pair.pilots[0]
	if first.banked != {"scrap_alloy": 6, "cell_salts": 1} or pair.miner(0, 3) != pair.deal.gets.miners[0]:
		return pair.done("the first pilot got %s" % [first.banked])
	if not first.deals.is_empty() or not pair.pilots[1].deals.is_empty():
		return pair.done("something of the deal is left in a save")
	return pair.done("" if pair.total() == before else "goods lost or doubled")


## Both apps stop at each step, before and after its rename, and again at each
## moment of the contact that follows.
func test_a_cut_anywhere_loses_and_doubles_nothing() -> String:
	var whole: Array[Array] = _after_the_deal()
	for cut: int in 8:
		for second_cut: int in 9:
			var pair: DealPair = DealPair.new("cut")
			var label: String = "cut %d then %d" % [cut, second_cut]
			var before: Array[String] = pair.total()
			var apart: Array[Array] = [pair.goods(0), pair.goods(1)]
			var problem: String = _run_to(pair, [pair.step.bind(0), pair.step.bind(1), pair.step.bind(2), pair.step.bind(3)],
				DealPair.STEP_PILOTS, cut)
			if problem == "" and pair.total() != before:
				problem = "goods lost or doubled before they met"
			# The second pilot's write, at its rename, is what decides.
			var wanted: Array = [whole[0], whole[1]] if cut >= 3 else apart
			if problem == "":
				problem = _run_to(pair, [pair.settle.bind(0), pair.settle.bind(1), pair.forget.bind(0), pair.forget.bind(1)],
					[0, 1, 0, 1], second_cut)
			if problem == "":
				problem = pair.meet() + pair.restart()
			if problem == "" and [pair.goods(0), pair.goods(1)] != wanted:
				problem = "the deal is neither done nor undone as it should be"
			if problem == "" and not (pair.pilots[0].deals.is_empty() and pair.pilots[1].deals.is_empty()):
				problem = "not settled"
			if pair.done(problem) != "":
				return "%s: %s" % [label, problem]
	return ""


## Runs `moves` until the cut: 2k stops move k before its rename, 2k + 1 after it.
## Then both start anew.
func _run_to(pair: DealPair, moves: Array[Callable], writers: Array[int], cut: int) -> String:
	for i: int in moves.size():
		var store: ProfileStore = pair.stores[writers[i]]
		store.stop_before_rename = cut == 2 * i
		var problem: String = moves[i].call()
		if problem != "":
			return "move %d: %s" % [i + 1, problem]
		if cut == 2 * i or cut == 2 * i + 1:
			break
	return pair.restart()


func test_a_step_done_twice_changes_nothing() -> String:
	var pair: DealPair = DealPair.new("twice")
	for i: int in 4:
		var problem: String = pair.step(i)
		var texts: Array[String] = pair.texts()
		var files: Array[String] = pair.files()
		problem += pair.step(i)
		if problem != "" or pair.texts() != texts or pair.files() != files:
			return pair.done("step %d again: %s" % [i + 1, problem])
	return pair.done("")


func test_taking_back_twice_changes_nothing_and_keeps_every_story() -> String:
	var pair: DealPair = DealPair.new("back")
	var before: Array[String] = pair.goods(0)
	pair.step(0)
	var problem: String = pair.meet()
	var texts: Array[String] = pair.texts()
	problem += pair.meet()
	if problem != "" or pair.texts() != texts:
		return pair.done("again: %s" % problem)
	return pair.done("" if pair.goods(0) == before and pair.pilots[0].deals.is_empty() else "not everything came back")


func test_goods_set_aside_can_be_used_for_nothing() -> String:
	var pair: DealPair = DealPair.new("aside")
	pair.step(0)
	var first: Profile = pair.pilots[0]
	if first.spend({"cell_salts": 1}) or first.count_of("cell_salts") != 0:
		return pair.done("they can be crafted with")
	var same: Profile = Profile.new()
	same.crew = first.crew.duplicate(true)
	if CrewBenefits.totals(first, DealPair.roles()) != CrewBenefits.totals(same, DealPair.roles()):
		return pair.done("they count as crew")
	for goods: DealGoods in [DealGoods.of({"cell_salts": 1}), DealGoods.of({}, [pair.deal.gives.miners[0]])]:
		var text: String = first.to_json()
		var again: String = pair.steps.set_aside(first, pair.stores[0], PilotDeal.of(5, 333, goods, DealGoods.new()))
		if again == "" or first.to_json() != text:
			return pair.done("they can be given again")
	return pair.done("")


func test_they_stay_set_aside_until_the_two_meet() -> String:
	var pair: DealPair = DealPair.new("never")
	pair.step(0)
	# Meeting and dealing with somebody else, and many starts, say nothing about this one.
	var other: PilotDeal = PilotDeal.of(5, 333, DealGoods.of({"scrap_alloy": 1}), DealGoods.new())
	var problem: String = pair.steps.settle(pair.pilots[0], pair.stores[0], 333, [DealPair.DEAL])
	problem += pair.steps.set_aside(pair.pilots[0], pair.stores[0], other)
	problem += pair.steps.settle(pair.pilots[0], pair.stores[0], 333, [5])
	problem += pair.restart() + pair.restart()
	var open: PilotDeal = pair.pilots[0].deals.pending_with(DealPair.NUMBERS[1])
	if problem != "" or open == null or not open.same_as(pair.deal) or pair.pilots[0].deals.pending.size() != 1:
		return pair.done("the deal went: %s" % problem)
	return pair.done("" if pair.pilots[0].banked == {"scrap_alloy": 5} else "banked %s" % [pair.pilots[0].banked])


func test_a_second_deal_with_the_same_pilot_waits_for_the_first() -> String:
	var pair: DealPair = DealPair.new("next")
	pair.step(0)
	var text: String = pair.pilots[0].to_json()
	var next: PilotDeal = PilotDeal.of(5, DealPair.NUMBERS[1], DealGoods.of({"scrap_alloy": 1}), DealGoods.new())
	var refused: String = pair.steps.set_aside(pair.pilots[0], pair.stores[0], next)
	return pair.done("" if refused.contains("not settled") and pair.pilots[0].to_json() == text else "\"%s\"" % refused)


func test_notes_go_only_for_that_pilot_and_not_while_it_is_pending() -> String:
	var pair: DealPair = DealPair.new("notes")
	pair.step(0)
	pair.step(1)
	var text: String = pair.pilots[1].to_json()
	var problem: String = pair.forget(1) + pair.steps.forget_notes(pair.pilots[1], pair.stores[1], 333, StorySeed.NONE)
	return pair.done("" if problem == "" and pair.pilots[1].to_json() == text else "the note went too early: %s" % problem)


func test_two_miners_alike_both_go() -> String:
	var pair: DealPair = DealPair.new("alike")
	var twin: Dictionary = {"role": "surveyor", "rank": 1, "story": "One. Two."}
	CrewHandover.receive(pair.pilots[0], [twin, twin], DealPair.roles())
	pair.deal.gives.miners.assign([twin, twin])
	var problem: String = pair.step(0)
	if problem != "" or pair.pilots[0].crew.size() != 5:
		return pair.done("%d left: %s" % [pair.pilots[0].crew.size(), problem])
	pair.step(1)
	pair.settle(0)
	pair.deal.number = 5
	pair.pilots[0].bank({"cell_salts": 3})
	return pair.done("" if pair.step(0).begins_with("no surveyor") else "a third one went")
