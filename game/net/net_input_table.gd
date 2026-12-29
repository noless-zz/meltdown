class_name NetInputTable
extends RefCounted

## Inputs waiting for their tick, one slot per ship, on the host (as they
## arrive from clients) and on a client (as the host relays them), and the
## ships the host lost before a tick (#2303). Plain data: no nodes or clock
## (ARC-1). Split out of `NetHost` and `NetClient` to keep them small (#2305).

var ship_count: int = 0

## Tick to one input per ship, null until it arrives.
var _ticks: Dictionary[int, Array] = {}
## Per ship the newest tick with an input, -1 for none.
var _newest: Array[int] = []
## Tick to the ships lost just before it.
var _losses: Dictionary[int, Array] = {}


func _init(ships: int) -> void:
	ship_count = ships
	_newest.resize(ships)
	_newest.fill(-1)


## Keeps `input` for `ship` at `tick`; the first one for a slot wins.
func put(tick: int, ship: int, input: ShipInput) -> void:
	if not _ticks.has(tick):
		var slots: Array = []
		slots.resize(ship_count)
		_ticks[tick] = slots
	if _ticks[tick][ship] == null:
		_ticks[tick][ship] = input
		_newest[ship] = maxi(_newest[ship], tick)


## The ships without input for `tick`, in ship order.
func missing(tick: int) -> Array[int]:
	var ships: Array[int] = []
	for ship: int in ship_count:
		if not _ticks.has(tick) or _ticks[tick][ship] == null:
			ships.append(ship)
	return ships


## True when every ship has input for `tick`.
func is_complete(tick: int) -> bool:
	return _ticks.has(tick) and not _ticks[tick].has(null)


## How many ticks the newest input of each ship waits when `tick` is stepped; 0 for
## a ship whose input is only just in time, or missing (#3162).
func waits(tick: int) -> Array[int]:
	var ticks: Array[int] = []
	for newest: int in _newest:
		ticks.append(maxi(newest - tick, 0))
	return ticks


## Removes and returns the inputs for `tick`, an idle input in each empty slot;
## empty when nothing came for it.
func take(tick: int) -> Array[ShipInput]:
	var inputs: Array[ShipInput] = []
	for slot: Variant in _ticks.get(tick, []):
		inputs.append(slot if slot != null else ShipInput.new())
	_ticks.erase(tick)
	return inputs


## Forgets every input `ship` sent ahead, as when its player drops.
func clear_ship(ship: int) -> void:
	for tick: int in _ticks:
		_ticks[tick][ship] = null
	_newest[ship] = -1


## Forgets what the state at `tick` already holds: inputs of the ticks before it,
## and ships lost up to it, since the host loses a ship before it sends either.
func forget_before(tick: int) -> void:
	for known: int in _ticks.keys():
		if known < tick:
			_ticks.erase(known)
	for known: int in _losses.keys():
		if known <= tick:
			_losses.erase(known)


## `ship` is lost just before `tick` is stepped.
func lose(tick: int, ship: int) -> void:
	if not _losses.has(tick):
		_losses[tick] = []
	if not _losses[tick].has(ship):
		_losses[tick].append(ship)


## Removes and returns the ships lost just before `tick`.
func take_losses(tick: int) -> Array[int]:
	var ships: Array[int] = []
	ships.assign(_losses.get(tick, []))
	_losses.erase(tick)
	return ships
