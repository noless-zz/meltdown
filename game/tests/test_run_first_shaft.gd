extends RefCounted

## The first level entered through a shaft (#1837, RUN-1, RUN-8, CRF-7, ARC-2,
## ARC-4): three drawn from the larger shaft list by the run seed, any of them
## can be taken, none picked takes a seeded one, and a suspend keeps it.

const SHAFTS: String = "res://data/run/shafts.json"
const RUN: String = "res://data/run/run.json"


func _shafts() -> ShaftOffer:
	return ShaftOffer.build(FileAccess.get_file_as_string(SHAFTS))


func _plan(run_seed: int) -> RunPlan:
	return RunPlan.build(run_seed, FileAccess.get_file_as_string(RUN))


func _valid() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(SHAFTS))


func test_shipped_file_has_five_or_six_kinds_and_offers_three_first() -> String:
	var shafts: ShaftOffer = _shafts()
	if shafts.error != "":
		return shafts.error
	if shafts.kinds.size() < 5 or shafts.kinds.size() > 6:
		return "shipped kinds %s" % shafts.kinds
	if shafts.first_offer != 3 or shafts.offer_min != 2 or shafts.offer_max != 3:
		return "first %d, between levels %d to %d" % [shafts.first_offer, shafts.offer_min, shafts.offer_max]
	var described: Dictionary = {}
	for kind: String in shafts.kinds:
		var key: String = "%s %s" % [shafts.risks[kind], shafts.rewards[kind]]
		if described.has(key):
			return "%s has the same risk and reward as %s" % [kind, described[key]]
		described[key] = kind
	return ""


func test_three_distinct_shafts_from_the_larger_list_differ_between_seeds() -> String:
	var shafts: ShaftOffer = _shafts()
	var offers: Dictionary = {}
	var seen: Dictionary = {}
	for run_seed: int in 300:
		var offered: Array[String] = _plan(run_seed).first_offer(shafts)
		if offered.size() != 3:
			return "run seed %d offers %s" % [run_seed, offered]
		var unique: Dictionary = {}
		for kind: String in offered:
			if unique.has(kind) or not shafts.kinds.has(kind):
				return "run seed %d offers %s" % [run_seed, offered]
			unique[kind] = true
			seen[kind] = true
		var sorted: Array[String] = offered.duplicate()
		sorted.sort()
		offers[str(sorted)] = true
	if seen.size() != shafts.kinds.size():
		return "300 runs only ever offered %s" % str(seen.keys())
	# Six kinds give 20 sets of three; 300 seeds should meet most of them.
	if offers.size() < 15:
		return "300 runs offered only %d different sets" % offers.size()
	return ""


## Worked out independently in Python with the same mix (GEN-2).
func test_first_offers_and_seeds_are_pinned() -> String:
	var shafts: ShaftOffer = _shafts()
	var expected: Dictionary = {
		12345: [["crawl", "deep", "hot"], "hot", 976855984],
		0: [["crawl", "steady", "hot"], "steady", 2646005717],
		7: [["chute", "steady", "hot"], "hot", 4033361251],
	}
	for run_seed: int in expected:
		var plan: RunPlan = _plan(run_seed)
		var want: Array = expected[run_seed]
		if str(plan.first_offer(shafts)) != str(want[0]) or plan.default_first(shafts) != want[1]:
			return "run seed %d offers %s, default %s" % [run_seed, plan.first_offer(shafts),
				plan.default_first(shafts)]
		var state: RunState = RunState.new(plan, shafts)
		if state.current_level_seed() != int(want[2]):
			return "run seed %d flies level 1 on %d" % [run_seed, state.current_level_seed()]
	return ""


func test_any_offered_shaft_can_be_taken_and_sets_level_one() -> String:
	var shafts: ShaftOffer = _shafts()
	var plan: RunPlan = _plan(12345)
	var seeds: Dictionary = {}
	for kind: String in plan.first_offer(shafts):
		var state: RunState = RunState.new(plan, shafts, null, kind)
		if state.error != "" or state.first_shaft() != kind or state.current_shaft() != kind:
			return "%s: first %s, error '%s'" % [kind, state.first_shaft(), state.error]
		if state.current_level_seed() != shafts.seed_for(plan.level_seed(0), kind):
			return "%s flies seed %d" % [kind, state.current_level_seed()]
		if state.current_risk() != shafts.risks[kind] or state.current_reward() != shafts.rewards[kind]:
			return "%s has risk %s, reward %s" % [kind, state.current_risk(), state.current_reward()]
		if state.needs_choice() or not state.offer().is_empty():
			return "%s: a choice is due on level 1" % kind
		seeds[state.current_level_seed()] = kind
	if seeds.size() != 3:
		return "three shafts gave %d level-1 seeds" % seeds.size()
	return ""


func test_same_seed_and_choice_give_the_same_level_one() -> String:
	var shafts: ShaftOffer = _shafts()
	for run_seed: int in [0, 7, 12345, -1, 123456789012]:
		var kind: String = _plan(run_seed).first_offer(shafts)[1]
		var first: RunState = RunState.new(_plan(run_seed), _shafts(), null, kind)
		var second: RunState = RunState.new(_plan(run_seed), _shafts(), null, kind)
		if first.current_level_seed() != second.current_level_seed() \
				or first.current_drop_seed() != second.current_drop_seed() \
				or first.state_hash() != second.state_hash():
			return "run seed %d through %s gave two level 1s" % [run_seed, kind]
	return ""


func test_no_pick_takes_the_same_offered_shaft_for_the_same_seed() -> String:
	var defaults: Dictionary = {}
	for run_seed: int in 200:
		var first: RunState = RunState.new(_plan(run_seed), _shafts())
		var second: RunState = RunState.new(_plan(run_seed), _shafts())
		if first.first_shaft() == "" or first.first_shaft() != second.first_shaft():
			return "run seed %d took %s then %s" % [run_seed, first.first_shaft(), second.first_shaft()]
		if not first.first_offer().has(first.first_shaft()):
			return "run seed %d took %s, offered %s" % [run_seed, first.first_shaft(), first.first_offer()]
		if first.current_level_seed() != second.current_level_seed():
			return "run seed %d gave two level 1s" % run_seed
		defaults[first.first_offer().find(first.first_shaft())] = true
	if defaults.size() != 3:
		return "the default only ever sat at offer positions %s" % str(defaults.keys())
	return ""


func test_no_first_shaft_flies_the_plain_first_level() -> String:
	var plan: RunPlan = _plan(12345)
	var state: RunState = RunState.new(plan, _shafts(), null, RunState.NO_FIRST_SHAFT)
	if state.first_shaft() != "" or state.current_level_seed() != plan.level_seed(0):
		return "first %s, seed %d" % [state.first_shaft(), state.current_level_seed()]
	if state.current_risk() != {"robot_count": 1.0, "alarm": 1.0} or not state.current_reward().is_empty():
		return "the plain first level has shaft modifiers"
	var without: RunState = RunState.new(plan)
	if without.first_shaft() != "" or not without.first_offer().is_empty():
		return "a run without shafts took %s" % without.first_shaft()
	return ""


func test_a_shaft_not_offered_is_named_and_the_seeded_one_taken() -> String:
	var shafts: ShaftOffer = _shafts()
	var plan: RunPlan = _plan(12345)
	for kind: String in shafts.kinds:
		if plan.first_offer(shafts).has(kind):
			continue
		var state: RunState = RunState.new(plan, shafts, null, kind)
		if not state.error.contains(kind) or state.first_shaft() != plan.default_first(shafts):
			return "%s: error '%s', took %s" % [kind, state.error, state.first_shaft()]
		return ""
	return "every kind was offered"


func test_a_level_one_choice_survives_suspend_and_resume() -> String:
	var shafts: ShaftOffer = _shafts()
	var plan: RunPlan = _plan(12345)
	var kind: String = "crawl"
	if plan.default_first(shafts) == kind:
		return "pick a shaft other than the default"
	var state: RunState = RunState.new(plan, shafts, null, kind)
	state.advance()
	var second: String = state.offer()[0]
	if not state.choose(second):
		return "could not choose %s" % second
	var saved: RunSave = RunResume.to_save(state, "default_ship", {"primary": ["", ""], "secondary": ["", ""]})
	if saved.error != "" or saved.first != kind:
		return "save first '%s', error '%s'" % [saved.first, saved.error]
	var read: RunSave = RunSave.parse_json(saved.to_json())
	if read.error != "" or read.first != kind:
		return "read back first '%s', error '%s'" % [read.first, read.error]
	var resumed: RunState = RunResume.resume(read, RunPlan.build_saved(12345, FileAccess.get_file_as_string(RUN),
		read.levels), _shafts())
	if resumed.error != "" or resumed.first_shaft() != kind or resumed.state_hash() != state.state_hash():
		return "resumed first '%s', error '%s'" % [resumed.first_shaft(), resumed.error]
	return ""


func test_a_resume_refuses_a_first_shaft_not_offered() -> String:
	var shafts: ShaftOffer = _shafts()
	var plan: RunPlan = _plan(12345)
	var state: RunState = RunState.resumed(plan, shafts, null, 2, [], "steady")
	if not state.error.contains("steady") or not state.error.contains("depth 1"):
		return "a first shaft not offered gave '%s'" % state.error
	var none: RunState = RunState.resumed(plan, null, null, 2, [], "hot")
	if none.error == "":
		return "a first shaft without a shaft offer was resumed"
	var old: RunState = RunState.resumed(plan, shafts, null, 2, [])
	if old.error != "" or old.first_shaft() != "":
		return "a save without a first shaft resumed with '%s' ('%s')" % [old.first_shaft(), old.error]
	return ""


func test_a_bad_first_offer_is_refused_with_the_reason() -> String:
	for bad: Variant in [0, 7, 2.5, "3", true]:
		var data: Dictionary = _valid()
		data["first_offer"] = bad
		var shafts: ShaftOffer = ShaftOffer.build(JSON.stringify(data))
		if not shafts.error.contains("first_offer") or not shafts.kinds.is_empty():
			return "first_offer %s gave '%s'" % [JSON.stringify(bad), shafts.error]
	var missing: Dictionary = _valid()
	missing.erase("first_offer")
	var without: ShaftOffer = ShaftOffer.build(JSON.stringify(missing))
	if not without.error.contains("first_offer"):
		return "a file without first_offer gave '%s'" % without.error
	return ""


func test_the_wiring_starts_through_a_named_or_seeded_shaft() -> String:
	var run: RunWiring = RunWiring.new(12345, null, func() -> int: return 77)
	if run.state.first_shaft() != "hot" or RunLevelTerms.level_robot_scale(run) != 1.1 \
			or RunLevelTerms.level_alarm_scale(run) != 1.5:
		return "seeded start took %s, robots %s" % [run.state.first_shaft(), RunLevelTerms.level_robot_scale(run)]
	if run.level_source() != LevelSwitch.seed_source(976855984, 1.1, 1):
		return "seeded start flies %s" % run.level_source()
	if not run.start(12345, "crawl") or run.state.first_shaft() != "crawl" or RunLevelTerms.level_robot_scale(run) != 1.0:
		return "start through crawl took %s" % run.state.first_shaft()
	if run.level_source() != LevelSwitch.seed_source(2349910740, 1.0, 1):
		return "crawl flies %s" % run.level_source()
	if not run.start(12345, "steady") or run.state.first_shaft() != "hot":
		return "a shaft not offered took %s" % run.state.first_shaft()
	return ""
