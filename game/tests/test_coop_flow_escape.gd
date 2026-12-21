extends RefCounted

## The co-op escape flow for #2741 (RUN-3, MP-1, MP-2): a host and a joiner
## over 127.0.0.1, each with its own `HostedCoop`, fly a room whose exit iris
## is 3 m behind the host's start; the joiner starts `CoopStart.SPACING` to
## its right, as co-op starts it. The host shoots the reactor, so the meltdown
## runs, and the joiner flies to the middle of the iris. It must escape on the
## host's agreed game and on its own, with no state hash differing. Before
## #2741 its exit sat behind its own start, 2.9 m from where it stops.

const SEED: int = 2741
const DEFAULT_SHIP: String = "res://data/ships/default_ship.json"
const WEAPON_DIR: String = "res://data/weapons/"
const ROOM_MIN_MM: Vector3i = Vector3i(-10000, -10000, -100000)
const ROOM_MAX_MM: Vector3i = Vector3i(10000, 10000, 3000)
## Where the joiner stops: 1.5 m in front of the iris at (0, 0, 3), clear of
## the wall, and 2.9 m from where its exit sat before #2741.
const IRIS_FRONT: Vector3 = Vector3(0, 0, 1.5)
## A reactor 15 m ahead of the host's guns that one shot destroys.
const REACTOR_JSON: String = '{"position": [0, 0, -15], "radius": 2, "hull": 1,' \
	+ ' "meltdown_seconds": 60, "exit_radius": 2}'
const MOST_TICKS: int = 1500
const CONNECT_TRIES: int = 3000


## Flies one ship towards `target` from its own predicted copy, braking as it
## nears; the ship never turns, so its local axes are the world's.
class Steer extends ShipInputSource:
	var target: Vector3 = Vector3.ZERO
	var ship_of: Callable = Callable()

	func next_input(_tick: int) -> ShipInput:
		var ship: ShipState = ship_of.call() as ShipState if ship_of.is_valid() else null
		if ship == null:
			return ShipInput.new()
		var push: Vector3 = (target - ship.position) * 0.6 - ship.velocity * 1.2
		if push.length() > 1.0:
			push = push.normalized()
		return ShipInput.new(Vector3i((push * 1000.0).round()))


## Fires the primary guns while `firing` is true, and flies nowhere.
class Gunner extends ShipInputSource:
	var firing: bool = true

	func next_input(_tick: int) -> ShipInput:
		return ShipInput.new(Vector3i.ZERO, Vector3i.ZERO, false, false, firing)


static func _header() -> Replay:
	var header: Replay = Replay.new(SEED, 2)
	header.set_box(ROOM_MIN_MM, ROOM_MAX_MM)
	header.set_start_pose(0, Vector3.ZERO, Vector3(0, 0, -1))
	header.set_start_pose(1, Vector3(CoopStart.offset(1), 0, 0), Vector3(0, 0, -1))
	header.reactor = ReactorState.parse_json(REACTOR_JSON)
	var loadout: ShipLoadout = ShipTuning.parse_json(FileAccess.get_file_as_string(DEFAULT_SHIP)).loadout
	var texts: Dictionary = {}
	for id: String in loadout.weapon_ids():
		texts[id] = FileAccess.get_file_as_string(WEAPON_DIR + id + ".json")
	loadout.resolve(texts)
	header.loadout = loadout
	return header


func test_a_joiner_escapes_at_the_middle_of_the_iris_on_both_games() -> String:
	var host: HostedCoop = HostedCoop.new()
	var joiner: HostedCoop = HostedCoop.new()
	var problem: String = _escape(host, joiner)
	joiner.stop()
	host.stop()
	return problem


func _escape(host: HostedCoop, joiner: HostedCoop) -> String:
	var header: Replay = _header()
	if header.reactor == null or header.reactor.error != "":
		return "the test's reactor was refused"
	var gunner: Gunner = Gunner.new()
	var steer: Steer = Steer.new()
	steer.target = IRIS_FRONT
	var problem: String = host.open(header, gunner, "127.0.0.1")
	if problem != "":
		return "the host could not open: %s" % problem
	problem = joiner.join(_header(), steer, "127.0.0.1", host.port())
	if problem != "":
		return "the joiner could not join: %s" % problem
	steer.ship_of = func() -> ShipState:
		var own: int = joiner.client.own_ship
		return joiner.sim().ships[own] if own >= 0 else null
	for tries: int in CONNECT_TRIES:
		host.tick()
		joiner.tick()
		if not host.waiting() and not joiner.waiting():
			break
		OS.delay_msec(1)
	if host.waiting() or joiner.waiting():
		return "the game never started: %s %s" % [host.problems(), joiner.problems()]
	var ship: int = joiner.client.own_ship
	for tick: int in MOST_TICKS:
		host.tick()
		joiner.tick()
		if host.client.sim.reactor.destroyed:
			gunner.firing = false
		if host.client.sim.ships[ship].escaped and joiner.client.sim.ships[ship].escaped:
			break
		OS.delay_msec(1)
	if not host.client.sim.reactor.destroyed:
		return "the host's shots never destroyed the reactor"
	var at: Vector3 = joiner.client.sim.ships[ship].position
	for side: Array in [["host", host.client], ["joiner", joiner.client]]:
		var client: NetClient = side[1]
		if not client.sim.ships[ship].escaped:
			return "on the %s's game the joiner, %.2f m from the middle of the iris, did not escape" % [
				side[0], at.distance_to(Vector3(0, 0, 3))]
		if not client.desyncs.is_empty():
			return "on the %s's game %d state hashes differed, first %s" % [side[0],
				client.desyncs.size(), client.desyncs[0]]
	if joiner.client.hash_checks == 0:
		return "no state hash was compared"
	return ""
