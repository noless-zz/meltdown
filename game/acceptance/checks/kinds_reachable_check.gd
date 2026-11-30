extends RefCounted

## The `kinds_reachable` check (#1540, CRF-1, CRF-2, CRF-3, CRF-7, DEV-6), lane-a's
## file under `acceptance/checks/`. It sits on the m4 steps that fly a bot run's
## level 2 (`shaft_rewards` and `shaft_rewards_steady`), so each one is a different
## level seed of the run at the same depth.
##
## Every step that lists the check reports what its level banked, by kind, and the
## level's run depth: the counts the ship carries out when it escapes (CRF-2), and
## nothing when it was lost. The suite's last step with the check adds up every one
## of those flights and fails when a kind that `ComponentSources` says the shallowest
## of those depths can give was banked zero times across them all. Random drops may
## miss on one seed, so a single flight's gap is no failure; a kind that no seed
## ever gives is (the playtest in #1540: Core Glass had no source at all).
##
## The earlier flights are read back from the suite's report, so the check keeps no
## state of its own. It reads the scene and the shipped data and changes nothing.

const CHECK: String = "kinds_reachable"
## Measurement keys. BANKED is a JSON object of kind to count, as `collected` writes it.
const BANKED: String = "banked_by_kind"
const DEPTH: String = "depth"
const TOTALS: String = "banked_across_seeds"
const REACHABLE: String = "reachable_kinds"
## Keys of one flight in `judge`.
const ID: String = "id"


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func _judge(step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	if not runner.flown():
		return [AcceptanceReport.RESULT_FAIL, "no replay was flown"]
	var level_start: LevelStart = runner.main.get("level_start") as LevelStart
	if level_start == null or level_start.run == null or not level_start.run.active():
		return [AcceptanceReport.RESULT_FAIL, "the scene flies no run"]
	var session: LocalSession = runner.main.get("session") as LocalSession
	if session == null or session.sim.component_rules == null:
		return [AcceptanceReport.RESULT_FAIL, "the level flew without component drops"]
	var loaded: ComponentSourcesFiles = ComponentSourcesFiles.load_shipped()
	if loaded.error != "":
		return [AcceptanceReport.RESULT_FAIL, "the component sources could not be read: " + loaded.error]
	var depth: int = level_start.run.state.current_depth()
	var banked: Dictionary[String, int] = banked_of(session.sim)
	measurements[DEPTH] = depth
	measurements[BANKED] = JSON.stringify(banked, "", true)
	var suite_index: int = runner.reports.size() - 1
	if suite_index < 0 or suite_index >= runner.suites.size():
		return [AcceptanceReport.RESULT_FAIL, "no suite is running"]
	var flights: Array[Dictionary] = earlier_flights(runner.reports[suite_index])
	flights.append({ID: step.id, DEPTH: depth, BANKED: banked})
	return judge(group_of(runner.suites[suite_index]), flights, loaded.sources, measurements)


## What a level banks when it ends: the sim's `collected` counts on an escape,
## nothing when the ship was lost or the level is still running.
static func banked_of(sim: Sim) -> Dictionary[String, int]:
	if sim.outcome() != ExitRule.Outcome.ESCAPED:
		return {}
	return AcceptanceCollectedCheck.counts_of(sim.collected)


## The ids of `suite`'s steps that list this check, in suite order.
static func group_of(suite: AcceptanceSuite) -> Array[String]:
	var ids: Array[String] = []
	for found: AcceptanceStep in suite.steps:
		if found.has_check(CHECK):
			ids.append(found.id)
	return ids


## The flights this check already counted in `report`: {id, depth, banked_by_kind}.
static func earlier_flights(report: AcceptanceReport) -> Array[Dictionary]:
	var flights: Array[Dictionary] = []
	for entry: Dictionary in report.steps:
		var measured: Dictionary = entry.get("measurements", {})
		if not measured.has(BANKED) or not measured.has(DEPTH):
			continue
		var parsed: Variant = JSON.parse_string(str(measured[BANKED]))
		if typeof(parsed) != TYPE_DICTIONARY:
			continue
		var counts: Dictionary[String, int] = {}
		for kind: Variant in parsed:
			counts[str(kind)] = int(parsed[kind])
		flights.append({ID: str(entry.get(ID, "")), DEPTH: int(measured[DEPTH]), BANKED: counts})
	return flights


## [result, message] for the newest of `flights` (each {id, depth, banked_by_kind},
## the step being judged last), given `group`, the ids of every step with the check.
## A step before the group's last passes once it has counted its own flight; the
## last one judges them all against `sources`.
static func judge(group: Array[String], flights: Array[Dictionary], sources: ComponentSources,
		measurements: Dictionary) -> Array:
	var own: Dictionary = flights.back()
	var own_text: String = "depth %d banked %s" % [int(own[DEPTH]), JSON.stringify(own[BANKED], "", true)]
	if group.is_empty() or str(own[ID]) != group.back():
		return [AcceptanceReport.RESULT_PASS, "%s; the kinds are judged on %s" % [own_text,
			group.back() if not group.is_empty() else "the last step with the check"]]
	var totals: Dictionary[String, int] = {}
	var shallowest: int = RunPlan.MOST_LEVELS
	for id: String in group:
		var flight: Dictionary = _flight(flights, id)
		if flight.is_empty():
			return [AcceptanceReport.RESULT_FAIL, "step %s was not counted: its flight did not reach this check" % id]
		shallowest = mini(shallowest, int(flight[DEPTH]))
		var counts: Dictionary = flight[BANKED]
		for kind: Variant in counts:
			totals[str(kind)] = totals.get(str(kind), 0) + int(counts[kind])
	var reachable: Array[String] = []
	var never: Array[String] = []
	for kind: String in sources.kinds():
		if sources.at_depth(kind, shallowest).is_empty():
			continue
		reachable.append(kind)
		if totals.get(kind, 0) < 1:
			never.append("%s (%s)" % [kind, _source_names(sources.at_depth(kind, shallowest))])
	measurements[TOTALS] = JSON.stringify(totals, "", true)
	measurements[REACHABLE] = ", ".join(reachable)
	if reachable.is_empty():
		return [AcceptanceReport.RESULT_FAIL, "no component kind has a source at depth %d" % shallowest]
	if not never.is_empty():
		return [AcceptanceReport.RESULT_FAIL, "%d flights to depth %d banked %s; never banked: %s" % [group.size(),
			shallowest, measurements[TOTALS], ", ".join(never)]]
	return [AcceptanceReport.RESULT_PASS, "%d flights to depth %d banked every reachable kind: %s" % [group.size(),
		shallowest, measurements[TOTALS]]]


static func _flight(flights: Array[Dictionary], id: String) -> Dictionary:
	# The newest entry wins, so the step being judged counts as flown now.
	for index: int in range(flights.size() - 1, -1, -1):
		if str(flights[index][ID]) == id:
			return flights[index]
	return {}


static func _source_names(found: Array[ComponentSource]) -> String:
	var names: Array[String] = []
	for source: ComponentSource in found:
		names.append(source.robot_id if source.kind == ComponentSource.ROBOT else source.kind)
	return " or ".join(names)
