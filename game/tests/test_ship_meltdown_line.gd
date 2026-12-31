extends RefCounted

## The seconds a pilot's crew adds to the meltdown, in the text a fitted ship travels
## as (#3251, CRW-1, CRW-3, RUN-5, MP-2, ARC-2): the team gets the most any one ship
## brings, a ship over the crew's cap is refused, and without seconds nothing changes.

const CAP: int = 20


func test_the_team_gets_the_most_of_any_ship_and_never_the_sum() -> String:
	var cases: Dictionary[Array, int] = {[5, 15]: 15, [15, 5]: 15, [0, 5]: 5, [5, 0]: 5, [20, 20]: 20, [10, 10, 5, 0]: 10}
	for brought: Array in cases:
		var ships: Array[String] = []
		for seconds: int in brought:
			ships.append(ReplayShipLines.ship_text(null, null, 0, seconds))
		var problems: Array[String] = []
		var header: Replay = CoopLaunch.new(1, 1, ships).header(_level(), problems)
		if header == null:
			return "%s was refused: %s" % [brought, problems]
		if header.crew == null or header.crew.meltdown_seconds != cases[brought] or header.crew.hold_slots != 0:
			return "%s gave the team %s" % [brought, header.crew.to_json() if header.crew != null else "nothing"]
		var sim: Sim = header.run()
		if sim.reactor.meltdown_ticks() != (60 + cases[brought]) * ReactorState.TICKS_PER_SECOND:
			return "with %s the countdown is %d ticks" % [brought, sim.reactor.meltdown_ticks()]
	return ""


func test_the_seconds_leave_each_ships_own_slots_alone_and_replay() -> String:
	var ships: Array[String] = [ReplayShipLines.ship_text(null, null, 2, 5), ReplayShipLines.ship_text(null, null, 0, 10)]
	var header: Replay = CoopLaunch.new(1, 1, ships).header(_level())
	if header == null:
		return "the launch was refused"
	var sim: Sim = header.run()
	if sim.ships[0].hold_capacity != ShipState.HOLD_CAPACITY + 2 or sim.ships[1].hold_capacity != ShipState.HOLD_CAPACITY:
		return "the holds are %d and %d" % [sim.ships[0].hold_capacity, sim.ships[1].hold_capacity]
	var text: String = header.to_text()
	var copy: Replay = Replay.from_text(text)
	if copy.error != "" or copy.to_text() != text or copy.run().state_hash() != sim.state_hash():
		return "the team's replay did not read back the same: %s" % copy.error
	if copy.run().reactor.crew_seconds != 10:
		return "the replay's countdown has %d extra seconds" % copy.run().reactor.crew_seconds
	return ""


func test_without_seconds_nothing_changes() -> String:
	var tuning: ShipTuning = ShipTuning.new()
	if ReplayShipLines.ship_text(tuning, null, 2, 0) != ReplayShipLines.ship_text(tuning, null, 2):
		return "a ship without seconds has another text"
	var ships: Array[String] = [ReplayShipLines.ship_text(null, null), ReplayShipLines.ship_text(null, null)]
	var header: Replay = CoopLaunch.new(1, 1, ships).header(_level())
	if header == null or header.crew != null or header.to_text().contains("\ncrew ") or header.run().crew != null:
		return "a team without Reactor Hands got a crew line"
	return ""


func test_bad_seconds_are_refused_with_the_reason() -> String:
	var cases: Dictionary[String, String] = {
		"meltdown_seconds 21": "21 extra seconds of meltdown are more than the 20 a crew may give",
		"meltdown_seconds 0": "must be 1 to 600, found 0",
		"meltdown_seconds -5": "must be 1 to 600, found -5",
		"meltdown_seconds 601": "must be 1 to 600, found 601",
		"meltdown_seconds 2.5": "needs a whole number",
		"meltdown_seconds 5\nmeltdown_seconds 5": "'meltdown_seconds' appears twice",
	}
	for text: String in cases:
		var replay: Replay = Replay.new(5, 2)
		var problem: String = ReplayShipLines.read_ship(replay, 1, text, [], 0, CAP)
		if not problem.contains(cases[text]):
			return "'%s' gave \"%s\", not one about %s" % [text, problem, cases[text]]
		if replay.crew != null:
			return "the refused '%s' still changed the team's countdown" % text
	if ReplayShipLines.read_ship(Replay.new(5, 2), 1, "meltdown_seconds 5") == "":
		return "a caller that names no cap took the seconds"
	# A replay holds what the team got on its crew line, so a ship's line there says nothing.
	var file: Replay = Replay.from_text("%s 36\nseed 1\nships 2\nship 1 meltdown_seconds 5\ninputs\n" % Replay.FORMAT_NAME)
	return "" if file.error.contains("found 'meltdown_seconds'") else "a replay file took it: \"%s\"" % file.error


func test_the_lobby_and_the_launch_hold_a_ship_to_the_roles_files_cap() -> String:
	var roles: CrewRoles = CrewRoles.parse_json(FileAccess.get_file_as_string(CrewRoles.ROLES_FILE))
	var cap: int = roles.cap(CrewBenefits.MELTDOWN_STAT)
	if cap < 1 or SpawnLoader.meltdown_seconds_cap() != cap:
		return "the cap read is %d, the file's %d" % [SpawnLoader.meltdown_seconds_cap(), cap]
	if SpawnLoader.meltdown_seconds_cap("res://data/crew/none.json") != 0:
		return "a missing roles file gives seconds"
	var over: String = ShipMeltdownLine.text(cap + 1)
	var lobby: CoopLobby = CoopLobby.new()
	if lobby.join("Noa", over) != 0 or not lobby.refusal.contains("extra seconds of meltdown"):
		return "the lobby took %s: \"%s\"" % [over, lobby.refusal]
	if lobby.join("Noa", ShipMeltdownLine.text(cap)) == 0:
		return "the lobby refused a crew at the cap: \"%s\"" % lobby.refusal
	var reasons: Array[String] = []
	if CoopLaunch.new(1, 1, [over] as Array[String]).header(_level(), reasons) != null \
			or not str(reasons).contains("ship 0 was refused") or not str(reasons).contains("extra seconds of meltdown"):
		return "the launch took %s: %s" % [over, reasons]
	return ""


## One room with a reactor of 60 seconds.
static func _level() -> Replay:
	var replay: Replay = Replay.new(5, 1)
	replay.set_box(Vector3i(-20000, -20000, -60000), Vector3i(20000, 20000, 20000))
	replay.reactor = ReactorState.parse_json('{"position": [0, 0, -30], "radius": 2, "hull": 40, "meltdown_seconds": 60}')
	return replay
