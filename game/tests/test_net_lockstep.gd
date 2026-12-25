extends RefCounted

## `NetLockstep`: the client's agreed sim, stepped only from the inputs the host
## relayed, its hash checks and taking the host's state after a rejoin.

const SEED: int = 2305


func _tick(tick: int, thrust: float, ships: int = 2) -> Dictionary:
	var inputs: Array[ShipInput] = []
	for ship: int in ships:
		inputs.append(ShipInput.from_floats(Vector3(0.0, 0.0, -thrust), Vector3.ZERO))
	return {"tick": tick, "inputs": inputs}


func test_it_steps_only_ticks_the_host_relayed_in_order() -> String:
	var lockstep: NetLockstep = NetLockstep.new(Sim.new(SEED, 2))
	var steps: Array[int] = []
	lockstep.after_step = func() -> void: steps.append(lockstep.sim.tick)
	var problem: String = lockstep.store_tick(_tick(1, 1.0))
	if not problem.is_empty():
		return "a tick ahead was refused: %s" % problem
	if lockstep.step_ready() != 0:
		return "it stepped tick 1 before tick 0 arrived"
	lockstep.store_tick(_tick(0, 1.0))
	if lockstep.step_ready() != 2 or lockstep.sim.tick != 2 or steps != [1, 2]:
		return "it stepped to %d, after_step saw %s" % [lockstep.sim.tick, steps]
	if lockstep.last_applied.size() != 2:
		return "the last applied inputs were not kept"
	if lockstep.store_tick(_tick(1, 1.0)).is_empty():
		return "a tick already stepped was taken"
	if lockstep.store_tick(_tick(2, 1.0, 3)).is_empty():
		return "a tick with the wrong ship count was taken"
	return ""


func test_its_hashes_match_a_sim_stepped_the_same_way() -> String:
	var lockstep: NetLockstep = NetLockstep.new(Sim.new(SEED, 2))
	var host: Sim = Sim.new(SEED, 2)
	for tick: int in NetHost.HASH_INTERVAL:
		var message: Dictionary = _tick(tick, 0.5)
		lockstep.store_tick(message)
		host.step(message["inputs"])
	lockstep.step_ready()
	lockstep.hashes.host(host.tick, host.state_hash())
	if lockstep.hashes.matched != 1 or lockstep.hashes.first_match != NetHost.HASH_INTERVAL:
		return "%d matched, first at %d, desyncs %s" % [
				lockstep.hashes.matched, lockstep.hashes.first_match, lockstep.hashes.desyncs]
	return ""


func test_a_lost_ship_loses_its_hull_before_its_tick_steps() -> String:
	var lockstep: NetLockstep = NetLockstep.new(Sim.new(SEED, 2))
	lockstep.lose(0, 1)
	lockstep.store_tick(_tick(0, 0.0))
	lockstep.step_ready()
	var host: Sim = Sim.new(SEED, 2)
	NetSlots.lose_ship(host, 1)
	host.step(_tick(0, 0.0)["inputs"])
	if lockstep.sim.state_hash() != host.state_hash():
		return "the lost ship was not taken out as the host takes it out"
	return ""


func test_it_takes_the_host_state_and_forgets_waiting_hashes() -> String:
	var host: Sim = Sim.new(SEED, 2)
	for tick: int in 90:
		host.step(_tick(tick, 1.0)["inputs"])
	var lockstep: NetLockstep = NetLockstep.new(Sim.new(SEED, 2))
	lockstep.hashes.host(60, 12345)
	var problem: String = lockstep.take_state(host.tick, SimWire.encode(host))
	if not problem.is_empty():
		return problem
	if lockstep.sim.tick != 90 or lockstep.sim.state_hash() != host.state_hash():
		return "the state taken is not the host's"
	lockstep.hashes.own(60, 1)
	if not lockstep.hashes.desyncs.is_empty():
		return "a hash from before the state was still waiting"
	if lockstep.take_state(10, SimWire.encode(host)).is_empty():
		return "a state whose tick differs from the one named was taken"
	return ""


## Old inputs are never stepped with, so all that keeping them does is hold
## memory for the rest of the level. Whether they are let go is seen from
## outside: nothing else holds them here (#2990, #3006).
func test_it_lets_go_of_inputs_from_before_the_host_state_and_keeps_later_ones() -> String:
	var host: Sim = Sim.new(SEED, 2)
	for tick: int in 90:
		host.step(_tick(tick, 1.0)["inputs"])
	var lockstep: NetLockstep = NetLockstep.new(Sim.new(SEED, 2))
	var held: Dictionary[int, WeakRef] = {}
	# Tick 0 never comes, so none of these is stepped before the state is taken.
	for tick: int in [1, 89, 90]:
		var message: Dictionary = _tick(tick, 1.0)
		held[tick] = weakref(message["inputs"][0])
		lockstep.store_tick(message)
	if held[1].get_ref() == null or held[89].get_ref() == null:
		return "the inputs were not kept before the state came, so this shows nothing"
	var problem: String = lockstep.take_state(host.tick, SimWire.encode(host))
	if not problem.is_empty():
		return problem
	if held[1].get_ref() != null or held[89].get_ref() != null:
		return "inputs from before the state are still held"
	host.step(_tick(90, 1.0)["inputs"])
	if lockstep.step_ready() != 1 or lockstep.sim.state_hash() != host.state_hash():
		return "the input for the state's own tick was not kept"
	return ""
