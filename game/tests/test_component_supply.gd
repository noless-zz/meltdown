extends RefCounted

## Component supply (#1655, CRF-1, CRF-2, CRF-7, ARC-4): over the target's run
## seeds, what a won run banks of each kind meets `data/run/component_supply.json`,
## and stops meeting it when no robot carries Circuit Shards. The runs are
## worked out by `component_supply_model.gd`; `component_supply_sweep.gd`
## flies the bot through the same runs for the numbers in the pull request.

const Model := preload("res://tests/component_supply_model.gd")
const Report := preload("res://tests/component_supply_report.gd")
const Flight := preload("res://tests/component_supply_flight.gd")
const SHARDS: String = "circuit_shards"


func _target() -> Dictionary:
	return Report.read_target(FileAccess.get_file_as_string(Report.TARGET_FILE))


func _judge(texts: Dictionary) -> Array[String]:
	var target: Dictionary = _target()
	var swept: Dictionary = Model.sweep(int(target["first_seed"]), int(target["runs"]),
			float(target["taken_share"]), texts)
	var found: Array[String] = []
	found.assign(swept["errors"])
	if not found.is_empty():
		return found
	var report: Dictionary = Report.summarise(swept["runs"], Report.kinds())
	return Report.misses(report, target, Report.upgrade_costs())


## The robot files with every Circuit Shards line taken out.
func _without_shards() -> Dictionary:
	var texts: Dictionary = Model.robot_texts()
	for id: String in texts:
		var data: Dictionary = JSON.parse_string(texts[id])
		var kept: Array = []
		for line: Dictionary in data.get("components", []):
			if line["id"] != SHARDS:
				kept.append(line)
		data["components"] = kept
		texts[id] = JSON.stringify(data)
	return texts


func test_the_target_file_reads() -> String:
	var target: Dictionary = _target()
	if target.has("error"):
		return "%s: %s" % [Report.TARGET_FILE, target["error"]]
	if int(target["runs"]) < 50:
		return "the target measures %d runs; the issue asks for at least 50" % int(target["runs"])
	if not target["zero_share_max"].has(SHARDS):
		return "the target does not limit the won runs that bank no Circuit Shards"
	return ""


func test_the_shipped_drops_meet_the_target() -> String:
	var found: Array[String] = _judge(Model.robot_texts())
	return "" if found.is_empty() else "; ".join(found)


func test_without_circuit_shards_in_any_table_the_target_fails() -> String:
	var found: Array[String] = _judge(_without_shards())
	for miss: String in found:
		if miss.begins_with(SHARDS + ": ") and miss.contains("banked none"):
			return ""
	return "with no Circuit Shards anywhere the target still passes: %s" % "; ".join(found)


func test_every_won_run_in_the_target_has_its_levels_and_robots() -> String:
	var target: Dictionary = _target()
	var swept: Dictionary = Model.sweep(int(target["first_seed"]), 3, float(target["taken_share"]))
	for run: Flight.RunSupply in swept["runs"]:
		if not run.won or run.levels < 3 or run.spawned < run.levels * 4:
			return "run %d: won %s, %d levels, %d robots" % [run.run_seed, run.won, run.levels, run.spawned]
	return "" if swept["runs"].size() == 3 else "%s" % [swept["errors"]]


func test_a_level_rolls_each_robot_as_the_core_does() -> String:
	var list: RobotSpawnList = RobotSpawnList.parse_json(
			'{"robots": [{"id": "hauler", "position": [0, 0, 0], "facing": [0, 0, -1]}, {"id": "hauler", "position": [0, 0, 5], "facing": [0, 0, -1]}]}')
	if list.error != "":
		return list.error
	var level: LevelDef = LevelDef.new()
	level.robots = list
	var texts: Dictionary = Model.robot_texts()
	var rules: ComponentPickup = RunLevelRules.read_components(RunLevelRules.COMPONENTS_DIR)
	var dropped: Dictionary = Model.level_drops(level, texts, rules)
	var expected: Dictionary = {}
	var hauler: RobotDef = RobotDef.parse_json(texts["hauler"])
	for serial: int in 2:
		for item: ComponentItem in ComponentPickup.roll(hauler, 0, serial, Vector3.ZERO, rules):
			if not rules.repairs.has(item.kind_id):
				expected[item.kind_id] = int(expected.get(item.kind_id, 0)) + item.count
	return "" if dropped == expected else "the level drops %s, the core rolls %s" % [dropped, expected]


func test_low_tenth_and_runs_to_pay() -> String:
	var amounts: Array[int] = [5, 0, 9, 3, 3, 4, 8, 7, 6, 2, 1]
	if Report.low_tenth(amounts) != 1:
		return "the lowest tenth of %s is %d" % [amounts, Report.low_tenth(amounts)]
	if Report.runs_to_pay(4, 2.0) != 2 or Report.runs_to_pay(5, 2.0) != 3 \
			or Report.runs_to_pay(2, 0.0) != -1 or Report.runs_to_pay(0, 0.0) != 0:
		return "runs_to_pay gives %d %d %d %d" % [Report.runs_to_pay(4, 2.0),
				Report.runs_to_pay(5, 2.0), Report.runs_to_pay(2, 0.0), Report.runs_to_pay(0, 0.0)]
	return ""


func test_lost_runs_are_left_out_of_the_report() -> String:
	var won: Flight.RunSupply = Flight.RunSupply.new()
	won.won = true
	won.banked = {SHARDS: 4}
	var lost: Flight.RunSupply = Flight.RunSupply.new()
	lost.banked = {SHARDS: 0}
	var report: Dictionary = Report.summarise([won, lost], [SHARDS] as Array[String])
	var row: Dictionary = report[SHARDS]
	if int(row["won"]) != 1 or float(row["mean"]) != 4.0 or int(row["zero_runs"]) != 0:
		return "the report reads %s" % row
	return ""


func test_a_flown_run_banks_only_what_its_escapes_carried() -> String:
	var fly: Callable = func(_level_seed: int, depth: int, _scale: float, _reward: Array[float],
			_alarm: float, _drop_seed: int) -> Flight.LevelSupply:
		var level: Flight.LevelSupply = Flight.LevelSupply.new()
		level.escaped = depth < 3
		level.collected = {SHARDS: depth}
		return level
	var shafts: ShaftOffer = ShaftOffer.build(FileAccess.get_file_as_string(Flight.SHAFTS_FILE))
	var run: Flight.RunSupply = Flight.fly_run(1, FileAccess.get_file_as_string(Flight.RUN_FILE),
			shafts, fly)
	if run.error != "" or run.won or run.levels != 3 or run.banked.get(SHARDS, 0) != 3:
		return "the run reads won %s, %d levels, banked %s, error %s" % [run.won, run.levels,
				run.banked, run.error]
	return ""


func test_misses_name_each_kind_that_falls_short() -> String:
	var target: Dictionary = {"zero_share_max": {SHARDS: 0.0}, "cheapest_within_runs": {SHARDS: 2},
			"every_kind_within_runs": 3}
	var costs: Array[Dictionary] = [{SHARDS: 3, "cell_salts": 2}, {"cell_salts": 4}]
	var report: Dictionary = {
		SHARDS: {"won": 10, "mean": 2.0, "low_tenth": 1, "zero_runs": 1},
		"cell_salts": {"won": 10, "mean": 3.0, "low_tenth": 1, "zero_runs": 0}}
	var found: Array[String] = Report.misses(report, target, costs)
	if found.size() != 2 or not found[0].contains("1 of 10") or not found[1].contains("takes 3 won runs"):
		return "the misses are %s" % [found]
	return ""
