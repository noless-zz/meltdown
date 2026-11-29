extends RefCounted

## The m4 `kinds_reachable` check (#1540, CRF-1, CRF-7, DEV-6): every step with it
## reports what its level banked by kind, and the suite's last such step fails
## when a kind its depth can give was banked zero times across all of them.

const Check := preload("res://acceptance/checks/kinds_reachable_check.gd")
const SUITE_PATH: String = "res://acceptance/suites/m4.json"
const HAULER: String = '{"id": "hauler", "name": "Hauler", "hull": 40.0, "radius": 1.6, "max_speed": 6.0,' \
	+ ' "acceleration": 8.0, "turn_rate": 60.0, "movement": "chase", "weapon": "robot_slug", "salvage": "slug_thrower",' \
	+ ' "components": [{"id": "scrap_alloy", "chance": 0.7, "count": [1, 3]},' \
	+ ' {"id": "circuit_shards", "chance": 0.25, "count": [1, 1]}]}'
const GRANT: String = '{"pickup_reach": 2.5, "reactor_grant": {"id": "core_glass", "first_level": 2, "count": 1, "per_level": 1}}'
const GROUP: Array[String] = ["deep", "steady"]


static func _sources() -> ComponentSources:
	var robots: Array[RobotDef] = [RobotDef.parse_json(HAULER)]
	return ComponentSources.build(robots, {"hauler": 1}, ComponentPickup.parse_json(GRANT).reactor_grant)


static func _flight(id: String, depth: int, banked: Dictionary[String, int]) -> Dictionary:
	return {Check.ID: id, Check.DEPTH: depth, Check.BANKED: banked}


func test_a_step_before_the_last_reports_its_own_flight_and_passes() -> String:
	var measured: Dictionary = {}
	var result: Array = Check.judge(GROUP, [_flight("deep", 2, {"core_glass": 1})], _sources(), measured)
	if result[0] != AcceptanceReport.RESULT_PASS or not str(result[1]).contains("judged on steady") \
			or not str(result[1]).contains("{\"core_glass\":1}"):
		return "the first step gave %s" % [result]
	return ""


func test_the_last_step_passes_when_every_reachable_kind_was_banked_across_the_flights() -> String:
	var flights: Array[Dictionary] = [_flight("deep", 2, {"scrap_alloy": 2, "circuit_shards": 1}),
		_flight("steady", 2, {"core_glass": 1})]
	var measured: Dictionary = {}
	var result: Array = Check.judge(GROUP, flights, _sources(), measured)
	if result[0] != AcceptanceReport.RESULT_PASS:
		return "gave %s" % [result]
	if measured.get(Check.REACHABLE) != "circuit_shards, core_glass, scrap_alloy" \
			or measured.get(Check.TOTALS) != "{\"circuit_shards\":1,\"core_glass\":1,\"scrap_alloy\":2}":
		return "measured %s" % measured
	return ""


func test_the_last_step_fails_on_a_kind_no_flight_banked_and_names_its_source() -> String:
	var flights: Array[Dictionary] = [_flight("deep", 2, {"scrap_alloy": 2, "circuit_shards": 1}),
		_flight("steady", 2, {"scrap_alloy": 1})]
	var result: Array = Check.judge(GROUP, flights, _sources(), {})
	if result[0] != AcceptanceReport.RESULT_FAIL or not str(result[1]).contains("never banked: core_glass (reactor)"):
		return "gave %s" % [result]
	return ""


func test_a_kind_from_deeper_down_is_not_asked_of_a_shallower_flight() -> String:
	# The reactor grants core_glass from depth 2, so a depth-1 group need not bank it.
	var flights: Array[Dictionary] = [_flight("deep", 1, {"scrap_alloy": 2}), _flight("steady", 2, {"circuit_shards": 1})]
	var measured: Dictionary = {}
	var result: Array = Check.judge(GROUP, flights, _sources(), measured)
	if result[0] != AcceptanceReport.RESULT_PASS or measured.get(Check.REACHABLE) != "circuit_shards, scrap_alloy":
		return "gave %s, judged %s" % [result, measured.get(Check.REACHABLE)]
	return ""


func test_a_step_of_the_group_that_was_not_counted_fails_the_last() -> String:
	var result: Array = Check.judge(GROUP, [_flight("steady", 2, {"core_glass": 1, "scrap_alloy": 1,
		"circuit_shards": 1})], _sources(), {})
	if result[0] != AcceptanceReport.RESULT_FAIL or not str(result[1]).contains("step deep was not counted"):
		return "gave %s" % [result]
	return ""


func test_earlier_flights_are_read_back_from_the_report() -> String:
	var report: AcceptanceReport = AcceptanceReport.new("m4")
	report.add_step("run_advances", AcceptanceReport.RESULT_PASS, "", {"collected": "{}"})
	report.add_step("deep", AcceptanceReport.RESULT_PASS, "", {Check.DEPTH: 2,
		Check.BANKED: JSON.stringify({"core_glass": 1, "scrap_alloy": 2}, "", true)})
	var flights: Array[Dictionary] = Check.earlier_flights(report)
	if flights.size() != 1 or flights[0][Check.ID] != "deep" or flights[0][Check.DEPTH] != 2 \
			or flights[0][Check.BANKED] != {"core_glass": 1, "scrap_alloy": 2}:
		return "read %s" % [flights]
	return ""


func test_a_level_not_escaped_banks_nothing() -> String:
	var sim: Sim = Sim.new(1, 1)
	sim.collected["scrap_alloy"] = 2
	if not Check.banked_of(sim).is_empty():
		return "a running level banked %s" % Check.banked_of(sim)
	return ""


func test_m4_lists_the_check_on_its_level_two_bot_flights_and_their_pins_cover_every_kind() -> String:
	var suite: AcceptanceSuite = AcceptanceSuite.load_file(SUITE_PATH)
	if suite.error != "":
		return suite.error
	var group: Array[String] = Check.group_of(suite)
	if group != ["shaft_rewards", "shaft_rewards_steady"]:
		return "m4 lists the check on %s" % [group]
	var loaded: ComponentSourcesFiles = ComponentSourcesFiles.load_shipped()
	if loaded.error != "":
		return loaded.error
	var flights: Array[Dictionary] = []
	for found: AcceptanceStep in suite.steps:
		if group.has(found.id):
			if found.next_replay_path == "" or found.expected_outcome != ExitRule.Outcome.ESCAPED:
				return "%s does not fly an escaped level 2" % found.id
			flights.append(_flight(found.id, 2, found.expected_collected))
	var result: Array = Check.judge(group, flights, loaded.sources, {})
	if result[0] != AcceptanceReport.RESULT_PASS:
		return "the pinned counts would fail: %s" % result[1]
	return ""
