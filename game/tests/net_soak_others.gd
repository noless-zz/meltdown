extends "res://tests/net_soak.gd"

## A soak whose clients each fly through a `LocalSession`, as a headset does, so a
## test sees where the session draws the teammate (#2964, MP-6, MP-10). The ticks,
## links and sockets are those of `net_soak.gd`; it is for two players.
##
## Each tick is watched from outside: `HostedCoop.tick` is where the teammate moves
## by its own motion, and what moved it between two of those was a correction.

const TICK: float = ShipState.TICK_DT
## Two ships whose centres are this near have touched on that tick (metres).
const TOUCH_M: float = 2.05
## The slowest hit that counts as a bump, metres a second.
const BUMP_MPS: float = 2.0


## One client's end: a `HostedCoop` around a client the soak polls, its session,
## and what each of its ticks showed of the other ship.
class WatchingClient:
	extends HostedCoop
	var session: LocalSession = LocalSession.new()
	## Per tick flown, of the teammate: how far a correction had moved it just before,
	## how far it was drawn beyond its own motion, how far from the guess, and how
	## far it was turned beyond its own turning, in degrees.
	var corrected: PackedFloat32Array = []
	var beyond: PackedFloat32Array = []
	var off: PackedFloat32Array = []
	var turned: PackedFloat32Array = []
	## Every place it was drawn at, as `corrected`.
	var drawn: PackedVector3Array = []
	## Per bump over `BUMP_MPS` this pilot was shown: how far away the teammate was drawn.
	var bumps: PackedFloat32Array = []
	## Ticks that took the ship to its place at once, across rock to the open space
	## nearest to its glide, or nearer to a place that touches the own ship (#3131),
	## and so may move it further than a glide does.
	var jumps: Dictionary[int, bool] = {}
	## Ticks that took the ship to its place and its facing at once, or had nothing
	## left to take, and so may turn it further than a glide does.
	var settled: Dictionary[int, bool] = {}
	## The first tick on which a ship shown lost, or its hull, was not the agreed game's; or -1.
	var guessed_lost_at: int = -1
	var _before: Transform3D
	var _after: Transform3D
	var _inner: BoxUnion = null

	func _init(p_client: NetClient) -> void:
		client = p_client
		# As `HostedCoopOpening` does, before the session. The soak's level may watch too.
		var watched_by: Callable = client.agreed_tick
		others.follow(client)
		var heard_by: Callable = client.agreed_tick
		client.agreed_tick = func(stepped: NetClient) -> void:
			if watched_by.is_valid():
				watched_by.call(stepped)
			heard_by.call(stepped)
		session.fly_hosted(self)

	func tick() -> bool:
		if others.ships.is_empty():
			others.take(client.sim, client.own_ship, client.heads)
		_before = _guess()
		return fly_tick()

	## One frame of one tick; false when it could not be flown.
	func fly() -> bool:
		var tick_before: int = client.prediction.local_tick
		var last: Transform3D = _pose(session.current_others())
		session.advance(TICK)
		if client.prediction.local_tick == tick_before:
			return false
		var now: Transform3D = _pose(session.current_others())
		var guess: Transform3D = _guess()
		if tick_before > 0:
			corrected.append(_before.origin.distance_to(_after.origin))
			beyond.append((now.origin - last.origin).distance_to(guess.origin - _before.origin))
			off.append(now.origin.distance_to(guess.origin))
			drawn.append(now.origin)
			if now.origin == guess.origin or _pulled_to_touch(last.origin, guess.origin) or not LineOfSight.clear(_room(), last.origin, now.origin):
				jumps[beyond.size() - 1] = true
			if now.origin == guess.origin and now.basis == guess.basis:
				settled[turned.size()] = true
			# By how much the turn off the guess changed. Comparing the turns made in the
			# tick instead would count the ship's own turning once more while it is off.
			turned.append(rad_to_deg(_angle(now.basis * guess.basis.inverse(),
					last.basis * _before.basis.inverse())))
			_watch_bump(now.origin, guess.origin)
			_watch_lost()
		_after = guess
		return true

	func _room() -> BoxUnion:
		if _inner == null and sim().walls != null:
			_inner = OtherShipGlide.room_in(sim().walls, OtherShipGlide.DEFAULTS["wall_margin_m"])
		return _inner

	func _pulled_to_touch(last: Vector3, guess: Vector3) -> bool:
		var numbers: Dictionary[String, float] = OtherShipGlide.DEFAULTS
		return last.distance_to(_before.origin) > numbers["touch_off_m"] \
				and sim().ships[client.own_ship].position.distance_to(guess) <= numbers["touch_m"]

	func _watch_bump(shown: Vector3, guess: Vector3) -> void:
		if sim().ships[client.own_ship].position.distance_to(guess) > TOUCH_M:
			return
		for event: SimEvent in sim().last_events:
			if event.kind == SimEvent.Kind.WALL_IMPACT and event.ship == client.own_ship \
					and event.magnitude > BUMP_MPS:
				bumps.append(shown.distance_to(session.current_ship().position))
				return

	func _watch_lost() -> void:
		var shown: ShipState = session.current_others()[0]
		var agreed: ShipState = client.sim.ships[1 - client.own_ship]
		if guessed_lost_at < 0 and (shown.hull != agreed.hull or shown.escaped != agreed.escaped):
			guessed_lost_at = client.prediction.local_tick

	func _guess() -> Transform3D:
		var ship: ShipState = sim().ships[1 - client.own_ship]
		return Transform3D(ship.orientation, ship.position)

	func _pose(ships: Array[ShipState]) -> Transform3D:
		return Transform3D(ships[0].orientation, ships[0].position) if not ships.is_empty() else _guess()

	static func _angle(a: Basis, b: Basis) -> float:
		return a.get_rotation_quaternion().angle_to(b.get_rotation_quaternion())


var watching: Array[WatchingClient] = []


func _client(i: int) -> NetClient:
	var client: NetClient = super(i)
	watching.append(WatchingClient.new(client))
	return client


func _fly_tick(i: int) -> bool:
	return watching[i].fly()


## The session holds its `HostedCoop` and the other way round; let go of both.
func stop() -> void:
	super()
	for client: WatchingClient in watching:
		client.session = null
