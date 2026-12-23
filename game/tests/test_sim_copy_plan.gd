extends RefCounted

## What a copy of a sim shares with the original (#2934, MP-6, ARC-2):
## `SimCopyPlan` hands read-only objects on and copies the rest. The level is a
## co-op one in its meltdown, with every kind of state object in it.

const LEVEL_SEED: int = 7
const PLAYERS: int = 2


## A class whose fields' types say little about what they hold.
class Loose:
	extends RefCounted
	var anything: Variant = null
	var list: Array = []
	var lookup: Dictionary = {}
	var numbers: Array[int] = []
	var nested: Array[Array] = []
	var weapon: WeaponDef = null
	var robot: RobotState = null


func _sim() -> Sim:
	var problem: Array[String] = []
	var sim: Sim = ServerMain.header_for(LEVEL_SEED, PLAYERS, problem, RunLevelRules.load_files()).run()
	sim.set_crew_bonus(CrewBonus.of(1, 30))
	_fly(sim, 30)
	sim.reactor.apply_damage(sim.reactor.hull)
	sim.reactor.meltdown_ticks_left = 3600
	# The ships leave the start, or they would escape on the spot.
	for ship: ShipState in sim.ships:
		ship.position += (sim.reactor.position() - ship.position) * 0.5
	var roll: WeaponRoll = WeaponRoll.new()
	roll.keys.append("damage")
	roll.amounts.append(1.2)
	var item: SalvageItem = SalvageItem.new("pulse", sim.reactor.position())
	item.roll = roll
	sim.salvage.append(item)
	sim.ships[0].weapons.primary_rolls[0] = roll
	sim.flares.append(Flare.new(Vector3.ONE, 600, 0))
	sim.pods.pods.append(EscapePod.new(1, sim.reactor.position()))
	sim.components.append(ComponentItem.new("alloy", 1, sim.reactor.position()))
	_fly(sim, 2)
	sim.projectiles.append(Projectile.new(sim.ships[0].position, Vector3(0.0, 0.0, -1.0)))
	sim.last_events.append(SimEvent.new(SimEvent.Kind.AFTERBURNER_STARTED, 0))
	return sim


func _fly(sim: Sim, ticks: int) -> void:
	for tick: int in ticks:
		var inputs: Array[ShipInput] = []
		for ship: int in sim.ships.size():
			inputs.append(ShipInput.new(Vector3i(0, 0, -400), Vector3i(0, 200, 0), false, false, true))
		sim.step(inputs)


## Every object, array and dictionary reachable from `value`, without going
## inside an object of a shared class.
func _reach(value: Variant, objects: Dictionary[Object, bool], lists: Array) -> void:
	if value is Array:
		lists.append(value)
		for item: Variant in value:
			_reach(item, objects, lists)
	elif value is Dictionary:
		lists.append(value)
		for key: Variant in value:
			_reach(key, objects, lists)
			_reach(value[key], objects, lists)
	elif value is Object and not objects.has(value):
		objects[value] = true
		if _is_read_only(value):
			return
		for property: String in SessionSnapshots.script_variables(value):
			if not (value is Sim and SimSnapshot._DERIVED.has(property)):
				_reach(value.get(property), objects, lists)


## Written out here and not read from the plan, so a class added there by
## mistake fails this test.
func _is_read_only(value: Object) -> bool:
	return value is SimRules or value is BoxUnion or value is RobotDef or value is WeaponDef \
			or value is WeaponRoll or value is ComponentPickup or value is EscapePodRules \
			or value is SimPhaseMarks


func test_a_copy_shares_only_read_only_objects() -> String:
	var sim: Sim = _sim()
	var copy: Sim = Sim.new()
	SimSnapshot.copy(sim, copy)
	if copy.state_hash() != sim.state_hash():
		return "the copy's hash differs"
	var objects: Dictionary[Object, bool] = {}
	var lists: Array = []
	_reach(sim, objects, lists)
	var seen: Dictionary[StringName, bool] = {}
	for object: Object in objects:
		seen[(object.get_script() as Script).get_global_name()] = true
	for name: StringName in [&"Projectile", &"Flare", &"RobotState", &"SalvageItem", &"WeaponRoll",
			&"ComponentItem", &"MinerRescue", &"EscapePod", &"ReactorState", &"MeltdownDebris",
			&"Alarm", &"CrewBonus", &"SecondaryBay", &"SimEvent"]:
		if not seen.has(name):
			return "the level holds no %s, so its copy is not checked" % name
	var copied: Dictionary[Object, bool] = {}
	var copied_lists: Array = []
	_reach(copy, copied, copied_lists)
	if copied.size() != objects.size() or copied_lists.size() != lists.size():
		return "the copy holds %d objects and %d lists, the sim %d and %d" % [
				copied.size(), copied_lists.size(), objects.size(), lists.size()]
	for object: Object in copied:
		if objects.has(object) != _is_read_only(object):
			return "a %s is %s" % [(object.get_script() as Script).get_global_name(),
					"shared with the original" if objects.has(object) else "copied, though read-only"]
	for i: int in lists.size():
		if is_same(lists[i], copied_lists[i]):
			return "list %d, %s, is shared with the original" % [i, str(lists[i]).left(80)]
	return ""


func test_play_never_changes_what_a_copy_shares() -> String:
	var sim: Sim = _sim()
	var before: String = _read_only_text(sim)
	if before.length() < 1000:
		return "only %d characters of read-only state, so nothing is checked" % before.length()
	_fly(sim, 600)
	if _read_only_text(sim) != before:
		return "600 ticks of play changed an object that copies share"
	return ""


func _read_only_text(sim: Sim) -> String:
	return str([_plain(sim.rules), _plain(sim.component_rules), _plain(sim.pods.rules),
			_plain(sim.ships[0].weapons.primary_rolls), _plain(sim.robots[0].def)])


## `value` with every object written out as its fields.
func _plain(value: Variant) -> Variant:
	if value is Array:
		return (value as Array).map(_plain)
	if value is Dictionary:
		return [(value as Dictionary).keys().map(_plain), (value as Dictionary).values().map(_plain)]
	if not value is Object:
		return value
	var fields: Array = []
	for property: String in SessionSnapshots.script_variables(value):
		fields.append([property, _plain((value as Object).get(property))])
	return fields


func test_a_copy_in_the_meltdown_keeps_the_exit_already_found() -> String:
	var sim: Sim = _sim()
	if sim._reset._exits.is_empty():
		return "the sim never looked for its exit, so this proves nothing"
	var copy: Sim = Sim.new()
	SimSnapshot.copy(sim, copy)
	# Another walls object here means the whole mine was copied, and the copy
	# searches for its exit again on its next tick.
	if copy._reset._exits_walls != copy.walls:
		return "the copy's exit belongs to other walls than its own"
	if copy.exit_point(1) != sim.exit_point(1):
		return "the copy's exit is elsewhere"
	return ""


func test_a_field_that_may_hold_state_is_always_walked() -> String:
	var plan: SimCopyPlan = SimCopyPlan.of(Loose.new())
	if plan.shared:
		return "an unknown class is shared"
	if plan.deep != ([&"anything", &"list", &"lookup", &"nested", &"robot"] as Array[StringName]):
		return "walked fields are %s" % str(plan.deep)
	if plan.flat != ([&"numbers"] as Array[StringName]) or plan.plain != ([&"weapon"] as Array[StringName]):
		return "flat %s, plain %s" % [str(plan.flat), str(plan.plain)]
	if SimCopyPlan.of(Loose.new()) != plan:
		return "a second object of the class got a new plan"
	if SimCopyPlan.of(RefCounted.new()) != null:
		return "an object without a script got a plan"
	return ""
