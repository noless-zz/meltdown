extends RefCounted

## The co-op flow checker (#2697, MP-1, MP-2, MP-8): a host and a joiner run
## in this process over 127.0.0.1 the way two headsets would. Two Co-op
## stations host, join, ready and launch (`AcceptanceCoopRunPair`); each side
## then flies through its own `LocalSession`, the object the scene draws and
## feels, with a scripted pilot (`FlowInput`). Both pilots ram ahead at full
## thrust until they hit something.
##
## Each side is judged on what its own session reports: its own wall hits
## must show up, each event must be felt by exactly its own pilot
## (`CoopFeelCheck`), and the joiner's state hashes must match the host's.
## Checks that fail because of an open bug are marked in `CoopFlowKnown`.

const RUN_SEED: int = 2697
const FORWARD_Q: Vector3i = Vector3i(0, 0, -1000)
## Session advances before the flow gives up looking for wall hits: 20 s.
const MOST_TICKS: int = 1200
## Advances flown after both sides have seen their own wall hit, so the
## agreed game catches up and the hashes are compared.
const SETTLE_TICKS: int = 120


func test_each_pilot_feels_only_their_own_ship_when_both_ram_a_wall() -> String:
	var pair: AcceptanceCoopRunPair = AcceptanceCoopRunPair.new()
	var host_pilot: FlowInput = FlowInput.new()
	var bot_pilot: FlowInput = FlowInput.new()
	pair.host_input = host_pilot
	pair.bot_input = bot_pilot
	var problem: String = pair.start(RUN_SEED)
	var results: Dictionary = {}
	if problem == "":
		host_pilot.input = ShipInput.new(FORWARD_Q)
		bot_pilot.input = ShipInput.new(FORWARD_Q)
		problem = _ram(pair, results)
	pair.stop()
	if problem != "":
		return problem
	return CoopFlowKnown.verdicts(results)


func test_every_ships_exit_on_both_games_is_the_hosts_iris() -> String:
	var pair: AcceptanceCoopRunPair = AcceptanceCoopRunPair.new()
	var problem: String = pair.start(RUN_SEED)
	if problem == "":
		problem = _one_exit(pair)
	pair.stop()
	return problem


## #2741: every ship's exit, on the host's agreed game and on the joiner's, is
## the host's (ship 0's) iris, the one the level draws.
func _one_exit(pair: AcceptanceCoopRunPair) -> String:
	var host_sim: Sim = pair.host.coop.client.sim
	var bot_sim: Sim = pair.bot.coop.client.sim
	var joiner: int = pair.bot.coop.client.own_ship
	if joiner <= 0:
		return "the joiner flies ship %d" % joiner
	var iris: Vector3 = host_sim.exit_point(0)
	for found: Array in [["the host's game, ship %d" % joiner, host_sim.exit_point(joiner)],
			["the joiner's game, its own ship", bot_sim.exit_point(joiner)],
			["the joiner's game, ship 0", bot_sim.exit_point(0)]]:
		var at: Vector3 = found[1]
		if not at.is_equal_approx(iris):
			return "%s exits at %s, %.2f m from the host's iris at %s" % [found[0], at,
				at.distance_to(iris), iris]
	return ""


## Flies both sessions until each has reported its own wall hit and the game
## has settled, then judges both sides into `results`. Returns "" or why the
## flow itself could not run.
func _ram(pair: AcceptanceCoopRunPair, results: Dictionary) -> String:
	var sides: Array[FlowSide] = [FlowSide.new("host", pair.host_session, pair.host.coop),
		FlowSide.new("joiner", pair.bot_session, pair.bot.coop)]
	var settle_left: int = SETTLE_TICKS
	for advance: int in MOST_TICKS:
		for side: FlowSide in sides:
			side.advance()
		if sides.all(func(side: FlowSide) -> bool: return side.own_walls > 0):
			settle_left -= 1
			if settle_left <= 0:
				break
		OS.delay_msec(1)
	for side: FlowSide in sides:
		if side.ticks == 0:
			return "the %s's session never flew a tick: %s" % [side.label, side.coop.problems()]
		side.judge(results)
	return ""


## One side of the flow: its session, its hosted game and what its session
## reported.
class FlowSide extends RefCounted:
	var label: String = ""
	var session: LocalSession = null
	var coop: HostedCoop = null
	var events: Array[SimEvent] = []
	## Ticks its session flew.
	var ticks: int = 0
	## The side's own wall hits its session reported, and the fastest.
	var own_walls: int = 0
	var fastest_wall: float = 0.0

	func _init(p_name: String, p_session: LocalSession, p_coop: HostedCoop) -> void:
		label = p_name
		session = p_session
		coop = p_coop

	func advance() -> void:
		ticks += session.advance(ShipState.TICK_DT)
		for event: SimEvent in session.frame_events():
			events.append(event)
			if event.kind == SimEvent.Kind.WALL_IMPACT and event.ship == session.own_ship:
				own_walls += 1
				fastest_wall = maxf(fastest_wall, event.magnitude)

	func judge(results: Dictionary) -> void:
		results["flow.%s.own_wall_seen" % label] = "" if own_walls > 0 else \
			"ship %d's session reported no wall hit of its own in %d ticks" % [
				session.own_ship, ticks]
		var agreed: Sim = coop.client.sim
		var own: ShipState = agreed.ships[session.own_ship]
		var damaged: bool = own.shield < own.max_shield or own.hull < own.max_hull
		results["flow.%s.own_wall_damage" % label] = "" if fastest_wall < own.wall_damage_min_speed \
			or damaged else "ship %d hit a wall at %.1f m/s and the agreed game shows no damage" % [
				session.own_ship, fastest_wall]
		var verdict: Dictionary = CoopFeelCheck.judge(events, session.own_ship, session.current_ship())
		results["feel.%s.own_missed" % label] = verdict["missed"]
		results["feel.%s.other_felt" % label] = verdict["foreign"]
		results["sync.%s.hashes" % label] = "" if coop.client.hash_checks > 0 else \
			"no state hash was compared with the host's"
		results["sync.%s.desyncs" % label] = "" if coop.client.desyncs.is_empty() else \
			"%d state hashes differed from the host's, first %s" % [coop.client.desyncs.size(),
				coop.client.desyncs[0]]
