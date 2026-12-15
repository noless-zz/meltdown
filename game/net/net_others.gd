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


## Whether each pilot has the headset off (#2394), in the order of `ships`.
func away() -> Array[bool]:
	return _away.duplicate()
