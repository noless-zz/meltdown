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
## what the host last said they did. When the host's inputs move the agreed
## sim on, a copy of it is taken and the client's own inputs not yet agreed are
## stepped again on top (rollback and replay).
##
## That is done in a sim of its own, `REFLY_TICKS` at a time, and `predicted` takes
## the result once it has caught up (#3104, PRF-9). So a tick costs the same however
## far ahead the ship flies. A lead of up to `REFLY_TICKS` is put right at once and
## one of 20 three ticks later. Answers that come meanwhile are left out, because the
## next copy holds them, unless one shows a ship flown wrong (`WRONG_MPS`).
##
## Nothing here reads the clock or nodes (ARC-1): the owner calls
## `NetClient.tick_local` once per 60 Hz tick.

## Ticks the prediction may run past the agreed sim before sampling waits; two
## seconds at most, under `NetHost.MAX_INPUT_LEAD`, and far over a 300 ms
## round trip.
const MAX_AHEAD: int = 60
## The most ticks flown again for one tick of the game (#3104). Fewer are cheaper, but
## a wrong guess is then put right later: a lead of n takes about n / (this - 1) ticks.
const REFLY_TICKS: int = 6
## A ship this much faster or slower than was flown, in metres a second, was guessed
## wrong: it turned, stopped or hit something. Then what is being flown again is
## begun again at once, since the wrong guess is in it.
const WRONG_MPS: float = 1.0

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
## Ticks flown again so far, which is what the look-ahead costs.
var reflown: int = 0

## How far corrections moved the own ship since `take_moved` was last called.
var _moved: Vector3 = Vector3.ZERO
## The agreed game had the own ship destroyed since it was last shown flying.
var _agreed_lost: bool = false
## Own inputs not yet agreed, by tick.
var _own_inputs: Dictionary[int, ShipInput] = {}
## Each ship's input as the host last applied it: the guess for other ships.
var _guess: Array[ShipInput] = []
## The own ship's position when each tick was first predicted, by sim tick.
var _first: Dictionary[int, Vector3] = {}
## The agreed game being flown again up to `local_tick`, while `_reflying`. Otherwise
## it shares its objects with `predicted` and must not be stepped.
var _refly: Sim = Sim.new()
var _reflying: bool = false
## `_refly` was begun again before it had caught up. That is done once, so that it always does.
var _begun_again: bool = false
## How fast each ship was flown at the end of each tick not yet agreed, by sim tick.
var _speeds: Dictionary[int, PackedVector3Array] = {}
## What happened to the own ship on each tick not yet agreed, as last flown, by sim
## tick; no entry where nothing did.
var _own_events: Dictionary[int, Array] = {}
## Ticks that may still be flown again before the next own input.
var _share: int = REFLY_TICKS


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
	_reflying = false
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
		_step(predicted, _own_inputs[tick])
	# A ship already flown is drawn over the jump; one taken back starts where it is.
	_moved = _moved + predicted.ships[ship].position - before if flying else Vector3.ZERO


## Whether another tick may be sampled with the agreed sim at `agreed_tick`.
func can_sample(agreed_tick: int) -> bool:
	return own_ship >= 0 and local_tick < agreed_tick + MAX_AHEAD


## How far corrections moved the own ship since the last call, metres; for what
## is drawn only (`OwnShipShift`, #2959). Infinite once a repair brought the ship back
## (#2301): that is no correction, and nothing glides from the wreck, however near (#3381).
func take_moved() -> Vector3:
	var moved: Vector3 = _moved
	_moved = Vector3.ZERO
	return moved


## What the guess as it stands now holds of the own ship after `tick`, agreed ticks
## left out. It changes as answers come in: an event can move or be gone again.
func own_events_after(tick: int) -> Array[SimEvent]:
	var events: Array[SimEvent] = []
	for flown: int in _own_events:
		if flown > tick:
			events.append_array(_own_events[flown])
	return events


## Flies `input`, sampled for `local_tick`, at once.
func apply_own(input: ShipInput) -> void:
	_share = REFLY_TICKS
	_own_inputs[local_tick] = input
	_step(predicted, input)
	_first[predicted.tick] = predicted.ships[own_ship].position
	local_tick += 1


## The agreed sim has moved on; `applied` are the inputs of its last tick.
func on_agreed(agreed: Sim, applied: Array[ShipInput]) -> void:
	_guess.assign(applied)
	_agreed_lost = _agreed_lost or agreed.ships[own_ship].is_destroyed()
	if _first.has(agreed.tick):
		largest_error_m = maxf(largest_error_m,
				_first[agreed.tick].distance_to(agreed.ships[own_ship].position))
	for tick: int in _first.keys():
		if tick <= agreed.tick:
			_first.erase(tick)
	for tick: int in _own_inputs.keys():
		if tick < agreed.tick:
			_own_inputs.erase(tick)
	# The host flew on without this player (#2928): the ticks missed are gone,
	# and the ship is flown again from the agreed one.
	local_tick = maxi(local_tick, agreed.tick)
	var again: bool = _reflying and not _begun_again and _guessed_wrong(agreed)
	for tick: int in _speeds.keys():
		if tick <= agreed.tick:
			_speeds.erase(tick)
			_own_events.erase(tick)
	if not _reflying or _refly.tick <= agreed.tick or again:
		_begun_again = again
		SimSnapshot.copy(agreed, _refly)
		_reflying = true
	fly_again()


## Flies this tick's share again, if it was not yet, and shows the result once it
## has caught up. `on_agreed` does so too; this is for a tick without an answer.
## Never while an own tick is flown: that would pass for the ships' own motion.
func fly_again() -> void:
	if not _reflying:
		return
	for tick: int in range(_refly.tick, mini(_refly.tick + _share, local_tick)):
		_step(_refly, _own_inputs[tick])
		_share -= 1
		reflown += 1
	if _refly.tick == local_tick:
		_reflying = false
		_take_refly()


## Whether a ship was flown to the agreed tick at another speed than it really had.
func _guessed_wrong(agreed: Sim) -> bool:
	var flown: PackedVector3Array = _speeds.get(agreed.tick, PackedVector3Array())
	for ship: int in flown.size():
		if flown[ship].distance_to(agreed.ships[ship].velocity) > WRONG_MPS:
			return true
	return false


func _take_refly() -> void:
	var before_tick: int = predicted.tick
	var before: ShipState = predicted.ships[own_ship]
	SimSnapshot.hand_over(_refly, predicted)
	var after: ShipState = predicted.ships[own_ship]
	_moved += after.position - before.position
	if not after.is_destroyed():
		# A loss that was only guessed, and was not so, glides like any other wrong guess.
		if _agreed_lost and before.is_destroyed():
			_moved = Vector3.INF
		_agreed_lost = false
	if predicted.tick != before_tick:
		return
	var jump: float = before.position.distance_to(after.position)
	var hull_change: float = absf(before.hull - after.hull)
	if jump > 0.0 or hull_change > 0.0:
		corrections += 1
		largest_correction_m = maxf(largest_correction_m, jump)
		largest_hull_correction = maxf(largest_hull_correction, hull_change)


func _step(sim: Sim, own: ShipInput) -> void:
	var inputs: Array[ShipInput] = []
	for ship: int in sim.ships.size():
		inputs.append(own if ship == own_ship else _guess[ship])
	sim.step(inputs)
	var speeds: PackedVector3Array = []
	for ship: ShipState in sim.ships:
		speeds.append(ship.velocity)
	_speeds[sim.tick] = speeds
	_own_events.erase(sim.tick)
	var own_events: Array[SimEvent] = sim.last_events.filter(_is_own)
	if not own_events.is_empty():
		_own_events[sim.tick] = own_events


func _is_own(event: SimEvent) -> bool:
	return event.ship == own_ship
