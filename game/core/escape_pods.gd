class_name EscapePods
extends RefCounted

## Co-op escape pods (COOP-3, #2300). With rules set and two ships or more, a
## ship destroyed on this level leaves a pod where it was lost, once per ship
## per level: a ship lost again on the same level (after a repair point brings
## it back, #2301) leaves none. A live teammate whose centre comes within
## `tow_reach` of a floating pod takes it in tow, the lowest index first, and
## the pod then rides `trail` metres behind that ship, closing at `tow_speed`.
## A towing ship that is destroyed or escapes lets go; the pod stays where it
## is until another teammate takes it. Each level is a new `Sim`, so the once
## per level count starts again with it. A one-ship run never gets a pod.
##
## The sim owns one copy, made by `install`, holding the rules and the level's
## state. `step` is called at the end of every tick.

var rules: EscapePodRules = null
## The pods on this level, in the order they were left.
var pods: Array[EscapePod] = []
## Per ship: it has already left its pod on this level.
var ejected: Array[bool] = []


## Gives `sim` its own pod state under `p_rules`, only before its first tick.
## Kept out of `Sim` (no setter there) to hold that file under its size limit.
static func install(sim: Sim, p_rules: EscapePodRules) -> String:
	if sim.tick != 0:
		return "the pod rules are set before the first tick"
	if p_rules == null or p_rules.error != "":
		return "the pod rules are not resolved"
	var own: EscapePods = EscapePods.new()
	own.rules = p_rules
	for ship: ShipState in sim.ships:
		own.ejected.append(false)
	sim.pods = own
	return ""


## Leaves a pod for every ship destroyed this tick that has not left one on
## this level, then moves the tows. `live_before` holds, per ship, whether it
## was live at the start of the tick. Adds POD_EJECTED and POD_TOWED events.
static func step(sim: Sim, live_before: Array[bool]) -> void:
	var state: EscapePods = sim.pods
	if state == null or sim.ships.size() < 2:
		return
	for i: int in sim.ships.size():
		var ship: ShipState = sim.ships[i]
		if not live_before[i] or not ship.is_destroyed() or ship.escaped or state.ejected[i]:
			continue
		state.ejected[i] = true
		state.pods.append(EscapePod.new(i, ship.position))
		sim.last_events.append(SimEvent.new(SimEvent.Kind.POD_EJECTED, i, 0.0, ship.position))
	for pod: EscapePod in state.pods:
		_tow(sim, state.rules, pod)


static func _tow(sim: Sim, rules: EscapePodRules, pod: EscapePod) -> void:
	if pod.towed_by >= 0 and not _can_tow(sim.ships[pod.towed_by]):
		pod.towed_by = -1
	if pod.towed_by < 0:
		pod.towed_by = _taker(sim, pod, rules.tow_reach)
		if pod.towed_by < 0:
			return
		sim.last_events.append(SimEvent.new(SimEvent.Kind.POD_TOWED, pod.towed_by,
			float(pod.owner), pod.position))
	var ship: ShipState = sim.ships[pod.towed_by]
	# Ships face -Z, so +Z of the ship's basis is behind it.
	var target: Vector3 = ship.position + ship.orientation.z.normalized() * rules.trail
	var gap: float = pod.position.distance_to(target)
	var reach: float = rules.tow_speed * ShipState.TICK_DT
	pod.position = target if gap <= reach else pod.position.move_toward(target, reach)


## The lowest-index live teammate whose centre is within `reach` of `pod`, or -1.
static func _taker(sim: Sim, pod: EscapePod, reach: float) -> int:
	for i: int in sim.ships.size():
		if i == pod.owner or not _can_tow(sim.ships[i]):
			continue
		if sim.ships[i].position.distance_to(pod.position) <= reach:
			return i
	return -1


static func _can_tow(ship: ShipState) -> bool:
	return not ship.is_destroyed() and not ship.escaped


## Hash of the pod state, joined to the sim's only while rules are set.
static func state_hash(sim: Sim) -> int:
	var parts: Array[int] = [sim.pods.rules.values_hash()]
	for flag: bool in sim.pods.ejected:
		parts.append(int(flag))
	for pod: EscapePod in sim.pods.pods:
		parts.append(pod.state_hash())
	return hash(parts)
