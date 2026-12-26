class_name NetOthers
extends RefCounted

## The other players' ships as one player's co-op view draws them (#2306,
## MP-10, MP-2), with each pilot's newest head direction and held map from
## `NetHeads`, all in ship order.
##
## Where a ship is, how it is turned and how fast it goes come from the predicted
## sim, the one the own ship flies in, so a teammate is drawn where the own ship
## bumps into them (#2964, decision record 0021); `OtherShipGlide` smooths what the
## host's answers move. All else of a ship (its hull, whether it is destroyed or
## escaped) comes from the agreed sim (`NetClient.sim`), so no teammate is shown
## lost on a guess. The view gets the copies before the latest tick and after it
## and blends between them, as it does the robots; nothing it holds is the
## simulation's own.
##
## It also keeps what is heard from each agreed tick (`heard_agreed`): what the
## other ships' own bodies did (#2742, `BODY_KINDS`: wall hits, robot shots taken,
## the afterburner, being lost) and what became of anyone's escape pod (#3106,
## `POD_KINDS`). So each is heard once, and never on a prediction's guess that the
## host takes back. The view takes them each frame (`take_heard`).

## Events of a ship's own body that are heard from that ship (#2742).
const BODY_KINDS: Array[SimEvent.Kind] = [SimEvent.Kind.WALL_IMPACT, SimEvent.Kind.SHIP_HIT,
	SimEvent.Kind.AFTERBURNER_STARTED, SimEvent.Kind.AFTERBURNER_STOPPED, SimEvent.Kind.ENERGY_DEPLETED,
	SimEvent.Kind.SHIP_DESTROYED]
## Events of an escape pod, the own ship's too: the pods are drawn from the agreed
## game (`CoopPodView`), so they are heard from it (#3106).
const POD_KINDS: Array[SimEvent.Kind] = [SimEvent.Kind.POD_EJECTED, SimEvent.Kind.POD_TOWED,
	SimEvent.Kind.SHIP_RESTORED]
## Most heard events kept when no view takes them (a server, a test).
const HEARD_LIMIT: int = 64

## Hears the others in `client`'s agreed sim after every tick it steps.
func follow(client: NetClient) -> void:
	client.agreed_tick = _on_agreed


## The ship number of each entry, in the order the arrays below use.
var ships: Array[int] = []

var _previous: Array[ShipState] = []
var _current: Array[ShipState] = []
var _heads: Array[Vector3] = []
var _maps: Array[bool] = []
var _dropped: Array[bool] = []
var _away: Array[bool] = []
## How each ship is drawn, in the order of `ships`; empty before the first tick
## flown ahead, and the level its places are kept in with the walls that is of.
var _glides: Array[OtherShipGlide] = []
var _numbers: Dictionary[String, float] = OtherShipGlide.load_numbers()
var _room: BoxUnion = null
var _room_of: BoxUnion = null
## The events heard from agreed ticks (`heard_agreed`) not yet taken, oldest first.
var _heard: Array[SimEvent] = []


## Copies the other ships of `sim` as they are; the last copies become the
## previous ones. For a game in which no tick has been flown ahead yet. A ship
## that was not there before is copied into both.
func take(sim: Sim, own_ship: int, heads: NetHeads) -> void:
	var others: Array[int] = []
	var copies: Array[ShipState] = []
	for index: int in sim.ships.size():
		if index != own_ship:
			others.append(index)
			copies.append(SessionSnapshots.ship(sim.ships[index]))
	_previous = copies.duplicate() if others != ships else _current
	ships = others
	_current = copies
	_glides.clear()
	_read_heads(sim, heads)


## Before `client` flies a tick ahead: what moved the ships since the last one was
## the host's answer, not flight. Again before the same tick changes nothing.
func before_tick(client: NetClient) -> void:
	var guess: Sim = client.prediction.predicted
	for index: int in _glides.size():
		_glides[index].correct(guess.ships[ships[index]])
	if _glides.is_empty():
		for ship: int in ships:
			_glides.append(OtherShipGlide.new(_numbers))
			_glides[-1].place(guess.ships[ship])


## After that tick was flown: draws the others where it left them.
func after_tick(client: NetClient) -> void:
	var guess: Sim = client.prediction.predicted
	if guess.walls != _room_of:
		_room_of = guess.walls
		_room = OtherShipGlide.room_in(guess.walls, _numbers["wall_margin_m"])
	_previous = _current
	_current = []
	for index: int in ships.size():
		var ship: ShipState = guess.ships[ships[index]]
		var glide: OtherShipGlide = _glides[index]
		glide.advance(ship, _room, guess.ships[client.own_ship].position)
		var copy: ShipState = SessionSnapshots.ship(client.sim.ships[ships[index]])
		copy.position = glide.position
		copy.orientation = glide.orientation
		copy.velocity = ship.velocity
		_current.append(copy)
		_previous[index].velocity = glide.velocity_before
	_read_heads(client.sim, client.heads)


func _read_heads(sim: Sim, heads: NetHeads) -> void:
	_heads.clear()
	_maps.clear()
	_dropped.clear()
	_away.clear()
	for ship: int in ships:
		_heads.append(heads.direction(ship))
		_maps.append(heads.map_held(ship))
		_dropped.append(heads.silent(ship, sim.tick))
		_away.append(heads.away(ship))


## The other ships after the tick before the latest one. A new array of
## copies: changing it leaves the simulation as it was.
func previous() -> Array[ShipState]:
	return _previous.duplicate()


## The other ships after the latest tick, like `previous()`.
func current() -> Array[ShipState]:
	return _current.duplicate()


## Where each pilot looks, in its ship's frame, in the order of `ships`.
func heads() -> Array[Vector3]:
	return _heads.duplicate()


## Whether each pilot holds the map up, in the order of `ships`.
func maps() -> Array[bool]:
	return _maps.duplicate()


## Whether each pilot has dropped out of the game (#2393), in the order of `ships`.
func dropped() -> Array[bool]:
	return _dropped.duplicate()


func _on_agreed(client: NetClient) -> void:
	hear(client.sim.last_events, client.own_ship)


## Whether the pilot of `own_ship` hears `event` from the agreed game and not from
## the ship flown ahead.
static func heard_agreed(event: SimEvent, own_ship: int) -> bool:
	return POD_KINDS.has(event.kind) or (event.ship != own_ship and BODY_KINDS.has(event.kind))


## Keeps the events in `events` (one agreed tick's) that the pilot of `own_ship`
## hears from the agreed game. The sim makes new events each tick, so these are never changed after.
func hear(events: Array[SimEvent], own_ship: int) -> void:
	for event: SimEvent in events:
		if event.ship >= 0 and heard_agreed(event, own_ship):
			_heard.append(event)
	if _heard.size() > HEARD_LIMIT:
		_heard = _heard.slice(_heard.size() - HEARD_LIMIT)


## The events heard from the agreed game since the last call, oldest first; the
## list starts empty again.
func take_heard() -> Array[SimEvent]:
	var heard: Array[SimEvent] = _heard
	_heard = []
	return heard


## Whether each pilot has the headset off (#2394), in the order of `ships`.
func away() -> Array[bool]:
	return _away.duplicate()
