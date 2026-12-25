class_name ClientPrediction
extends RefCounted

## A client's own ship flown ahead of the agreed simulation (#2291, MP-6,
## decision record 0016's choice 2). The host stays the only authority (MP-2):
## `NetClient.sim` still steps only from the inputs the host applied, and its
## hashes are what get compared. `predicted` is a second sim the player sees
## their own ship in.
##
## Each sampled input is applied to `predicted` at once, on the tick it was
## sampled for, and sent to the host. Other ships are guessed to keep doing
## what the host last said they did. Whenever the host's inputs move the agreed
## sim on, `predicted` is made a copy of it and the client's own inputs not
## yet agreed are stepped again on top (rollback and replay).
##
## Nothing here reads the clock or nodes (ARC-1): the owner calls
## `NetClient.tick_local` once per 60 Hz tick.

## Ticks the prediction may run past the agreed sim before sampling waits; two
## seconds at most, under `NetHost.MAX_INPUT_LEAD`, and far over a 300 ms
## round trip.
const MAX_AHEAD: int = 60

## The sim with this client's ship flown ahead; read it, never write it.
var predicted: Sim = Sim.new()
## This client's ship, from the host's welcome; -1 until it arrives.
var own_ship: int = -1
## The next tick this client samples input for.
var local_tick: int = 0
## How far the own ship jumped when a replay corrected it, largest so far, in
## metres, and how much its hull changed; and how many replays moved it.
var largest_correction_m: float = 0.0
var largest_hull_correction: float = 0.0
var corrections: int = 0
## The largest distance between the own ship as first predicted for a tick
## and as the host agreed it for that tick, in metres.
var largest_error_m: float = 0.0

## How far corrections moved the own ship since `take_moved` was last called.
var _moved: Vector3 = Vector3.ZERO
## Own inputs not yet agreed, by tick.
var _own_inputs: Dictionary[int, ShipInput] = {}
## Each ship's input as the host last applied it: the guess for other ships.
var _guess: Array[ShipInput] = []
## The own ship's position when each tick was first predicted, by sim tick.
var _first: Dictionary[int, Vector3] = {}


func _init(agreed: Sim) -> void:
	SimSnapshot.copy(agreed, predicted)
	for i: int in agreed.ships.size():
		_guess.append(ShipInput.new())


## Starts again from `agreed`, after the host's state was put in it: a rejoin
## (#2303) or a difference (#2931). Own inputs already sent for ticks after it are
## flown again, because the host will apply them, whatever is sampled now; after a
## rejoin there are none.
func restart(agreed: Sim, ship: int) -> void:
	var flying: bool = own_ship == ship
	var before: Vector3 = predicted.ships[ship].position
	SimSnapshot.copy(agreed, predicted)
	own_ship = ship
	local_tick = maxi(local_tick, agreed.tick)
	for tick: int in _own_inputs.keys():
		if tick < agreed.tick:
			_own_inputs.erase(tick)
	_first.clear()
	_guess.clear()
	for i: int in agreed.ships.size():
		_guess.append(ShipInput.new())
	for tick: int in range(agreed.tick, local_tick):
		_step(_own_inputs[tick])
	# A ship already flown is drawn over the jump; one taken back starts where it is.
	_moved = _moved + predicted.ships[ship].position - before if flying else Vector3.ZERO


## Whether another tick may be sampled with the agreed sim at `agreed_tick`.
func can_sample(agreed_tick: int) -> bool:
	return own_ship >= 0 and local_tick < agreed_tick + MAX_AHEAD


## How far corrections moved the own ship since the last call, metres; for what
## is drawn only (`OwnShipShift`, #2959).
func take_moved() -> Vector3:
	var moved: Vector3 = _moved
	_moved = Vector3.ZERO
	return moved


## Flies `input`, sampled for `local_tick`, at once.
func apply_own(input: ShipInput) -> void:
	_own_inputs[local_tick] = input
	_step(input)
	_first[predicted.tick] = predicted.ships[own_ship].position
	local_tick += 1


## The agreed sim has moved on; `applied` are the inputs of its last tick.
func on_agreed(agreed: Sim, applied: Array[ShipInput]) -> void:
	_guess.assign(applied)
	if _first.has(agreed.tick):
		largest_error_m = maxf(largest_error_m,
				_first[agreed.tick].distance_to(agreed.ships[own_ship].position))
	for tick: int in _first.keys():
		if tick <= agreed.tick:
			_first.erase(tick)
	for tick: int in _own_inputs.keys():
		if tick < agreed.tick:
			_own_inputs.erase(tick)
	var before_tick: int = predicted.tick
	var before: ShipState = predicted.ships[own_ship]
	var before_position: Vector3 = before.position
	var before_hull: float = before.hull
	SimSnapshot.copy(agreed, predicted)
	# The host flew on without this player (#2928): the ticks missed are gone,
	# and the ship is flown again from the agreed one.
	local_tick = maxi(local_tick, agreed.tick)
	for tick: int in range(agreed.tick, local_tick):
		_step(_own_inputs[tick])
	var after: ShipState = predicted.ships[own_ship]
	_moved += after.position - before_position
	if predicted.tick != before_tick:
		return
	var jump: float = before_position.distance_to(after.position)
	var hull_change: float = absf(before_hull - after.hull)
	if jump > 0.0 or hull_change > 0.0:
		corrections += 1
		largest_correction_m = maxf(largest_correction_m, jump)
		largest_hull_correction = maxf(largest_hull_correction, hull_change)


func _step(own: ShipInput) -> void:
	var inputs: Array[ShipInput] = []
	for ship: int in predicted.ships.size():
		inputs.append(own if ship == own_ship else _guess[ship])
	predicted.step(inputs)
