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
## A towed pod that comes within `repair_reach` of the level's repair point
## (`RepairPoint`, #2301) brings its pilot's ship back there: at rest, with
## `restore_hull` of its maximum hull, no shield and the fitting it was lost
## with. The pod is gone and the ship's one pod for the level is spent.
##
## The sim owns one copy, made by `install`, holding the rules and the level's
## state. `step` is called at the end of every tick.

var rules: EscapePodRules = null
## The pods on this level, in the order they were left.
var pods: Array[EscapePod] = []
## Per ship: it has already left its pod on this level.
var ejected: Array[bool] = []
## Where towed pods are brought back to life; `Vector3.INF` when the level has none.
var repair_point: Vector3 = Vector3.INF


## Gives `sim` its own pod state under `p_rules` and the level's `p_repair_point`
## (none by default), only before its first tick. Kept out of `Sim` (no setter
## there) to hold that file under its size limit.
static func install(sim: Sim, p_rules: EscapePodRules, p_repair_point: Vector3 = Vector3.INF) -> String:
	if sim.tick != 0:
		return "the pod rules are set before the first tick"
	if p_rules == null or p_rules.error != "":
		return "the pod rules are not resolved"
	var own: EscapePods = EscapePods.new()
	own.rules = p_rules
	own.repair_point = p_repair_point
	for ship: ShipState in sim.ships:
		own.ejected.append(false)
	sim.pods = own
	return ""


## Leaves a pod for every ship destroyed this tick that has not left one on
## this level, moves the tows, then restores the ships whose pods reached the
## repair point. `live_before` holds, per ship, whether it was live at the start
## of the tick. Adds POD_EJECTED, POD_TOWED and SHIP_RESTORED events.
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
	var kept: Array[EscapePod] = []
	for pod: EscapePod in state.pods:
		_tow(sim, state.rules, pod)
		if not _restore(sim, state, pod):
			kept.append(pod)
	state.pods = kept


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


## Brings `pod`'s ship back at the repair point if a teammate towed it within
## reach; true when it did.
static func _restore(sim: Sim, state: EscapePods, pod: EscapePod) -> bool:
	if pod.towed_by < 0 or pod.position.distance_to(state.repair_point) > state.rules.repair_reach:
		return false
	var ship: ShipState = sim.ships[pod.owner]
	ship.hull = ship.max_hull * state.rules.restore_hull
	ship.shield = 0.0
	ship.position = state.repair_point
	ship.velocity = Vector3.ZERO
	sim.last_events.append(SimEvent.new(SimEvent.Kind.SHIP_RESTORED, pod.owner,
		float(pod.towed_by), state.repair_point))
	return true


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
	var parts: Array[int] = [sim.pods.rules.values_hash(), hash(sim.pods.repair_point)]
	for flag: bool in sim.pods.ejected:
		parts.append(int(flag))
	for pod: EscapePod in sim.pods.pods:
		parts.append(pod.state_hash())
	return hash(parts)
