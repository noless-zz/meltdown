class_name SimTick
extends RefCounted

## The order of one simulation tick: what moves, fires, is collected and is
## removed, and in which sequence (MP-2). `Sim.step` checks the inputs and
## brackets this with its stepping flag and tick count.
##
## Kept out of `Sim` (#1995), which had grown past its size limit: `Sim` owns
## the state, its setup and its queries, and this class owns only the sequence,
## so a new step in the tick is added here without growing `Sim`. Stateless: a
## tick's hit events and killers are locals, so nothing here is hashed or
## replayed, and the same state and inputs give the same result (ARC-1, ARC-2).


## Runs one tick of `sim` from `inputs`, one per ship, already checked by
## `Sim.step`. `reset` is the sim's `ShipReset`. Events go to `sim.last_events`.
static func run(sim: Sim, inputs: Array[ShipInput], reset: ShipReset) -> void:
	var hit_events: Array[SimEvent] = []
	# Robot index to the ship whose shot destroyed it, for this tick.
	var killers: Dictionary = {}
	var live_before: Array[bool] = ExitRule.live_ships(sim)
	var asleep: Array[RobotState] = Alarm.sleeping(sim)
	if sim.tick == 0:
		reset.record(sim.ships)
	ExitRule.count_down(sim)
	if sim.debris != null:
		DebrisRouteGuard.advance(sim, sim.last_events)
	Flare.burn(sim)
	# Projectiles already in flight move before any new shot, so a shot
	# spawns where its ship is at the end of the tick it was fired on.
	ProjectileHits.advance(sim, hit_events, killers)
	var shots_before: int = sim.projectiles.size()
	var from: Array[Vector3] = []
	var slot_drops: Array[SalvageItem] = []
	for i: int in sim.ships.size():
		from.append(sim.ships[i].position)
		if sim.ships[i].escaped:
			continue
		# The rest of the input applies even when the meltdown refuses the reset.
		if inputs[i].reset_to_start and reset.apply(sim.ships[i], i, sim.reactor):
			from[i] = sim.ships[i].position
		_fly(sim, i, inputs[i], slot_drops)
	ShipBump.apply(sim, from, sim.last_events)
	var shots: int = sim.projectiles.size() - shots_before
	sim.last_events.append_array(hit_events)
	SalvagePickup.collect(sim, from)
	ComponentPickup.collect(sim, from)
	MinerRescue.step(sim)
	if sim.phase_marks != null:
		sim.phase_marks.begin(SimPhaseMarks.Phase.ROBOTS)
	RobotTick.advance(sim)
	if sim.phase_marks != null:
		sim.phase_marks.end(SimPhaseMarks.Phase.ROBOTS)
	Alarm.step(sim, shots, asleep)
	SalvagePickup.drift(sim, slot_drops)
	ComponentPickup.drop(sim)
	RobotTick.remove_destroyed(sim, killers)
	ExitRule.apply(sim, sim.last_events, live_before)
	EscapePods.step(sim, live_before)


## Moves ship `i` by `input` and applies what it does this tick: afterburner,
## headlight, contact, slotting, gun aim and both triggers.
static func _fly(sim: Sim, i: int, input: ShipInput,
		slot_drops: Array[SalvageItem]) -> void:
	var ship: ShipState = sim.ships[i]
	var was_active: bool = ship.afterburner_active
	var was_locked: bool = ship.afterburner_locked
	ship.step(input.thrust(), input.turn(), input.afterburner)
	if ship.afterburner_active and not was_active:
		sim.last_events.append(SimEvent.new(SimEvent.Kind.AFTERBURNER_STARTED, i))
	elif was_active and not ship.afterburner_active:
		sim.last_events.append(SimEvent.new(SimEvent.Kind.AFTERBURNER_STOPPED, i))
	if ship.afterburner_locked and not was_locked:
		sim.last_events.append(SimEvent.new(SimEvent.Kind.ENERGY_DEPLETED, i))
	HeadlightSwitch.apply(ship, input.headlight_toggle)
	ShipContact.apply(sim, i, sim.last_events)
	PartSlotting.apply(sim, i, input, slot_drops)
	sim.look_aim.turn_gun(ship, input.aim())
	ProjectileHits.fire(sim, i, input.fire_primary)
	SecondaryFire.fire(sim, i, input.fire_secondary, sim.last_events)
