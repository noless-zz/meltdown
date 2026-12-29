class_name NetLockstep
extends RefCounted

## A client's copy of the agreed game: a `Sim` stepped only with the inputs the
## host says it applied, never a tick ahead of them (MP-2). Each state hash the
## host sends is compared with this sim's at the same tick (#2286), and after a
## rejoin or a difference the sim is replaced by the agreed state the host sends
## (#2303, #2931).

## The agreed sim. It trails the host by the round trip.
var sim: Sim
## This sim's state hashes against the host's.
var hashes: NetHashCheck = NetHashCheck.new()
## The inputs of the last tick `sim` stepped, for the prediction's guesses.
var last_applied: Array[ShipInput] = []
## Called with no arguments after each tick `sim` steps.
var after_step: Callable = Callable()

## Per tick message since `take_waits`: its tick, and how many ticks the newest input
## of this player waited then.
var _waits: Array[Vector2i] = []
## Inputs per tick as relayed by the host, and the ships it lost (#2303).
var _relayed: NetInputTable = null


## `client_sim` must be built exactly as the host's (seed, ship count, loadout,
## robots), or the first hash check reports a desync.
func _init(client_sim: Sim) -> void:
	sim = client_sim
	_relayed = NetInputTable.new(client_sim.ships.size() if client_sim != null else 0)


## Keeps every ship's applied input for a tick from the host's tick message
## (#2350). Returns why it could not, or "".
func store_tick(message: Dictionary) -> String:
	var tick: int = message["tick"]
	var inputs: Array[ShipInput] = message["inputs"]
	if tick < sim.tick or inputs.size() != sim.ships.size():
		return "host relayed %d ships for tick %d while this client is at %d with %d ships" \
				% [inputs.size(), tick, sim.tick, sim.ships.size()]
	for ship: int in inputs.size():
		_relayed.put(tick, ship, inputs[ship])
	return ""


## The host says this player's newest input waited `ticks` when it stepped `tick` (#3162).
func hear_wait(tick: int, ticks: int) -> void:
	_waits.append(Vector2i(tick, ticks))
	if _waits.size() > NetHost.MAX_INPUT_LEAD:
		_waits.pop_front()  # Nobody takes them, as in a client without a `LeadKeeper`.


## What `hear_wait` was told since the last call, oldest first.
func take_waits() -> Array[Vector2i]:
	var waits: Array[Vector2i] = _waits
	_waits = []
	return waits


## The host lost `ship` at `tick`: its hull goes to zero before that tick steps.
func lose(tick: int, ship: int) -> void:
	_relayed.lose(tick, ship)


## Steps every tick whose relayed inputs are complete. Returns how many.
func step_ready() -> int:
	var stepped: int = 0
	while _relayed.is_complete(sim.tick):
		var inputs: Array[ShipInput] = _relayed.take(sim.tick)
		for ship: int in _relayed.take_losses(sim.tick):
			NetSlots.lose_ship(sim, ship)
		sim.step(inputs)
		last_applied = inputs
		if after_step.is_valid():
			after_step.call()
		stepped += 1
		if sim.tick % NetHost.HASH_INTERVAL == 0:
			hashes.own(sim.tick, sim.state_hash())
	return stepped


## Replaces the sim's state with the host's agreed `state` for `tick`; from
## then on everything before it is the host's. Returns why it could not, or "".
func take_state(tick: int, state: PackedByteArray) -> String:
	var problem: String = SimWire.decode(state, sim)
	if not problem.is_empty() or sim.tick != tick:
		return "the host's state for tick %d could not be read: %s" % [tick, problem]
	hashes.clear_waiting()
	_relayed.forget_before(tick)
	return ""
