extends RefCounted

## A team's run suspended at the shaft choice and rebuilt on the host (#3206, RUN-8,
## MP-1, ARC-2): the same run at the same choice after every level of a run of 8, and
## the same levels to its end. `test_coop_run_keep_flight` has when the save goes.

const RUN_SEED: int = 3206
const LEVELS: int = 8
const PATH: String = "user://t3206_coop_run.json"


func _store() -> CoopRunSaveStore:
	var store: CoopRunSaveStore = CoopRunSaveStore.new(PATH)
	store.discard()
	return store


## Escapes the level `run` stands on, as the scene does.
func _escape(run: CoopRun) -> Array[String]:
	run.begin_level()
	return run.escape_for_choice({})


func _differs(run: CoopRun, kept: CoopRun) -> String:
	var a: RunState = run.state
	var b: RunState = kept.state
	if a.plan.run_seed != b.plan.run_seed or a.plan.level_count() != b.plan.level_count() or a.level_index != b.level_index:
		return "run %d level %d of %d, was run %d level %d of %d" % [b.plan.run_seed, b.current_depth(), b.plan.level_count(),
			a.plan.run_seed, a.current_depth(), a.plan.level_count()]
	if a.chosen != b.chosen or a.offer() != b.offer():
		return "shafts %s and offer %s, were %s and %s" % [b.chosen, b.offer(), a.chosen, a.offer()]
	if a.current_level_seed() != b.current_level_seed() or a.state_hash() != b.state_hash() \
			or run.level_source() != kept.level_source() or a.current_drop_seed() != b.current_drop_seed():
		return "level %s, was %s" % [kept.level_source(), run.level_source()]
	return ""


func test_the_run_comes_back_the_same_after_every_level_of_eight() -> String:
	var store: CoopRunSaveStore = _store()
	var problem: String = ""
	for run_seed: int in [RUN_SEED, 0, -7, 9007199254740993]:
		var run: CoopRun = CoopRun.new(run_seed, true, LEVELS)
		for level: int in range(1, LEVELS):
			var offered: Array[String] = _escape(run)
			problem = CoopRunKeep.save(run, store)
			var kept: CoopRun = CoopRunKeep.rebuild(store) if problem == "" else null
			if kept == null:
				problem = "not rebuilt: '%s' '%s'" % [problem, store.message]
			elif not kept.is_host or not kept.awaits_choice() or kept.shaft.offer() != offered:
				problem = "the rebuilt run does not wait at its choice"
			else:
				problem = _differs(run, kept)
			# Another shaft every level; both runs take it and must land on the same level.
			var kind: String = offered[level % offered.size()]
			if problem == "" and (not run.choose(kind) or not kept.choose(kind)):
				problem = "shaft %s was refused" % kind
			if problem == "":
				problem = _differs(run, kept)
			if problem != "":
				store.discard()
				return "run %d after level %d: %s" % [run_seed, level, problem]
	store.discard()
	return ""


## The rebuilt run goes on by itself: every later level and the win are the first run's.
func test_a_rebuilt_run_flies_to_the_same_end() -> String:
	var store: CoopRunSaveStore = _store()
	var run: CoopRun = CoopRun.new(RUN_SEED, true, LEVELS)
	_escape(run)
	run.choose(run.state.offer()[0])
	_escape(run)
	CoopRunKeep.save(run, store)
	var kept: CoopRun = CoopRunKeep.rebuild(store)
	store.discard()
	if kept == null:
		return "not rebuilt: %s" % store.message
	while true:
		var kind: String = run.state.offer()[-1]
		if not run.choose(kind) or not kept.choose(kind) or _differs(run, kept) != "":
			return "level %d: %s" % [run.state.current_depth(), _differs(run, kept)]
		if run.on_last_level():
			return "" if kept.on_last_level() else "the rebuilt run does not end with the first"
		if _escape(run) != _escape(kept):
			return "the offers differ after level %d" % run.state.current_depth()
	return ""


func test_only_the_host_at_an_open_choice_can_suspend() -> String:
	var store: CoopRunSaveStore = _store()
	var in_level: CoopRun = CoopRun.new(RUN_SEED, true, LEVELS)
	var joiner: CoopRun = CoopRun.new(RUN_SEED, false, LEVELS)
	joiner.escape_for_choice({})
	var decided: CoopRun = CoopRun.new(RUN_SEED, true, LEVELS)
	decided.choose(decided.escape_for_choice({})[0])
	for case: Array in [[in_level, "only at the shaft choice"], [joiner, "only the host"], [decided, "only at the shaft choice"]]:
		var why: String = CoopRunKeep.save(case[0], store)
		if not why.contains(case[1]) or store.has_save():
			store.discard()
			return "suspended away from the host's open choice, or told '%s'" % why
	return ""


## An open vote is not kept: the choice is made anew by whoever flies on.
func test_a_vote_under_way_does_not_stop_it_and_is_not_kept() -> String:
	var store: CoopRunSaveStore = _store()
	var run: CoopRun = CoopRun.new(RUN_SEED, true, LEVELS)
	run.pilots = [0, 1]
	run.choose(run.escape_for_choice({})[0])
	var why: String = CoopRunKeep.save(run, store)
	var kept: CoopRun = CoopRunKeep.rebuild(store)
	store.discard()
	if why != "" or kept == null or run.vote.votes.is_empty():
		return "not suspended with a vote open: '%s' '%s'" % [why, store.message]
	return "" if kept.requested == "" and kept.vote.votes.is_empty() else "the rebuilt run holds an old vote"


func test_a_refused_save_gives_the_stores_reason() -> String:
	var run: CoopRun = CoopRun.new(RUN_SEED, true, LEVELS)
	run.escape_for_choice({})
	var why: String = CoopRunKeep.save(run, CoopRunSaveStore.new("user://no_such_dir_3206/run.json"))
	return "" if why.contains("cannot write") and run.awaits_choice() else "the reason is '%s'" % why


func test_a_run_that_does_not_fit_this_build_stays_with_a_reason() -> String:
	var store: CoopRunSaveStore = _store()
	var saved: CoopRunSave = CoopRunSave.new()
	saved.run_seed = RUN_SEED
	saved.levels = LEVELS
	saved.next_level = 3
	saved.first = CoopRun.new(RUN_SEED, true, LEVELS).state.first_shaft()
	saved.chosen = ["no_such_shaft"]
	store.save(saved)
	var kept: CoopRun = CoopRunKeep.rebuild(store)
	var why: String = store.message
	var left: bool = store.has_save()
	store.discard()
	if kept != null or not left or not why.contains("no_such_shaft"):
		return "rebuilt %s, left %s, reason '%s'" % [kept, left, why]
	return "" if CoopRunKeep.rebuild(store) == null and store.message != "" else "a run came out of no save"


## The shaft panel shows the solo suspend row for a run with `saves` (`RunSuspend`).
func test_a_team_run_has_no_solo_save_store() -> String:
	var store: CoopRunSaveStore = _store()
	var run: CoopRun = CoopRun.new(RUN_SEED, true, LEVELS)
	run.escape_for_choice({})
	CoopRunKeep.save(run, store)
	var kept: CoopRun = CoopRunKeep.rebuild(store)
	store.discard()
	return "" if run.saves == null and run.kept == null and kept.saves == null and kept.kept == store \
		else "a team's run got the solo store, or the rebuilt one not its own"
