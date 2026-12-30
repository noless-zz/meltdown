extends RefCounted

## One ship's own salvage slots in a replay and in the text a fitted ship
## travels as (#3250, CRW-1, CRW-3, ARC-2, MP-2): written only when there are
## some, held to the crew's cap where a ship arrives, and part of the state hash.

const CAP: int = 2


func test_the_slots_travel_and_replay_with_one_ship() -> String:
	var replay: Replay = _two_ships()
	var problem: String = ReplayShipLines.read_ship(replay, 1, ReplayShipLines.ship_text(null, null, 2), [], CAP)
	if problem != "":
		return problem
	var text: String = replay.to_text()
	if not text.begins_with("%s %d\n" % [Replay.FORMAT_NAME, ReplayHoldSlotsLine.VERSION]) \
			or not text.contains("\nship 1 hold_slots 2\n"):
		return "a replay with slots was written as %s" % text
	var copy: Replay = Replay.from_text(text)
	if copy.error != "" or copy.to_text() != text:
		return "the replay did not read back the same: %s" % copy.error
	var sim: Sim = copy.run()
	var holds: Array[int] = [sim.ships[0].hold_capacity, sim.ships[1].hold_capacity]
	if holds != [ShipState.HOLD_CAPACITY, ShipState.HOLD_CAPACITY + 2]:
		return "the holds are %s; only ship 1 brought two slots" % [holds]
	return "" if sim.state_hash() == replay.run().state_hash() else "the read-back replay started differently"


func test_a_replay_without_slots_is_written_and_hashed_as_before() -> String:
	var tuning: ShipTuning = ShipTuning.new()
	if ReplayShipLines.ship_text(tuning, null, 0) != ReplayLines.tuning_text(tuning):
		return "a ship without slots has another text"
	var plain: Replay = _two_ships()
	if plain.to_text().contains("hold_slots") or ReplayShipLines.format_version(plain) != 0:
		return "a replay without slots was written as %s" % plain.to_text()
	# The hash as `SimHash` took it before ships had slots of their own.
	var sim: Sim = plain.run()
	var before: int = hash([sim.run_seed, sim.tick, sim.ships[0].state_hash(), sim.ships[1].state_hash()] as Array[int])
	if sim.state_hash() != before:
		return "a replay without slots is hashed another way"
	# A solo crew's slots are every ship's and stay on the crew line.
	var solo: Replay = Replay.new(5, 1)
	solo.crew = CrewBonus.of(2, 0)
	sim = solo.run()
	before = hash([sim.run_seed, sim.tick, sim.ships[0].state_hash(), solo.crew.values_hash()] as Array[int])
	if sim.state_hash() != before or solo.to_text().contains("hold_slots 2"):
		return "a solo crew's run is hashed or written another way"
	return ""


func test_the_hash_tells_whose_slots_they_are() -> String:
	var hashes: Array[int] = [_two_ships().run().state_hash()]
	for ship: int in 2:
		for slots: int in [1, 2]:
			var replay: Replay = _two_ships()
			replay.ship_hold_slots[ship] = slots
			var state: int = replay.run().state_hash()
			if hashes.has(state):
				return "ship %d with %d slots has the hash of another start" % [ship, slots]
			hashes.append(state)
	return ""


func test_bad_slots_are_refused_with_the_reason() -> String:
	var cases: Dictionary[String, String] = {
		"hold_slots 3": "3 extra salvage slots are more than the 2 a crew may give",
		"hold_slots 0": "must be 1 to 16, found 0",
		"hold_slots -1": "must be 1 to 16, found -1",
		"hold_slots 17": "must be 1 to 16, found 17",
		"hold_slots 1.5": "needs a whole number",
		"hold_slots two": "needs a whole number",
		"hold_slots 1\nhold_slots 1": "'hold_slots' appears twice",
	}
	for text: String in cases:
		var replay: Replay = _two_ships()
		var problem: String = ReplayShipLines.read_ship(replay, 1, text, [], CAP)
		if not problem.contains(cases[text]):
			return "'%s' gave \"%s\", not one about %s" % [text, problem, cases[text]]
		if not replay.ship_hold_slots.is_empty():
			return "the refused '%s' still changed the ship" % text
	if ReplayShipLines.read_ship(_two_ships(), 1, "hold_slots 1") == "":
		return "a caller that names no cap took a slot"
	var old: Replay = Replay.from_text("%s 35\nseed 1\nships 2\nship 1 hold_slots 1\ninputs\n" % Replay.FORMAT_NAME)
	return "" if old.error.contains("version 36") else "a version 35 file took slots: \"%s\"" % old.error


func test_the_lobby_and_the_launch_hold_a_ship_to_the_roles_files_cap() -> String:
	var roles: CrewRoles = CrewRoles.parse_json(FileAccess.get_file_as_string(CrewRoles.ROLES_FILE))
	var cap: int = roles.cap(CrewBenefits.SALVAGE_STAT)
	if cap < 1 or SpawnLoader.hold_slots_cap() != cap:
		return "the cap read is %d, the file's %d" % [SpawnLoader.hold_slots_cap(), cap]
	if SpawnLoader.hold_slots_cap("res://data/crew/none.json") != 0:
		return "a missing roles file gives slots"
	var over: String = ReplayHoldSlotsLine.text(cap + 1)
	var lobby: CoopLobby = CoopLobby.new()
	if lobby.join("Noa", over) != 0 or not lobby.refusal.contains("extra salvage slots"):
		return "the lobby took %s: \"%s\"" % [over, lobby.refusal]
	if lobby.join("Noa", ReplayHoldSlotsLine.text(cap)) == 0:
		return "the lobby refused a crew at the cap: \"%s\"" % lobby.refusal
	var reasons: Array[String] = []
	if CoopLaunch.new(1, 1, [over] as Array[String]).header(Replay.new(1, 1), reasons) != null \
			or not str(reasons).contains("ship 0 was refused") or not str(reasons).contains("extra salvage slots"):
		return "the launch took %s: %s" % [over, reasons]
	return ""


static func _two_ships() -> Replay:
	var replay: Replay = Replay.new(5, 2)
	replay.set_box(Vector3i(-20000, -20000, -60000), Vector3i(20000, 20000, 20000))
	return replay
