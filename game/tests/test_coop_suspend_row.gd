extends RefCounted

## The row on the co-op host's shaft panel that suspends the team's run (#3210, RUN-8,
## MP-1, decision record 0027), pressed as the scene presses it by two pilots over
## 127.0.0.1 (`CoopShaftPilots`): it asks, then does it; it is no vote; a refused save
## leaves the panel. What the panel looks like: `test_coop_suspend_row_look`.

const HomeTest: GDScript = preload("res://tests/test_coop_run_suspend.gd")
const TEAM_SEED: int = 3210
const PATH: String = "user://t3210_coop_run.json"
const MISSING_FOLDER: String = "user://t3210_no_such_folder/run.json"


func test_the_first_press_asks_and_the_second_brings_everyone_home() -> String:
	var team: CoopShaftPilots = _team()
	var store: CoopRunSaveStore = _choice(team).team_row.store
	var problem: String = team.fly_to_choice(0)
	if problem == "":
		var run: CoopRun = team.pilots[0].flight().coop_run
		var words: Dictionary = _choice(team).team_row.words
		_press_row(team)
		if _row(team) != [words["ask_text"], words["ask_detail_text"]] or store.has_save() or run.suspended:
			problem = "the first press reads %s, saved %s" % [_row(team), store.has_save()]
		else:
			_press_row(team)
			problem = _kept_problem(team, store)
	if problem == "":
		problem = HomeTest._both_home(team, 1)
	return _done(team, problem)


func test_the_question_says_that_a_kept_run_is_replaced() -> String:
	var team: CoopShaftPilots = _team()
	var row: CoopSuspendRow = _choice(team).team_row
	var old: CoopRun = CoopRun.new(77, true)
	old.escape_for_choice({})
	var problem: String = CoopRunKeep.save(old, row.store)
	if problem == "":
		problem = team.fly_to_choice(0)
	if problem == "":
		_press_row(team)
		if _row(team)[0] != row.words["ask_replace_text"] or row.store.read().run_seed != 77:
			problem = "over a kept run it asks \"%s\"" % _row(team)[0]
	if problem == "":
		_press_row(team)
		problem = _kept_problem(team, row.store)
	return _done(team, problem)


func test_highlighting_a_shaft_takes_the_question_back() -> String:
	var team: CoopShaftPilots = _team()
	var row: CoopSuspendRow = _choice(team).team_row
	var problem: String = team.fly_to_choice(0)
	if problem == "":
		var model: ShaftPanelModel = _choice(team).model
		_press_row(team)
		model.point(model.kinds[0])
		team._frame(0, false)
		if _row(team) != [row.words["row_text"], row.words["detail_text"]]:
			problem = "after pointing at a shaft the row still reads %s" % [_row(team)]
		_press_row(team)
		if problem == "" and (row.store.has_save() or _row(team)[0] != row.words["ask_text"]):
			problem = "back on the row, one press did it without asking again"
	return _done(team, problem)


## The joiner has voted, so the time runs; the row neither votes nor stops working.
func test_it_is_no_vote_and_works_while_the_time_runs() -> String:
	var team: CoopShaftPilots = _team()
	var problem: String = team.fly_to_choice(0)
	var run: CoopRun = team.pilots[0].flight().coop_run if problem == "" else null
	if problem == "":
		_press_row(team)
		for frame: int in 30:
			team._frame(0, false)
			team._frame(1, false)
		if not run.vote.votes.is_empty() or run.vote.seconds_left > 0 or run.requested != "" \
				or _choice(team).model.seconds_left >= 0:
			problem = "the press counted as a vote: %s, %d s left" % [run.vote.votes, run.vote.seconds_left]
	if problem == "":
		problem = team.pick(1)
	if problem == "" and not team.until(func() -> bool: return _choice(team).model.seconds_left > 0):
		problem = "the joiner's vote started no time"
	if problem == "":
		if run.vote.votes.keys() != [1]:
			problem = "the votes are %s" % run.vote.votes
		_press_row(team)
		problem = _kept_problem(team, _choice(team).team_row.store) if problem == "" else problem
	return _done(team, problem)


func test_a_joiner_has_no_row_but_reads_that_the_host_can_keep_the_run() -> String:
	var team: CoopShaftPilots = _team()
	var problem: String = team.fly_to_choice(0)
	if problem == "":
		var model: ShaftPanelModel = team.ends[1].escape.choice.model
		if model.kinds != team.pilots[1].flight().coop_run.state.offer() \
				or model.aside != _choice(team).team_row.words["joiner_text"]:
			problem = "the joiner's panel lists %s and says \"%s\"" % [model.kinds, model.aside]
		elif _choice(team).model.aside != "":
			problem = "the host reads the joiner's line"
	return _done(team, problem)


func test_a_refused_save_leaves_the_panel_with_the_reason() -> String:
	var newer: FileAccess = FileAccess.open(PATH, FileAccess.WRITE)
	newer.store_string("{\"version\": %d}" % (CoopRunSave.VERSION + 1))
	newer.close()
	for case: Array in [[PATH, "refused_newer_text"], [MISSING_FOLDER, "refused_text"]]:
		var team: CoopShaftPilots = _team()
		var row: CoopSuspendRow = _choice(team).team_row
		row.store = CoopRunSaveStore.new(case[0])
		var problem: String = team.fly_to_choice(0)
		if problem == "":
			_press_row(team)
			_press_row(team)
			var run: CoopRun = team.pilots[0].flight().coop_run
			if _row(team)[0] != row.words[case[1]] or not _choice(team).choosing() or not run.awaits_choice():
				problem = "with %s the row reads %s, the choice open: %s" % [case[0], _row(team), run.awaits_choice()]
		if problem == "":
			problem = team.pick(0)  # The evening goes on.
		if problem == "":
			problem = team.pick(1)
		if problem == "" and not team.until(func() -> bool: return team.flies(0, 1) and team.flies(1, 1)):
			problem = "the team did not fly level 2"
		problem = _done(team, problem, false)
		if problem != "":
			DirAccess.remove_absolute(PATH)
			return problem
	DirAccess.remove_absolute(PATH)
	return ""


## The last vote came in on the frame of the second press: the shaft is taken, and the
## row does not claim that anything went wrong.
func test_a_vote_decided_before_the_second_press_wins() -> String:
	var team: CoopShaftPilots = _team()
	var row: CoopSuspendRow = _choice(team).team_row
	var problem: String = team.fly_to_choice(0)
	if problem == "":
		problem = team.pick(0)
	if problem == "":
		var flight: CoopFlight = team.pilots[0].flight()
		var run: CoopRun = flight.coop_run
		_press_row(team)
		flight.coop.host.shaft_picks.append({"ship": 1, "level_index": run.state.level_index, "kind": run.requested})
		if not row.press(_choice(team).model) or run.chose == "" or row.store.has_save() \
				or _row(team)[0] != row.words["row_text"]:
			problem = "the shaft is \"%s\", saved %s, the row reads %s" % [run.chose, row.store.has_save(), _row(team)]
	return _done(team, problem)


static func _team() -> CoopShaftPilots:
	var team: CoopShaftPilots = CoopShaftPilots.new(TEAM_SEED)
	_choice(team).team_row.store = CoopRunSaveStore.new(PATH)
	return team


static func _choice(team: CoopShaftPilots) -> ShaftChoiceWiring:
	return team.ends[0].escape.choice


## The host points at the row, lets go of A and presses it.
static func _press_row(team: CoopShaftPilots) -> void:
	var model: ShaftPanelModel = _choice(team).model
	model.highlight = model.kinds.find(RunSuspend.ROW_KIND)
	team._frame(0, false)
	team._frame(0, true)


static func _row(team: CoopShaftPilots) -> Array:
	var model: ShaftPanelModel = _choice(team).model
	var at: int = model.kinds.find(RunSuspend.ROW_KIND)
	return [model.labels[at], model.details[at]]


## "" when the team's run is saved and the host's panel says so and takes nothing more.
static func _kept_problem(team: CoopShaftPilots, store: CoopRunSaveStore) -> String:
	var run: CoopRun = team.pilots[0].flight().coop_run
	var saved: CoopRunSave = store.read()
	if not run.suspended or saved == null or saved.run_seed != run.state.plan.run_seed:
		return "the second press saved %s" % (saved.to_json() if saved != null else store.message)
	var words: Dictionary = _choice(team).team_row.words
	if not _choice(team).model.settled or _row(team) != [words["leaving_text"], words["leaving_detail_text"]]:
		return "once kept, the panel reads %s" % [_row(team)]
	_choice(team).model.highlight = 0
	for held: bool in [false, true]:
		_choice(team).set("_actions", {DevMenuModel.CONFIRM: held})
		_choice(team).update(run, false, Transform3D.IDENTITY, false)
	return "" if run.requested == "" and run.chose == "" else "a press after that was taken as a vote"


static func _done(team: CoopShaftPilots, problem: String, discard: bool = true) -> String:
	team.stop()
	if discard:
		CoopRunSaveStore.new(PATH).discard()
	return problem
