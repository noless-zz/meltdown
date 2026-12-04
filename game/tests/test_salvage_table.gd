extends RefCounted

## A robot file's `salvage` key may be a weighted table (#1729, SLV-1, CMB-5,
## LGT-1, ARC-2, ARC-4): the robot drops one line, drawn by weight from its own
## stream. The shipped data makes at least one robot drop the flare, and no code
## outside the data names it.

const ROBOTS_DIR: String = "res://data/robots"
const WEAPONS_DIR: String = "res://data/weapons"
const GOOD: String = "{\"id\": \"probe\", \"hull\": 20.0, \"radius\": 0.8, \"max_speed\": 8.0, \"acceleration\": 16.0, \"turn_rate\": 120.0, \"movement\": \"hover\", \"weapon\": \"robot_pulse\", \"salvage\": %s}"
const TABLE: String = "[{\"id\": \"pulse_cannon\", \"weight\": 3}, {\"id\": \"needle_gun\", \"weight\": 1}]"
## Draws for the rate test, and how far the share may stray from the data's.
const DRAWS: int = 4000
const RATE_TOLERANCE: float = 0.03
## Folders whose code must never name a part (ARC-4).
const CODE_DIRS: Array[String] = ["res://core", "res://gen", "res://net", "res://view", "res://xr",
	"res://meta"]


## The ids of the shipped flares: weapon files that give `light_seconds`.
static func flare_ids() -> Array[String]:
	var ids: Array[String] = []
	for file: String in DirAccess.get_files_at(WEAPONS_DIR):
		if file.get_extension() != "json":
			continue
		var weapon: WeaponDef = WeaponDef.parse_json(FileAccess.get_file_as_string(WEAPONS_DIR.path_join(file)))
		if weapon.error == "" and weapon.is_flare():
			ids.append(file.get_basename())
	return ids


## The shipped robot types whose salvage table holds a flare.
static func flare_droppers() -> Array[RobotDef]:
	var flares: Array[String] = flare_ids()
	var found: Array[RobotDef] = []
	for file: String in DirAccess.get_files_at(ROBOTS_DIR):
		if file.get_extension() != "json":
			continue
		var def: RobotDef = RobotDef.parse_json(FileAccess.get_file_as_string(ROBOTS_DIR.path_join(file)))
		for line: SalvageDrop in def.salvage_table:
			if flares.has(line.id):
				found.append(def)
				break
	return found


## The flare's share of `def`'s table weights, from the data.
static func flare_share(def: RobotDef) -> float:
	var flares: Array[String] = flare_ids()
	var total: int = 0
	var flare_weight: int = 0
	for line: SalvageDrop in def.salvage_table:
		total += line.weight
		if flares.has(line.id):
			flare_weight += line.weight
	return float(flare_weight) / float(total)


func test_a_single_id_reads_as_before() -> String:
	var robot: RobotDef = RobotDef.parse_json(GOOD % "\"pulse_cannon\"")
	if robot.error != "" or robot.salvage != "pulse_cannon" or not robot.salvage_table.is_empty():
		return "single id read as %s %s (%s)" % [robot.salvage, robot.salvage_table, robot.error]
	if SalvageDrop.hash_values(robot.salvage_table) != []:
		return "a robot without a table adds to its values hash"
	for serial: int in 20:
		if SalvageDrop.pick(robot, 7, serial) != "pulse_cannon":
			return "a single id did not always drop"
	return ""


func test_a_table_reads_its_lines_and_its_first_is_the_main_part() -> String:
	var robot: RobotDef = RobotDef.parse_json(GOOD % TABLE)
	if robot.error != "":
		return robot.error
	if robot.salvage != "pulse_cannon" or robot.salvage_table.size() != 2:
		return "main %s, %d lines" % [robot.salvage, robot.salvage_table.size()]
	if robot.salvage_table[1].id != "needle_gun" or robot.salvage_table[1].weight != 1:
		return "second line %s x %d" % [robot.salvage_table[1].id, robot.salvage_table[1].weight]
	var plain: RobotDef = RobotDef.parse_json(GOOD % "\"pulse_cannon\"")
	if robot.values_hash() == plain.values_hash():
		return "the table does not change the values hash"
	return ""


func test_bad_tables_are_refused_naming_the_entry() -> String:
	var cases: Dictionary = {
		"[]": "1 to",
		"[{\"id\": \"pulse_cannon\"}]": "missing key \"weight\"",
		"[{\"id\": \"pulse_cannon\", \"weight\": 0}]": "weight",
		"[{\"id\": \"pulse_cannon\", \"weight\": 1.5}]": "weight",
		"[{\"id\": \"pulse_cannon\", \"weight\": 1001}]": "weight",
		"[{\"id\": \"Pulse\", \"weight\": 1}]": "a-z",
		"[{\"id\": \"pulse_cannon\", \"weight\": 1, \"chance\": 1}]": "unknown key \"chance\"",
		"[{\"id\": \"pulse_cannon\", \"weight\": 1}, {\"id\": \"pulse_cannon\", \"weight\": 2}]": "listed twice",
		"[\"pulse_cannon\"]": "JSON object",
		"7": "must be a string",
	}
	for value: String in cases:
		var robot: RobotDef = RobotDef.parse_json(GOOD % value)
		if robot.error == "" or not robot.error.contains("salvage") or not robot.error.contains(cases[value]):
			return "salvage %s gave \"%s\", expected a mention of %s" % [value, robot.error, cases[value]]
	return ""


## Same seed and spawn number, same part; the draw is spread over both lines.
func test_the_draw_is_seeded_per_robot() -> String:
	var robot: RobotDef = RobotDef.parse_json(GOOD % TABLE)
	var seen: Dictionary[String, bool] = {}
	for serial: int in 64:
		var part: String = SalvageDrop.pick(robot, 11, serial)
		if part != SalvageDrop.pick(robot, 11, serial):
			return "spawn %d drew two different parts" % serial
		seen[part] = true
	if seen.size() != 2:
		return "64 robots drew only %s" % [seen.keys()]
	return ""


## The replay's robot line carries the table, so a replay drops what was flown.
func test_a_replay_robot_line_keeps_the_table() -> String:
	var robot: RobotDef = RobotDef.parse_json(GOOD % TABLE)
	var spawn: RobotSpawn = RobotSpawn.new(robot, Vector3i.ZERO, Vector3i(0, 0, 1000), null)
	var replay: Replay = Replay.new()
	var seen: Dictionary[String, bool] = {"meltdown-replay": true}
	var problem: String = ReplayLines.parse_robot_line(replay, ReplayLines.robot_text(spawn), seen, 25)
	if problem != "":
		return problem
	var read: RobotDef = replay.robots[0].def
	if read.values_hash() != robot.values_hash() or read.salvage != robot.salvage:
		return "the robot read back from its line lost its table"
	return ""


## Criterion 1: at least one shipped robot drops the flare through its data, and
## no code file names a flare.
func test_a_shipped_robot_drops_the_flare_and_no_code_names_it() -> String:
	var flares: Array[String] = flare_ids()
	if flares.is_empty():
		return "no shipped weapon is a flare"
	if flare_droppers().is_empty():
		return "no robot file's salvage table holds %s" % [flares]
	for dir: String in CODE_DIRS:
		for file: String in DirAccess.get_files_at(dir):
			if file.get_extension() != "gd":
				continue
			var text: String = FileAccess.get_file_as_string(dir.path_join(file))
			for id: String in flares:
				if text.contains(id):
					return "%s names the flare %s" % [dir.path_join(file), id]
	return ""


## Criterion 3: across many robots of a flare dropper's type, the flare's share
## of the drops is the data's weight share.
func test_the_flare_drops_at_the_datas_rate() -> String:
	var flares: Array[String] = flare_ids()
	for def: RobotDef in flare_droppers():
		var wanted: float = flare_share(def)
		for run_seed: int in [0, 12345]:
			var hits: int = 0
			for serial: int in DRAWS:
				if flares.has(SalvageDrop.pick(def, run_seed, serial)):
					hits += 1
			var share: float = float(hits) / float(DRAWS)
			if absf(share - wanted) > RATE_TOLERANCE:
				return "%s with seed %d dropped a flare %.3f of the time, the data gives %.3f" % [
					def.id, run_seed, share, wanted]
	return ""


## Criterion 3: in a seeded level, the test tunnel with every shipped robot, some
## seed has a destroyed robot leave a flare floating, and the same seed always does.
func test_a_seeded_level_drops_a_flare() -> String:
	var flare_seed: int = FlareSalvage.flare_seed()
	if flare_seed < 0:
		return "no seed below %d makes a tunnel robot drop a flare" % FlareSalvage.SEED_LIMIT
	for attempt: int in 2:
		var session: LocalSession = FlareSalvage.tunnel_session(flare_seed)
		for robot: RobotState in session.sim.robots:
			robot.hull = 0.0
		var inputs: Array[ShipInput] = [ShipInput.new()]
		session.sim.step(inputs)
		var dropped: Array[String] = []
		for item: SalvageItem in session.sim.salvage:
			dropped.append(item.part_id)
		if not FlareSalvage.flare_in(session.sim, dropped):
			return "seed %d, attempt %d: the robots dropped %s, no flare" % [flare_seed, attempt + 1, dropped]
	return ""


const FlareSalvage := preload("res://tests/flare_salvage_recorder.gd")
