extends RefCounted

## Per-ship tuning and weapons in a replay (#2296): each co-op player flies the
## ship they fitted, and the replay carries and replays it exactly.

const SHIP_FILE: String = "res://data/ships/default_ship.json"
const WEAPON_DIR: String = "res://data/weapons"


func test_ship_lines_round_trip_and_replay_the_same() -> String:
	var replay: Replay = _two_ships()
	var fast: ShipTuning = _tuning({"max_speed": 31.5})
	var problem: String = ReplayShipLines.read_ship(replay, 1, ReplayShipLines.ship_text(fast, _loadout("needle_gun")))
	if problem != "":
		return problem
	var text: String = replay.to_text()
	if not text.begins_with("%s %d\n" % [Replay.FORMAT_NAME, ReplayShipLines.VERSION]):
		return "a replay with ship lines was written as %s" % text.get_slice("\n", 0)
	var copy: Replay = Replay.from_text(text)
	if copy.error != "":
		return "the replay did not read back: %s" % copy.error
	if copy.to_text() != text:
		return "the replay did not write back the same"
	var sim: Sim = copy.run()
	if sim == null:
		return copy.run_error
	if not is_equal_approx(sim.ships[1].max_speed, 31.5) or is_equal_approx(sim.ships[0].max_speed, 31.5):
		return "ship speeds %.1f and %.1f; only ship 1 was fitted fast" % [
			sim.ships[0].max_speed, sim.ships[1].max_speed]
	if sim.ships[1].primary_ids[0] != "needle_gun" or sim.ships[0].primary_ids[0] == "needle_gun":
		return "ship primaries %s and %s; only ship 1 carries the needle gun" % [
			sim.ships[0].primary_ids, sim.ships[1].primary_ids]
	return "" if sim.state_hash() == replay.run().state_hash() else "the read-back replay started differently"


func test_replay_without_ship_lines_keeps_its_version() -> String:
	var replay: Replay = _two_ships()
	var version: String = replay.to_text().get_slice("\n", 0)
	return "" if version != "%s %d" % [Replay.FORMAT_NAME, ReplayShipLines.VERSION] \
			else "a replay with no ship lines was written as version %d" % ReplayShipLines.VERSION


func test_bad_ship_lines_are_rejected() -> String:
	var base: String = "%s %d\nseed 1\nships 2\n" % [Replay.FORMAT_NAME, Replay.FORMAT_VERSION]
	var tuning: String = ReplayLines.tuning_text(_tuning({}))
	var cases: Dictionary[String, String] = {
		"ship 2 " + tuning: "not one of the 2 ships",
		"ship x " + tuning: "needs a ship number",
		"ship 1 robot 0 0 0": "expected a tuning, weapon, utility or hold_slots line",
		"ship 1 %s\nship 1 %s" % [tuning, tuning]: "appears twice",
	}
	for lines: String in cases:
		var read: Replay = Replay.from_text(base + lines + "\ninputs\n")
		if read.error.find(cases[lines]) < 0:
			return "'%s' gave \"%s\", not one about %s" % [lines.left(30), read.error, cases[lines]]
	var old: Replay = Replay.from_text("%s 28\nseed 1\nships 2\nship 1 %s\ninputs\n" % [Replay.FORMAT_NAME, tuning])
	if old.error.find("version 29") < 0:
		return "a version 28 file took a ship line: \"%s\"" % old.error
	# Two ships may each have their own tuning line.
	var both: Replay = Replay.from_text(base + "ship 0 %s\nship 1 %s\ninputs\n" % [tuning, tuning])
	return "" if both.error == "" else "one tuning line per ship was refused: %s" % both.error


func test_modules_travel_and_replay_with_the_ship() -> String:
	var replay: Replay = _two_ships()
	var known: Array[String] = ["aim_assist", "wide_radar"]
	var fitted: ShipLoadout = _fitted(["wide_radar", "aim_assist"], 3)
	var problem: String = ReplayShipLines.read_ship(replay, 1, ReplayShipLines.ship_text(null, fitted), known)
	if problem != "":
		return problem
	var text: String = replay.to_text()
	if not text.begins_with("%s %d\n" % [Replay.FORMAT_NAME, ReplayUtilityLine.VERSION]):
		return "a replay with modules was written as %s" % text.get_slice("\n", 0)
	var copy: Replay = Replay.from_text(text)
	if copy.error != "" or copy.to_text() != text:
		return "the replay did not read back the same: %s" % copy.error
	var sim: Sim = copy.run()
	if sim.ships[1].utility_slots != (["wide_radar", "aim_assist", ""] as Array[String]):
		return "ship 1 flies with %s" % [sim.ships[1].utility_slots]
	if not sim.ships[0].utility_slots.is_empty():
		return "ship 0, fitted with nothing, flies with %s" % [sim.ships[0].utility_slots]
	return "" if sim.state_hash() == replay.run().state_hash() else "the read-back replay started differently"


func test_a_ship_without_modules_is_written_as_before() -> String:
	var armed: ShipLoadout = _loadout("needle_gun")
	var before: String = ReplayShipLines.ship_text(null, armed)
	armed.utility_slots = 2
	if ReplayShipLines.ship_text(null, armed) != before or before.contains("utility"):
		return "empty utility slots changed the ship's text"
	var replay: Replay = _two_ships()
	replay.ship_loadouts[1] = armed
	var first: String = replay.to_text().get_slice("\n", 0)
	return "" if first == "%s %d" % [Replay.FORMAT_NAME, ReplayShipLines.VERSION] else "it was written as %s" % first


func test_bad_modules_are_refused_with_the_reason() -> String:
	var known: Array[String] = ["aim_assist", "look_aim", "wide_radar"]
	var cases: Dictionary[String, String] = {
		'utility 2 ["death_ray"]': 'names module "death_ray", which is not a known utility module',
		'utility 1 ["wide_radar","aim_assist"]': "has 2 modules, more than the 1",
		'utility 9 ["wide_radar"]': "utility slots must be 0 to 4, found 9",
		'utility -1 []': "utility slots must be 0 to 4, found -1",
		'utility ["wide_radar"]': "utility needs a number of slots",
		'utility 2 ["wide_radar"': "invalid JSON",
		'utility 2 {"a":1}': "must be a list",
		'utility 2 [1]': "must be a string",
		'utility 2 ["wide_radar"]\nutility 2 ["wide_radar"]': "'utility' appears twice",
	}
	for text: String in cases:
		var replay: Replay = _two_ships()
		var problem: String = ReplayShipLines.read_ship(replay, 1, text, known)
		if not problem.contains(cases[text]):
			return "'%s' gave \"%s\", not one about %s" % [text, problem, cases[text]]
		if not replay.ship_loadouts.is_empty():
			return "the refused '%s' still changed the ship" % text
	var old: Replay = Replay.from_text(
		"%s 32\nseed 1\nships 2\nship 1 utility 2 [\"wide_radar\"]\ninputs\n" % Replay.FORMAT_NAME)
	if not old.error.contains("version 33"):
		return "a version 32 file took modules: \"%s\"" % old.error
	var lobby: CoopLobby = CoopLobby.new()
	if lobby.join("Noa", 'utility 2 ["death_ray"]') != 0 or not lobby.refusal.contains("death_ray"):
		return "the lobby took an unknown module: \"%s\"" % lobby.refusal
	var launch: CoopLaunch = CoopLaunch.new(1, 1, ['utility 2 ["death_ray"]'] as Array[String])
	var reasons: Array[String] = []
	if launch.header(Replay.new(1, 1), reasons) != null or not str(reasons).contains("death_ray"):
		return "the launch took an unknown module: %s" % [reasons]
	return "" if lobby.join("Noa", 'utility 2 ["wide_radar"]') != 0 else "a known module was refused: %s" % lobby.refusal


static func _fitted(modules: Array, slots: int) -> ShipLoadout:
	var loadout: ShipLoadout = ShipLoadout.from_data({"utility": modules})
	loadout.utility_slots = slots
	return loadout


func _two_ships() -> Replay:
	var replay: Replay = Replay.new(5, 2)
	replay.set_box(Vector3i(-20000, -20000, -60000), Vector3i(20000, 20000, 20000))
	replay.tuning = _tuning({})
	return replay


func _tuning(changes: Dictionary) -> ShipTuning:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SHIP_FILE))
	data.merge(changes, true)
	return ShipTuning.parse_json(JSON.stringify(data))


func _loadout(primary: String) -> ShipLoadout:
	var loadout: ShipLoadout = ShipLoadout.from_data({"primary": [primary]})
	var texts: Dictionary = {primary: FileAccess.get_file_as_string("%s/%s.json" % [WEAPON_DIR, primary])}
	var problem: String = loadout.resolve(texts)
	assert(problem == "", problem)
	return loadout
