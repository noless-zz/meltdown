class_name WeaponRoll
extends RefCounted

## The modifiers one dropped primary weapon was rolled with (#1918, SLV-1,
## ARC-4): each changes one number of the weapon its part id names. Drawn by
## `PrimaryRolls.roll` from the run seed and the drop's serial, so every device
## rolls the same (ARC-2). A drop with no modifiers carries no roll at all
## (null), so it hashes and fires exactly as before.
##
## Immutable once drawn: a slot, the hold and a floating part may share one.

## The weapon number each modifier changes, in the order they were drawn: one
## of `PrimaryRolls.FACTOR_KEYS` or `PrimaryRolls.ADD_KEYS`.
var keys: Array[String] = []
## The modifier's amount, by index of `keys`: a factor for a factor key, metres
## added for an added key.
var amounts: Array[float] = []
## The short invented name the view shows for the roll (data, NAM-3): the
## modifiers' tags in draw order, joined by spaces. Never read by the simulation.
var tag: String = ""


func size() -> int:
	return keys.size()


## A copy of `base` with every modifier applied, kept inside the ranges a
## weapon file may use (`WeaponDef.RANGES`); a fire interval stays a whole
## number of ticks. `base` is not changed; null for null.
func apply(base: WeaponDef) -> WeaponDef:
	if base == null:
		return null
	var weapon: WeaponDef = WeaponDef.new()
	for property: Dictionary in base.get_property_list():
		if int(property["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE:
			weapon.set(property["name"], base.get(property["name"]))
	for index: int in keys.size():
		var key: String = keys[index]
		var low: float = WeaponDef.RANGES[key][0]
		var high: float = WeaponDef.RANGES[key][1]
		if PrimaryRolls.ADD_KEYS.has(key):
			weapon.set(key, clampf(float(base.get(key)) + amounts[index], low, high))
		elif WeaponDef.WHOLE_KEYS.has(key):
			weapon.set(key, clampi(roundi(float(base.get(key)) * amounts[index]), int(low), int(high)))
		else:
			weapon.set(key, clampf(float(base.get(key)) * amounts[index], low, high))
	return weapon


## The amount of the modifier on `key`, or `fallback` when the roll has none.
func amount_of(key: String, fallback: float = 1.0) -> float:
	var index: int = keys.find(key)
	return amounts[index] if index >= 0 else fallback


func values_hash() -> int:
	return hash(["roll", keys, amounts])
