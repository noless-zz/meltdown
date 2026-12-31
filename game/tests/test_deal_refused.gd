extends RefCounted

## Deals that cannot be, and saves that cannot be written (#3334, COOP-8): a
## reason, and neither the profile nor its file has changed.

const DealPair := preload("res://tests/deal_pair.gd")


func test_a_list_that_cannot_be_changes_neither_save() -> String:
	var good: Dictionary = {"role": "surveyor", "rank": 1, "story": "One. Two."}
	var cases: Array[Array] = [
		[{"scrap_alloy": 11}, [], "11 of \"scrap_alloy\" to give, but only 10 banked"],
		[{"core_glass": 1}, [], "only 0 banked"],
		[{"scrap_alloy": -1}, [], "component \"scrap_alloy\" must have a whole count"],
		[{"scrap_alloy": 0}, [], "component \"scrap_alloy\" must have a whole count"],
		[{"scrap_alloy": DealGoods.MOST_OF_A_KIND + 1}, [], "component \"scrap_alloy\" must have a whole count"],
		[{"unobtainium": 1}, [], "unknown component \"unobtainium\""],
		[{"hull_patch": 1}, [], "unknown component \"hull_patch\""],
		[{}, [good], "no surveyor of rank 1 with that story"],
		[{}, [_with(good, "role", "cook")], "unknown role \"cook\""],
		[{}, [_with(good, "rank", CrewRanks.shipped().count() + 1)], "unknown rank"],
		[{}, [_with(good, "rank", 0)], "\"rank\" of at least 1"],
		[{}, [_with(good, "story", "One.\nTwo.")], "character 10"],
		[{}, [_with(good, "id", "crew-1")], "unknown key \"id\""],
	]
	for case: Array in cases:
		var counts: Dictionary[String, int] = {}
		counts.assign(case[0])
		var crew: Array[Dictionary] = []
		crew.assign(case[1])
		# As what is given, by either of the two, and what cannot be known also as what is got.
		for given: bool in [true, false]:
			for step: int in 2:
				if given == (step == 1) and (String(case[2]).contains("banked") or String(case[2]).contains("that story")):
					continue
				var pair: DealPair = DealPair.new("refused")
				if given:
					pair.deal.gives = DealGoods.of(counts, crew)
				else:
					pair.deal.gets = DealGoods.of(counts, crew)
				var problem: String = _unchanged(pair, pair.step.bind(step), case[2])
				if pair.done(problem) != "":
					return "%s in step %d: %s" % [case[2], step + 1, problem]
	return ""


## Calls `step` and says if it did anything but refuse for `reason`.
func _unchanged(pair: DealPair, step: Callable, reason: String) -> String:
	var texts: Array[String] = pair.texts()
	var files: Array[String] = pair.files()
	var refused: String = step.call()
	if refused == "" or not refused.contains(reason):
		return "\"%s\"" % refused
	return "" if pair.texts() == texts and pair.files() == files else "it changed a save"


static func _with(miner: Dictionary, key: String, value: Variant) -> Dictionary:
	var changed: Dictionary = miner.duplicate()
	changed[key] = value
	return changed


func test_half_a_list_is_never_given() -> String:
	var pair: DealPair = DealPair.new("half")
	pair.deal.gives.miners.append({"role": "surveyor", "rank": 1, "story": "Nobody. Tells this."})
	return pair.done(_unchanged(pair, pair.step.bind(0), "no surveyor"))


func test_a_save_that_cannot_be_written_ends_the_step_with_the_reason() -> String:
	for step: int in 4:
		var pair: DealPair = DealPair.new("unwritten")
		for i: int in step:
			pair.step(i)
		var store: ProfileStore = pair.stores[DealPair.STEP_PILOTS[step]]
		# A folder where the temporary file goes: the save cannot open it.
		DirAccess.make_dir_absolute(store.temp_path())
		var problem: String = _unchanged(pair, pair.step.bind(step), "cannot write")
		DirAccess.remove_absolute(store.temp_path())
		# With room again the same step goes through.
		if problem == "":
			problem = pair.step(step)
		if pair.done(problem) != "":
			return "step %d: %s" % [step + 1, problem]
	return ""


func test_who_cannot_take_part() -> String:
	var pair: DealPair = DealPair.new("who")
	pair.pilots[0].lasting_number = StorySeed.NONE
	var problem: String = _unchanged(pair, pair.step.bind(0), "no lasting number")
	pair.pilots[0].lasting_number = DealPair.NUMBERS[1]
	problem += _unchanged(pair, pair.step.bind(0), "the same save")
	pair.pilots[0].lasting_number = DealPair.NUMBERS[0]
	pair.pilots[0].version = Profile.RANKLESS_VERSION
	problem += _unchanged(pair, pair.step.bind(0), "no ranks yet")
	return pair.done(problem)


func test_without_the_data_files_nothing_moves() -> String:
	var pair: DealPair = DealPair.new("data")
	var problem: String = ""
	for steps: DealSteps in [DealSteps.new(null, DealPair.roles(), DealPair.components()),
			DealSteps.new(pair.stories, null, DealPair.components()), DealSteps.new(pair.stories, DealPair.roles(), null)]:
		pair.steps = steps
		problem += _unchanged(pair, pair.step.bind(0), "no ")
	return pair.done(problem)
