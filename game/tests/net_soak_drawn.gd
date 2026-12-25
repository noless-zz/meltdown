extends "res://tests/net_soak.gd"

## A soak whose clients each fly through a `LocalSession`, as a headset does, so
## a test sees where the session draws the own ship (#2959, MP-6). The ticks,
## links and sockets are those of `net_soak.gd`; two pilots ram each other.
##
## Each tick is watched from outside: `HostedCoop.tick` is where the ship moves by
## its own motion, and what moved it between two of those was a correction.

const TICK: float = ShipState.TICK_DT


## One client's end: a `HostedCoop` around a client the soak polls, its session,
## and what each of its ticks showed.
class DrawnClient:
	extends HostedCoop
	var session: LocalSession = LocalSession.new()
	## Per tick flown: how far a correction had moved the ship just before it, how
	## far the drawn ship went beyond the ship's own motion, and how far from the
	## simulated place it was drawn.
	var corrected: PackedFloat32Array = []
	var beyond: PackedFloat32Array = []
	var off: PackedFloat32Array = []
	## Every place drawn, and whether the drawn orientation was always the simulated one.
	var drawn: PackedVector3Array = []
	var turned: bool = false
	var _before: Vector3
	var _after: Vector3

	func _init(p_client: NetClient) -> void:
		client = p_client
		session.fly_hosted(self)
		_after = sim().ships[client.sim.ships.size() - 1].position

	func tick() -> bool:
		if others.ships.is_empty():
			others.take(client.sim, client.own_ship, client.heads)
		_before = sim().ships[client.own_ship].position
		return fly_tick()

	## One frame of one tick; false when it could not be flown.
	func fly() -> bool:
		var tick_before: int = client.prediction.local_tick
		var last: Vector3 = session.current_ship().position
		session.advance(TICK)
		if client.prediction.local_tick == tick_before:
			return false
		var ship: ShipState = sim().ships[client.own_ship]
		var now: Vector3 = session.current_ship().position
		if tick_before > 0:
			corrected.append(_before.distance_to(_after))
			beyond.append((now - last).distance_to(ship.position - _before))
			off.append(now.distance_to(ship.position))
			drawn.append(now)
			turned = turned or session.current_ship().orientation != ship.orientation
		_after = ship.position
		return true


## Flies at the other ship of the predicted sim and backs off now and then, at
## other times than its pilot does, so each headset guesses the other wrong.
class RammingPilot:
	extends ShipInputSource
	var sim: Sim = null
	var ship: int = 0

	func _init(p_sim: Sim, p_ship: int) -> void:
		sim = p_sim
		ship = p_ship

	func next_input(tick: int) -> ShipInput:
		var own: ShipState = sim.ships[ship]
		var way: Vector3 = own.orientation.inverse() * (sim.ships[1 - ship].position - own.position)
		var push: float = [1.0, 0.6, -0.5, 0.9][(tick / (37 + 16 * ship)) % 4]
		return ShipInput.new(Vector3i(way.normalized() * push * ShipInput.SCALE), Vector3i(0, 40, 0))


var drawn_clients: Array[DrawnClient] = []
## False flies the same game without sessions, to compare with.
var through_sessions: bool = true
## The one box the ships fly in, or null for open space.
var room: BoxBounds = null


func _client(i: int) -> NetClient:
	var client: NetClient = super(i)
	client.set_input_source(RammingPilot.new(client.prediction.predicted, i))
	if through_sessions:
		drawn_clients.append(DrawnClient.new(client))
	return client


func _sim() -> Sim:
	var sim: Sim = super()
	if room != null:
		sim.set_walls(BoxUnion.new([room] as Array[BoxBounds]))
	return sim


func _fly_tick(i: int) -> bool:
	return drawn_clients[i].fly() if through_sessions else super(i)


## The session holds its `HostedCoop` and the other way round; let go of both.
func stop() -> void:
	super()
	for client: DrawnClient in drawn_clients:
		client.session = null
