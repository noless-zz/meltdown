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
		"ship 1 robot 0 0 0": "expected a tuning or weapon line",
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


func test_equip_ship_only_before_the_first_tick() -> String:
	var sim: Sim = Sim.new(1, 2, null)
	if not sim.equip_ship(1, _loadout("needle_gun")) or sim.ships[1].primary_ids[0] != "needle_gun":
		return "equip_ship did not arm ship 1"
	if sim.ships[0].primary_ids[0] == "needle_gun":
		return "equip_ship armed ship 0 too"
	if sim.equip_ship(2, _loadout("needle_gun")):
		return "equip_ship took a ship index outside the ships"
	var inputs: Array[ShipInput] = [ShipInput.new(), ShipInput.new()]
	sim.step(inputs)
	return "" if not sim.equip_ship(0, _loadout("needle_gun")) else "equip_ship changed a ship after the first tick"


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
