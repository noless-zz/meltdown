class_name NetOthers
extends RefCounted

## The other players' ships as one player's co-op view draws them (#2306,
## MP-10, MP-2). After each agreed tick it copies every ship but the player's
## own from the agreed sim (`NetClient.sim`), never the predicted one, whose
## other ships are guesses that jump on every rollback (decision 0016), with
## each pilot's newest head direction and held map from `NetHeads`, all in ship
## order. The others are drawn a round trip late but never wrong. The view gets
## the copies before the latest tick and after it and blends between them, as
## it does the robots; nothing it holds is the simulation's own.
##
## It also keeps what the other ships' own bodies did on each agreed tick
## (#2742, `BODY_KINDS`: wall hits, robot shots taken, the afterburner), for
## their sounds: from the agreed sim too, so a teammate's wall hit is heard
## once and where it was, never a prediction's guess. The view takes them
## each frame (`take_heard`).

## Events of a ship's own body that are heard from that ship (#2742).
const BODY_KINDS: Array[SimEvent.Kind] = [SimEvent.Kind.WALL_IMPACT, SimEvent.Kind.SHIP_HIT,
	SimEvent.Kind.AFTERBURNER_STARTED, SimEvent.Kind.AFTERBURNER_STOPPED, SimEvent.Kind.ENERGY_DEPLETED]
## Most heard events kept when no view takes them (a server, a test).
const HEARD_LIMIT: int = 64

## Copies the others from `client`'s agreed sim after every tick it steps.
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
## The other ships' body events of agreed ticks not yet taken, oldest first.
var _heard: Array[SimEvent] = []


## Copies the other ships of `sim` after a tick; the last copies become the
## previous ones. A ship that was not there before is copied into both.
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
	take(client.sim, client.own_ship, client.heads)
	hear(client.sim.last_events, client.own_ship)


## Keeps the body events in `events` (one agreed tick's) of every ship but
## `own_ship`. The sim makes new events each tick, so these are never changed after.
func hear(events: Array[SimEvent], own_ship: int) -> void:
	for event: SimEvent in events:
		if event.ship != own_ship and event.ship >= 0 and BODY_KINDS.has(event.kind):
			_heard.append(event)
	if _heard.size() > HEARD_LIMIT:
		_heard = _heard.slice(_heard.size() - HEARD_LIMIT)


## The other ships' body events heard since the last call, oldest first; the
## list starts empty again.
func take_heard() -> Array[SimEvent]:
	var heard: Array[SimEvent] = _heard
	_heard = []
	return heard


## Whether each pilot has the headset off (#2394), in the order of `ships`.
func away() -> Array[bool]:
	return _away.duplicate()
