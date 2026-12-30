extends RefCounted

## A pilot's own Cargo Riggers widen their own ship's hold in co-op (#3250,
## CRW-1, CRW-3, COOP-5, MP-2, ARC-2), over 127.0.0.1: from the base into the
## game, in what the ship can take aboard, on the run's later levels and after a
## drop. Another pilot's hold stays as it was, and every hash matches.

const STEPS: GDScript = preload("res://tests/coop_rejoin_steps.gd")
const SHIP: String = "res://data/ships/default_ship.json"
const DRONE: String = "res://data/robots/drone.json"
const PLAIN: int = ShipState.HOLD_CAPACITY
const RUN_SEED: int = 3250
const FLOWN_TICKS: int = 130
const MOST_FRAMES: int = 6000
## The two ships start this far apart, so neither can pull the other's parts.
const APART_MM: int = 30000


## A team whose players bring the salvage slots in `slots`.
class SlotTeam extends CoopTeamFlights:
	var slots: Array[int] = []

	func _station(player: int) -> CoopStation:
		var station: CoopStation = CoopStation.new(func() -> String:
			return ReplayShipLines.ship_text(null, ShipLoadout.from_data({"primary": []}), slots[player]))
		station.beacon_address = "127.0.0.1"
		station.beacon_port = 9
		return station


func test_each_base_sends_its_own_crews_slots_under_the_cap() -> String:
	var problem: String = _launch_from_bases(["cargo_rigger", "cargo_rigger", "cargo_rigger", "reactor_hand"],
		["shield_tech"], [PLAIN + 2, PLAIN])
	return problem if problem != "" else _launch_from_bases([], ["cargo_rigger"], [PLAIN, PLAIN + 1])


func test_only_the_pilot_with_riggers_takes_a_second_part() -> String:
	for owner: int in 2:
		var problem: String = _shoot_for_parts(owner)
		if problem != "":
			return "with the slot on ship %d: %s" % [owner, problem]
	return ""


func test_the_slots_hold_on_later_levels_and_after_a_drop() -> String:
	var team: SlotTeam = SlotTeam.new()
	team.slots = [0, 2, 1]
	var offers: Array[CoopRejoin] = []
	var problem: String = team.start(3, RUN_SEED)
	if problem == "":
		problem = _team_holds(team, "level 1")
	if problem == "":
		problem = STEPS.drop(team, 1, offers)
	if problem == "":
		problem = STEPS.rejoin(team, 1, offers[0])
	if problem == "":
		problem = team.fly_in_step(120)
	if problem == "":
		problem = _team_holds(team, "level 1 after a drop")
	if problem == "":
		offers.clear()
		problem = STEPS.drop(team, 1, offers)
	if problem == "":
		problem = team.pick_and_move_on()
	if problem == "":
		problem = team.bring(2)
	if problem == "":
		problem = STEPS.rejoin(team, 1, offers[0])
	if problem == "":
		problem = team.fly_in_step(120)
	if problem == "":
		problem = _team_holds(team, "level 2, joined late")
	team.stop()
	return problem


func _launch_from_bases(host_crew: Array[String], joiner_crew: Array[String], want: Array[int]) -> String:
	var pilots: Array[CoopBasePilot] = [CoopBasePilot.new(2413, [RUN_SEED]), CoopBasePilot.new(12345, [RUN_SEED])]
	var crews: Array[Array] = [host_crew, joiner_crew]
	for player: int in 2:
		for index: int in crews[player].size():
			pilots[player].level_start.run.profile.crew.append(
				{Profile.CREW_ID: "own-%d" % index, Profile.CREW_ROLE: crews[player][index]})
	var problem: String = CoopBasePilot.fly_together(pilots[0], pilots[1], FLOWN_TICKS)
	for pilot: CoopBasePilot in pilots:
		if problem == "":
			problem = _holds_and_hashes(pilot.flight().coop.client, want)
		var team: CrewBonus = pilot.flight().coop.client.sim.crew if problem == "" else null
		if team != null and team.hold_slots != 0:  # The seconds alone are everybody's (#3251).
			problem = "one pilot's slots became everybody's"
	for pilot: CoopBasePilot in pilots:
		pilot.stop()
	return problem


## Two armed ships side by side, each with two drones ahead that leave a part. Both
## shoot theirs and fly to the parts; only ship `owner` has a slot for the second.
static func _shoot_for_parts(owner: int) -> String:
	var tuning: ShipTuning = LocalSession.load_tuning(SHIP)
	var ships: Array[String] = []
	for ship: int in 2:
		ships.append(ReplayShipLines.ship_text(tuning, tuning.loadout, 1 if ship == owner else 0))
	var source: Replay = Replay.new(1, 1)
	source.set_box(Vector3i(-20000, -20000, -60000), Vector3i(60000, 20000, 20000))
	var problems: Array[String] = []
	var header: Replay = CoopLaunch.new(1, 1, ships).header(source, problems)
	if header == null:
		return problems[0]
	header.salvage_rules = SalvageRules.parse_json(FileAccess.get_file_as_string(SpawnLoader.SALVAGE_FILE))
	var drone: RobotDef = RobotDef.parse_json(FileAccess.get_file_as_string(DRONE))
	for ship: int in 2:
		var side: int = ship * APART_MM
		header.set_start_pose(ship, Vector3(side / 1000.0, 0.0, 0.0), Vector3.FORWARD)
		for ahead: int in [-8000, -11000]:
			header.robots.append(RobotSpawn.new(drone, Vector3i(side, 0, ahead), Vector3i(0, 0, 1000), null))
	var firing: FlowInput = FlowInput.new()
	firing.input.fire_primary = true
	var coop: HostedCoop = HostedCoop.new()
	var problem: String = coop.start(header, firing, [firing] as Array[ShipInputSource])
	var sim: Sim = null
	var settled: int = -1
	for frame: int in MOST_FRAMES:
		if problem != "":
			break
		coop.tick()
		sim = coop.client.sim
		if sim.robots.is_empty():
			firing.input = ShipInput.from_floats(Vector3.FORWARD, Vector3.ZERO)  # Both ships fly to where their parts float.
		if settled < 0 and sim.robots.is_empty() and sim.ships[owner].hold.size() == PLAIN + 1:
			settled = sim.tick + 2 * NetHost.HASH_INTERVAL  # Long enough to pull what is still in reach.
		if settled >= 0 and sim.tick >= settled:
			break
		OS.delay_msec(1)
	if problem == "":
		problem = coop.problems()
	if problem == "":
		var held: Array[int] = [sim.ships[0].hold.size(), sim.ships[1].hold.size()]
		if settled < 0 or held[owner] != PLAIN + 1 or held[1 - owner] != PLAIN or sim.salvage.size() != 1:
			problem = "the ships hold %s parts, %d float and %d drones fly" % [held, sim.salvage.size(), sim.robots.size()]
		elif coop.client.hash_checks < 2 or not coop.client.desyncs.is_empty():
			problem = "%d hashes matched, desyncs %s" % [coop.client.hash_checks, coop.client.desyncs]
	coop.stop()
	return problem


static func _team_holds(team: SlotTeam, when: String) -> String:
	var want: Array[int] = []
	want.assign(team.slots.map(func(slots: int) -> int: return PLAIN + slots))
	for flight: CoopFlight in team.flights:
		for sim: Sim in [flight.coop.client.sim, flight.coop.sim()]:
			if _holds(sim) != want:
				return "on %s the holds are %s, not %s" % [when, _holds(sim), want]
	return "" if _holds(team.flights[0].coop.host.sim) == want else "on %s the host's own holds differ" % when


static func _holds_and_hashes(client: NetClient, want: Array[int]) -> String:
	if _holds(client.sim) != want:
		return "the holds are %s, not %s" % [_holds(client.sim), want]
	if client.hash_checks < 1 or not client.desyncs.is_empty():
		return "%d hashes matched, desyncs %s" % [client.hash_checks, client.desyncs]
	return ""


static func _holds(sim: Sim) -> Array[int]:
	var found: Array[int] = []
	for ship: ShipState in sim.ships:
		found.append(ship.hold_capacity)
	return found
