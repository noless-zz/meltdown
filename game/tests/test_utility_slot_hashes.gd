extends RefCounted

## Utility slots and the state hash (#929, #1042, CRF-5, MP-2, ARC-2): empty
## slots keep the ship's and the sim's hash, a fitted module joins it, and the
## shipped replays keep their pinned hashes. Split from `test_ship_utility_slots.gd`
## (#2072) so the hash and replay checks sit apart from the ship file's parsing.

const Slots: GDScript = preload("res://tests/test_ship_utility_slots.gd")


func test_empty_utility_slots_keep_the_ship_hash() -> String:
	var bare: ShipState = ShipState.new()
	var fitted: ShipState = ShipState.new()
	Slots._resolved(Slots._parse(Slots._ship_data())).equip(fitted)
	var armed: ShipState = ShipState.new()
	var no_utility: Dictionary = Slots._ship_data()
	no_utility.erase("utility_slots")
	(no_utility["loadout"] as Dictionary).erase("utility")
	Slots._resolved(Slots._parse(no_utility)).equip(armed)
	if fitted.state_hash() != armed.state_hash():
		return "two empty utility slots changed an armed ship's hash"
	var empty: ShipState = ShipState.new()
	empty.utility_slots.assign(["", ""])
	if empty.state_hash() != bare.state_hash():
		return "empty utility slots changed a bare ship's hash"
	return ""


func test_a_fitted_module_joins_the_hash() -> String:
	# The hash must see a fitted module, or a desync would hide (MP-2).
	var empty: ShipState = ShipState.new()
	empty.utility_slots.assign(["", ""])
	var fitted: ShipState = ShipState.new()
	fitted.utility_slots.assign(["look_aim", ""])
	var other_slot: ShipState = ShipState.new()
	other_slot.utility_slots.assign(["", "look_aim"])
	if fitted.state_hash() == empty.state_hash():
		return "a fitted module left the hash unchanged"
	if fitted.state_hash() == other_slot.state_hash():
		return "the same module in another slot hashed alike"
	return ""


func test_sim_equip_with_the_shipped_file_keeps_the_sim_hash() -> String:
	var with_slots: Sim = Sim.new(929, 2)
	with_slots.equip(Slots._resolved(Slots._parse(Slots._ship_data())))
	var data: Dictionary = Slots._ship_data()
	data.erase("utility_slots")
	(data["loadout"] as Dictionary).erase("utility")
	var without: Sim = Sim.new(929, 2)
	without.equip(Slots._resolved(Slots._parse(data)))
	if with_slots.ships[0].utility_slots.size() != 2:
		return "sim ships got %s" % [with_slots.ships[0].utility_slots]
	for i: int in 60:
		var inputs: Array[ShipInput] = [
			ShipInput.new(Vector3i(0, 0, -1000), Vector3i(0, 60, 0), false, false, i % 3 == 0),
			ShipInput.new(Vector3i(200, 0, -500), Vector3i.ZERO, i % 20 < 10, false, false)]
		with_slots.step(inputs)
		without.step(inputs)
	if with_slots.state_hash() != without.state_hash():
		return "hash %d with empty utility slots, %d without" % [with_slots.state_hash(), without.state_hash()]
	return ""


func test_shipped_replays_keep_their_pinned_hashes() -> String:
	# None of them carries a utility module, so knowing look_aim changes no run
	# (#1042). Replays a suite flies on a generated level pin the hash of that
	# level's session, which their own steps' tests check; here every replay is
	# read, and the box-world ones are flown.
	var dir: String = "res://acceptance/replays"
	var on_levels: Array[String] = _replays_flown_on_levels()
	var checked: int = 0
	for file: String in DirAccess.get_files_at(dir):
		if not file.ends_with(".replay"):
			continue
		var path: String = dir.path_join(file)
		var replay: Replay = Replay.load_file(path)
		if replay.error != "":
			return "%s: %s" % [file, replay.error]
		if replay.loadout != null and not replay.loadout.utility_ids.is_empty():
			return "%s carries utility modules %s" % [file, replay.loadout.utility_ids]
		if replay.expected_hash == Replay.NO_HASH or on_levels.has(path):
			continue
		var sim: Sim = replay.run()
		if sim == null:
			return "%s: %s" % [file, replay.run_error]
		if sim.state_hash() != replay.expected_hash:
			return "%s ends at hash %d, pinned %d" % [file, sim.state_hash(), replay.expected_hash]
		checked += 1
	if checked == 0:
		return "no shipped replay was flown"
	return ""


## Replay paths of suite steps that fly a generated level (a `seed` or `run` key, or `next_replay`).
static func _replays_flown_on_levels() -> Array[String]:
	var paths: Array[String] = []
	var suites: String = "res://acceptance/suites"
	var files: Array[String] = []
	files.assign(DirAccess.get_files_at(suites))
	for part: String in DirAccess.get_directories_at(suites):  # A suite's parts, such as m6/hazards.json.
		for file: String in DirAccess.get_files_at(suites.path_join(part)):
			files.append(part.path_join(file))
	for file: String in files:
		if not file.ends_with(".json"):
			continue
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(suites.path_join(file)))
		var steps: Variant = data.get("steps", []) if data is Dictionary else data
		if not steps is Array:
			continue
		for step: Variant in steps:
			if step is Dictionary and (step.has("seed") or step.has("run")) and step.has("replay"):
				paths.append(str(step["replay"]))
			if step is Dictionary and step.has("next_replay"):  # A run's next level (#1065).
				paths.append(str(step["next_replay"]))
	return paths
