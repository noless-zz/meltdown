extends RefCounted

## A co-op level is won when at least one ship escapes, and rescued miners
## count only if the ship carrying them escapes (#2289, COOP-4, MP-1, MP-2):
## two ships, one destroyed and one escaped, win the level and the run goes on;
## both destroyed lose it; one escaped while the other still flies is not yet
## decided; a miner in the destroyed ship is lost and one in the escaped ship
## is banked into the crew. One ship counts every rescue, as before.

const THREE_LEVELS: String = "{\"first_levels\": 3, \"cap\": 3, \"curve\": \"plus_one\", \"seed_salt\": 2654435769}"
const RUN_SEED: int = 12345
## Five seconds of meltdown, an 8 hull reactor and a 3 m exit.
const REACTOR_JSON: String = '{"position": [0, 0, -60], "radius": 2, "hull": 8,' \
	+ ' "meltdown_seconds": 5, "exit_radius": 3}'
const RESCUE_JSON: String = "{\"rescue_reach\": 4.0, \"hold_seconds\": 0.5}"
const HOLD_TICKS: int = 30
## The same fixed copy of the roles as `test_run_crew_joins.gd`.
const ROLES_TEXT: String = """{"roles": [
	{"id": "surveyor", "name": "Surveyor", "weight": 30, "benefit": {"stat": "map_reveal", "amount": 1}},
	{"id": "shield_tech", "name": "Shield Technician", "weight": 25, "benefit": {"stat": "shield_max", "amount": 5}},
	{"id": "cargo_rigger", "name": "Cargo Rigger", "weight": 25, "benefit": {"stat": "salvage_slots", "amount": 1}},
	{"id": "reactor_hand", "name": "Reactor Hand", "weight": 20, "benefit": {"stat": "meltdown_seconds", "amount": 5}}
], "caps": {"map_reveal": 1, "meltdown_seconds": 20, "salvage_slots": 2, "shield_max": 25}}"""
## Ship 0 starts at the origin, ship 1 ten metres to its side; each has a
## miner on its start.
const SHIP_STARTS: Array[Vector3] = [Vector3(0, 0, 0), Vector3(10, 0, 0)]


## Two ships, a reactor, and a trapped miner where `carriers` ships start, so
## each of those ships rescues one by holding still. The reactor is still alive.
static func _sim(carriers: Array[int] = []) -> Sim:
	var sim: Sim = Sim.new(2289, 2, BoxBounds.new(Vector3(-20, -10, -100), Vector3(20, 10, 2)))
	for ship: int in 2:
		sim.set_start_pose(ship, SHIP_STARTS[ship], Basis.IDENTITY)
	sim.set_reactor(ReactorState.parse_json(REACTOR_JSON))
	var miners: Array[Vector3i] = []
	for ship: int in carriers:
		miners.append(Vector3i(SHIP_STARTS[ship] * float(RobotSpawn.SCALE)))
	if not miners.is_empty():
		sim.set_rescue_rules(MinerRescue.parse_json(RESCUE_JSON), miners)
	return sim


static func _idle(sim: Sim, ticks: int) -> void:
	for tick: int in ticks:
		var inputs: Array[ShipInput] = [ShipInput.new(), ShipInput.new()]
		sim.step(inputs)


## Holds long enough for every miner to be rescued, then kills the reactor.
static func _rescued_then_meltdown(carriers: Array[int]) -> Sim:
	var sim: Sim = _sim(carriers)
	_idle(sim, HOLD_TICKS + 2)
	sim.reactor.apply_damage(8.0)
	return sim


static func _wiring() -> RunWiring:
	var run: RunWiring = RunWiring.new(RUN_SEED, null, func() -> int: return 77, THREE_LEVELS, false)
	run.use_roles(ROLES_TEXT)
	return run


func test_one_destroyed_and_one_escaped_win_the_level_and_the_run_goes_on() -> String:
	var sim: Sim = _rescued_then_meltdown([])
	sim.ships[1].hull = 0.0
	# Ship 0 sits on its start, inside the exit sphere: the next tick it escapes.
	var escaped: bool = false
	for tick: int in 3:
		_idle(sim, 1)
		for event: SimEvent in sim.last_events:
			escaped = escaped or (event.kind == SimEvent.Kind.SHIP_ESCAPED and event.ship == 0)
	if not escaped or not sim.ships[0].escaped:
		return "ship 0 did not escape"
	if sim.outcome() != ExitRule.Outcome.ESCAPED:
		return "outcome %s, expected ESCAPED" % sim.outcome()
	if not RunLevelEnd.ends_level_in(sim, sim.ships[1].hull):
		return "the destroyed player's level did not end once ship 0 escaped"
	var run: RunWiring = _wiring()
	run.after_level(sim.outcome(), sim.ships[1].hull, {}, RunLevelEnd.rescued_in(sim))
	if run.state.level_index != 1 or run.state.lost or run.ended != null:
		return "the run did not go on to level 2: index %d, lost %s" % [run.state.level_index, run.state.lost]
	return ""


func test_both_destroyed_lose_the_level() -> String:
	var sim: Sim = _rescued_then_meltdown([0, 1])
	sim.ships[0].hull = 0.0
	sim.ships[1].hull = 0.0
	if sim.outcome() != ExitRule.Outcome.LOST:
		return "outcome %s, expected LOST" % sim.outcome()
	if RunLevelEnd.rescued_in(sim) != 0:
		return "%d miners counted with both ships destroyed" % RunLevelEnd.rescued_in(sim)
	var run: RunWiring = _wiring()
	run.after_level(sim.outcome(), 0.0, {}, RunLevelEnd.rescued_in(sim))
	if run.ended == null or not run.ended.lost:
		return "the run was not lost"
	if not run.profile.crew.is_empty():
		return "crew joined from a lost level: %s" % [run.profile.crew]
	return ""


func test_only_the_escaped_ships_miners_are_counted_and_banked() -> String:
	var sim: Sim = _rescued_then_meltdown([0, 1])
	if sim.rescue.rescued != 2 or sim.rescue.carried_by(0) != 1 or sim.rescue.carried_by(1) != 1:
		return "rescued %d, carried %s; expected one in each ship" % [sim.rescue.rescued, sim.rescue.carried]
	sim.ships[1].hull = 0.0
	_idle(sim, 2)
	if not sim.ships[0].escaped or sim.outcome() != ExitRule.Outcome.ESCAPED:
		return "ship 0 did not escape"
	if MinerRescue.counted(sim) != 1 or RunLevelEnd.rescued_in(sim) != 1:
		return "counted %d, expected only ship 0's miner" % MinerRescue.counted(sim)
	var run: RunWiring = _wiring()
	run.after_level(sim.outcome(), 0.0, {}, RunLevelEnd.rescued_in(sim))
	if run.profile.crew.size() != 1:
		return "%d crew joined, expected the escaped ship's one miner (%s)" \
				% [run.profile.crew.size(), run.crew_error]
	return ""


func test_one_escaped_while_the_other_flies_is_not_decided() -> String:
	# Ship 1 flies away from its exit before the meltdown; ship 0 holds still
	# on its miner and then escapes.
	var sim: Sim = _sim([0])
	for tick: int in HOLD_TICKS + 30:
		var inputs: Array[ShipInput] = [ShipInput.new(), ShipInput.new(Vector3i(0, 0, -1000))]
		sim.step(inputs)
	sim.reactor.apply_damage(8.0)
	_idle(sim, 2)
	if not sim.ships[0].escaped or sim.ships[1].escaped or sim.ships[1].is_destroyed():
		return "ship 0 escaped %s, ship 1 escaped %s destroyed %s" \
				% [sim.ships[0].escaped, sim.ships[1].escaped, sim.ships[1].is_destroyed()]
	if sim.outcome() != ExitRule.Outcome.RUNNING:
		return "outcome %s while ship 1 still flies" % sim.outcome()
	if RunLevelEnd.ends_level_in(sim, sim.ships[0].hull):
		return "the level ended for the escaped player while ship 1 still flies"
	# Ship 1 is destroyed: now the level is decided, and won.
	sim.ships[1].hull = 0.0
	if sim.outcome() != ExitRule.Outcome.ESCAPED:
		return "outcome %s after ship 1 was destroyed" % sim.outcome()
	return ""


func test_a_destroyed_player_waits_while_a_teammate_flies() -> String:
	var sim: Sim = _sim()
	sim.ships[0].hull = 0.0
	if sim.outcome() != ExitRule.Outcome.RUNNING or RunLevelEnd.ends_level_in(sim, 0.0):
		return "the level ended with ship 1 still flying"
	return ""


func test_a_destroyed_player_does_not_open_the_hub_while_a_teammate_flies() -> String:
	var run: RunWiring = _wiring()
	var level_start: LevelStart = LevelStart.new()
	level_start.run = run
	level_start.source = run.level_source()
	var session: LocalSession = LocalSession.new(RUN_SEED)
	session.sim = _sim()
	session.sim.ships[0].hull = 0.0
	session._take_start_snapshots(session.sim)
	if session.current_ship().hull > 0.0 or not run.active():
		return "the test could not set up a destroyed player on an active run"
	if HubOpening.ends_run(level_start, session):
		return "the run ended for a destroyed player while ship 1 still flies"
	session.sim.ships[1].hull = 0.0
	if not HubOpening.ends_run(level_start, session):
		return "the run did not end once both ships were destroyed"
	return ""


func test_one_ship_counts_every_rescue_and_ends_as_before() -> String:
	var sim: Sim = Sim.new(2289, 1)
	sim.set_rescue_rules(MinerRescue.parse_json(RESCUE_JSON), [Vector3i.ZERO])
	for tick: int in HOLD_TICKS + 2:
		var inputs: Array[ShipInput] = [ShipInput.new()]
		sim.step(inputs)
	if sim.rescue.rescued != 1 or RunLevelEnd.rescued_in(sim) != 1:
		return "one ship: rescued %d, counted %d" % [sim.rescue.rescued, RunLevelEnd.rescued_in(sim)]
	for case: Array in [[ExitRule.Outcome.RUNNING, 40.0, false], [ExitRule.Outcome.RUNNING, 0.0, true],
			[ExitRule.Outcome.ESCAPED, 40.0, true]]:
		sim.ships[0].hull = case[1]
		sim.ships[0].escaped = case[0] == ExitRule.Outcome.ESCAPED
		if RunLevelEnd.ends_level_in(sim, case[1]) != RunLevelEnd.ends_level(case[0], case[1]):
			return "one ship: ends_level_in differs from ends_level for %s" % [case]
		if RunLevelEnd.ends_level_in(sim, case[1]) != case[2]:
			return "one ship: ends_level_in(%s) is not %s" % [case, case[2]]
	return ""


func test_who_carries_joins_the_hash_only_with_two_or_more_ships() -> String:
	var a: Sim = _rescued_then_meltdown([0])
	var b: Sim = _rescued_then_meltdown([0])
	if a.state_hash() != b.state_hash():
		return "the same two-ship run hashed differently"
	var before: int = a.state_hash()
	a.rescue.carried = [0, 1]
	if a.state_hash() == before:
		return "moving a miner to the other ship left the hash as it was"
	return ""
