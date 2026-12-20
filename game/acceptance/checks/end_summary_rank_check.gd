extends RefCounted

## The `end_summary_rank` check (#2729, CRW-4, SLV-3, decision record 0005),
## listed on the m6 `end_summary` step after `end_summary_scene`, whose
## `<step>_escape_summary.png` shows the mark. In `suites/m6/menu.json`:
##
##     {"id": "end_summary", "run": 12345,
##      "replay": "res://acceptance/replays/crew_joins.replay",
##      "checks": ["outcome", "no_script_errors", "end_summary_scene", "end_summary_rank"]}
##
## The level flies with drops and rescues on for this check (`AcceptanceRunStep`),
## and the replay brings a miner out. The escape screen, still up, must show beside
## the miners' count as many bars, in the tavern's colour, as the rank the same
## miners get when they join a crew. That the destroyed screen shows
## no mark is a unit test's and `<step>_destroyed_summary.png`'s to show. Whether
## the mark is understood stays the owner's headset check (`pickups_miners`).

const CHECK: String = AcceptanceRunStep.CHECK_END_SUMMARY_RANK


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	if not runner.flown():
		return [AcceptanceReport.RESULT_FAIL, "no replay was flown"]
	var wiring: DestroyedWiring = runner.main.get("destroyed") as DestroyedWiring
	var session: LocalSession = runner.main.get("session") as LocalSession
	var run: RunWiring = wiring.escape.flown() if wiring != null else null
	if session == null or run == null or run.state == null:
		return [AcceptanceReport.RESULT_FAIL, "the scene flies no run"]
	if wiring.escape.screen == null or not wiring.escape.sequence.line_shown():
		return [AcceptanceReport.RESULT_FAIL, "the escape screen is not shown"]
	var rescued: int = RunLevelEnd.rescued_in(session.sim)
	if rescued < 1:
		return [AcceptanceReport.RESULT_FAIL, "the flight must bring a miner out to show a rank"]
	var crew: Profile = Profile.new()
	var refused: String = CrewRoster.add_rescued(crew, run.roles, run.state.plan.run_seed, run.state.level_index, rescued)
	if refused != "":
		return [AcceptanceReport.RESULT_FAIL, "the miners cannot join a crew: %s" % refused]
	var rank: int = crew.crew[0][Profile.CREW_RANK]
	measurements["miners_rank"] = rank
	# As the screen's own frame does: the check before may have left the won run's rows.
	wiring.escape.screen.list_rows().show_rows(wiring.escape.banked_rows(session))
	var problem: String = judge_rows(wiring.escape.screen.list_rows(), rank, wiring.escape.lists.crowd)
	if problem != "":
		return [AcceptanceReport.RESULT_FAIL, problem]
	return [AcceptanceReport.RESULT_PASS, "%d brought out, marked rank %d" % [rescued, rank]]


## "" when the `escape` rows show one mark of `rank` in `crowd`'s colour, in the
## miners' row.
static func judge_rows(escape: EndScreenIconRows, rank: int, crowd: HubTavernCrowdSpec) -> String:
	var marks: Array[EndScreenRankMark] = []
	for row: int in escape.row_count():
		marks.append_array(escape.rank_marks_in(row))
	if marks.size() != 1 or escape.rank_marks_in(escape.row_count() - 1).size() != 1:
		return "the escape screen shows %d rank marks, not one beside the miners" % marks.size()
	if marks[0].bar_count() != rank:
		return "the miners' mark has %d bars, their rank is %d" % [marks[0].bar_count(), rank]
	for color: Color in marks[0].bar_colors():
		if color != crowd.ranks.colours[rank - 1]:
			return "a bar is %s, the tavern's rank %d is %s" % [color, rank, crowd.ranks.colours[rank - 1]]
	return ""
