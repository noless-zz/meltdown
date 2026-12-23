class_name SimCopyPlan
extends RefCounted

## How `SimSnapshot` copies the objects of one script (#2934, PRF-9). A client
## that flies ahead copies the whole sim on every agreed tick, so what can be
## known once per script is worked out once: which objects are shared, and which
## fields need no look inside.
##
## The fields come from the script's own property list, so new core state still
## travels without a change here. A field whose declared type says nothing about
## what it holds is copied the careful way.

## Classes never changed after a run starts, so a copy may point at the same
## object: the run's rules, walls and definitions, a part's roll, and the
## profiler hook. A field declared as one of them is handed on as it is. Only
## a class whose subclasses are read-only too may be named here.
const _SHARED: Array[StringName] = [&"SimRules", &"BoxUnion", &"RobotDef", &"WeaponDef",
	&"WeaponRoll", &"ComponentPickup", &"EscapePodRules", &"SimPhaseMarks"]

## One plan per script, kept for the whole session.
static var _plans: Dictionary[Script, SimCopyPlan] = {}

## Objects of this script are used as they are, never copied.
var shared: bool = false
## Fields handed on as they are: values, and objects of a shared class. Kept as
## `StringName`, which `get` and `set` need not look up in the name table.
var plain: Array[StringName] = []
## Arrays and dictionaries that hold only such values: a shallow copy will do.
var flat: Array[StringName] = []
## Everything else: may hold state objects, so it is walked.
var deep: Array[StringName] = []


## The plan for `source`'s script; null for an object without one, which is
## the engine's and shared.
static func of(source: Object) -> SimCopyPlan:
	var script: Script = source.get_script() as Script
	if script == null:
		return null
	var plan: SimCopyPlan = _plans.get(script)
	if plan == null:
		plan = SimCopyPlan.new()
		plan._read(source, script)
		_plans[script] = plan
	return plan


func _read(source: Object, script: Script) -> void:
	var base: Script = script
	while base != null:
		shared = shared or _SHARED.has(base.get_global_name())
		base = base.get_base_script()
	if shared:
		return
	for entry: Dictionary in source.get_property_list():
		var property: StringName = entry["name"]
		if int(entry["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE == 0 or _is_view(source, property):
			continue
		_list_for(entry).append(property)


## Properties that only reach into another field that is copied anyway.
static func _is_view(source: Object, property: StringName) -> bool:
	return source is Sim and SimSnapshot._DERIVED.has(String(property)) \
			or source is ShipState and SessionSnapshots.THROUGH_WEAPONS.has(property)


func _list_for(entry: Dictionary) -> Array[StringName]:
	match int(entry["type"]):
		TYPE_OBJECT:
			return plain if _SHARED.has(StringName(entry["class_name"])) else deep
		TYPE_ARRAY, TYPE_DICTIONARY:
			# "int" for an array, "String;int" for a dictionary; empty when untyped.
			for held: String in String(entry["hint_string"]).split(";"):
				if not _is_plain_name(held):
					return deep
			return flat
		TYPE_NIL:
			# Declared `Variant`: it may hold anything.
			return deep
	return plain


## Whether `type` names a value type or a shared class.
static func _is_plain_name(type: String) -> bool:
	if _SHARED.has(StringName(type)):
		return true
	for builtin: int in range(TYPE_BOOL, TYPE_MAX):
		if type_string(builtin) == type:
			return not builtin in [TYPE_OBJECT, TYPE_ARRAY, TYPE_DICTIONARY]
	return false
