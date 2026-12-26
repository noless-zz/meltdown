class_name SimSnapshot
extends RefCounted

## The whole state of a `Sim` at one tick, kept apart from the live sim and put
## back on it later: the groundwork for rollback and client prediction (#2290,
## MP-6). Restoring and stepping the same inputs again gives the same hash, so
## a client can go back to the last tick the host agreed and replay (ARC-2).
##
## It copies every script variable of the sim and of every object reachable
## from it, keeping shared references shared (a projectile and the robot that
## fired it stay linked in the copy). New state added to the core is copied
## without a change here; `test_sim_snapshot.gd` checks that restoring brings
## back every part of `SimHash`.
##
## Some objects are read-only for the whole run and are shared, not copied,
## such as the run's rules and the robot and weapon definitions. `SimCopyPlan`
## lists their classes and sorts each script's fields once (#2934).
##
## No nodes, clock or randomness (ARC-1): this lives in `net/` and only reads
## and writes `RefCounted` data.

## Sim properties that are views onto `rules` or the reset poses, not state of
## their own; the backing values travel with `rules` and `_reset`.
const _DERIVED: Array[String] = ["walls", "bounds", "lips", "salvage_rules", "look_aim",
	"aim_assist", "start_positions", "start_orientations"]

## The tick the snapshot was taken at.
var tick: int = -1
## Each kept property of the sim, by name, as copied.
var _values: Dictionary[StringName, Variant] = {}


## The state of `sim` now.
static func take(sim: Sim) -> SimSnapshot:
	var snapshot: SimSnapshot = SimSnapshot.new()
	snapshot.tick = sim.tick
	var copied: Dictionary = {sim: sim}
	var plan: SimCopyPlan = SimCopyPlan.of(sim)
	for property: StringName in plan.plain:
		snapshot._values[property] = sim.get(property)
	for property: StringName in plan.flat + plan.deep:
		snapshot._values[property] = _copy(sim.get(property), copied)
	return snapshot


## Puts this state back on `sim`. The snapshot is copied again, so it can be
## restored more than once.
func restore(sim: Sim) -> void:
	var copied: Dictionary = {sim: sim}
	for property: StringName in _values:
		sim.set(property, _copy(_values[property], copied))


## Makes `into` a copy of `from` as it stands now, in one pass: what client
## prediction flies again from after the host's inputs moved the agreed sim on (#2291).
static func copy(from: Sim, into: Sim) -> void:
	_copy_fields(from, into, SimCopyPlan.of(from), {from: into})


## Gives `into` the state of `from` without copying it (#3104). The two then share
## every object, so `from` must be made a copy of something before it is stepped again.
static func hand_over(from: Sim, into: Sim) -> void:
	var plan: SimCopyPlan = SimCopyPlan.of(from)
	for property: StringName in plan.plain + plan.flat + plan.deep:
		into.set(property, from.get(property))


static func _copy_fields(from: Object, into: Object, plan: SimCopyPlan, copied: Dictionary) -> void:
	for property: StringName in plan.plain:
		into.set(property, from.get(property))
	for property: StringName in plan.flat:
		into.set(property, from.get(property).duplicate(false))
	for property: StringName in plan.deep:
		into.set(property, _copy(from.get(property), copied))


## A deep copy of `value`. `copied` maps each object already copied to its
## copy, so two references to one object stay one object.
static func _copy(value: Variant, copied: Dictionary) -> Variant:
	match typeof(value):
		TYPE_OBJECT:
			return _copy_object(value as Object, copied)
		TYPE_ARRAY:
			var source: Array = value
			var array: Array = source.duplicate(false)
			for i: int in array.size():
				array[i] = _copy(source[i], copied)
			return array
		TYPE_DICTIONARY:
			var source: Dictionary = value
			var dictionary: Dictionary = source.duplicate(false)
			dictionary.clear()
			for key: Variant in source:
				dictionary[_copy(key, copied)] = _copy(source[key], copied)
			return dictionary
		_:
			# Every other Variant is a value (vectors, bases, strings, packed
			# arrays copy on write), so the copy cannot reach the original.
			return value


static func _copy_object(source: Object, copied: Dictionary) -> Object:
	if source == null:
		return null
	var known: Object = copied.get(source)
	if known != null:
		return known
	var plan: SimCopyPlan = SimCopyPlan.of(source)
	if plan == null or plan.shared:
		return source
	var copy: Object = _new_like(source)
	copied[source] = copy
	_copy_fields(source, copy, plan, copied)
	return copy


## A new object of `source`'s class. `RobotState` is the one state class whose
## constructor needs an argument: its definition, which is shared.
static func _new_like(source: Object) -> Object:
	if source is RobotState:
		return RobotState.new((source as RobotState).def)
	var script: Script = source.get_script()
	return script.new()
