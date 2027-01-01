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
	## As `beyond`, less what a wall's bend of the glide did to it in that tick (#3257):
	## the step the glide itself took. The same number where no wall bends it.
	var stepped: PackedFloat32Array = []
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
		var goal_before: Vector3 = _goal()
		session.advance(TICK)
		if client.prediction.local_tick == tick_before:
			return false
		var now: Transform3D = _pose(session.current_others())
		var guess: Transform3D = _guess()
		if tick_before > 0:
			corrected.append(_before.origin.distance_to(_after.origin))
			beyond.append((now.origin - last.origin).distance_to(guess.origin - _before.origin))
			stepped.append(step_of(now.origin - last.origin, guess.origin - _before.origin,
					bend(_room(), _goal()) - bend(_room(), goal_before)))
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

	## Where the glide would draw the teammate if there were no walls.
	func _goal() -> Vector3:
		if others._glides.is_empty():
			return _guess().origin
		return others._glides[0]._place + others._glides[0]._off_m

	## How far a wall moves a ship that the glide has at `goal`: to the nearest place in
	## `room`. Worked out here and not by `OtherShipGlide`, so a fault there is not excused.
	static func bend(room: BoxUnion, goal: Vector3) -> Vector3:
		var least: Vector3 = Vector3.INF
		if room != null:
			for box: BoxBounds in room.boxes:
				var by: Vector3 = goal.clamp(box.min_corner, box.max_corner) - goal
				if by.length_squared() < least.length_squared():
					least = by
		return least if least.is_finite() else Vector3.ZERO

	## The glide's own step in a tick that moved the drawn ship by `moved` and the ship
	## itself by `flown`, while the wall's bend changed by `bent`. The bend comes off as a
	## vector: as a length added to the limit it would also let a longer step pass.
	static func step_of(moved: Vector3, flown: Vector3, bent: Vector3) -> float:
		return (moved - bent).distance_to(flown)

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
