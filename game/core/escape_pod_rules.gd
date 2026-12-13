class_name EscapePodRules
extends RefCounted

## The numbers of a co-op escape pod and its repair point (COOP-3, ARC-4), read from
## `data/coop/pod.json`. Core opens no files, so the caller hands the text to
## `parse_json` and the rules to `EscapePods.install`.

## Every key of the data file; all are required and no others are allowed.
const KEYS: Array[String] = ["radius", "tow_reach", "tow_speed", "trail", "repair_reach",
	"restore_hull"]
## Upper limits, same order as `KEYS`.
const LIMITS: Array[float] = [5.0, 50.0, 200.0, 30.0, 50.0, 1.0]

## The pod's size, metres, for the view and the tow.
var radius: float = 0.6
## How near a teammate's centre has to come to the pod's to take it in tow, metres.
var tow_reach: float = 6.0
## How fast a towed pod closes on its place behind the towing ship, metres a second.
var tow_speed: float = 18.0
## How far behind the towing ship's centre a towed pod rides, metres.
var trail: float = 3.0
## How near a towed pod has to come to the repair point to be restored, metres (#2301).
var repair_reach: float = 4.0
## The share of its maximum hull a restored ship comes back with, above 0 and at most 1.
var restore_hull: float = 0.5
## Set by `parse_json` when the text was rejected; empty otherwise.
var error: String = ""


## Parses the text of the pod file. A missing, unknown or out-of-range key is
## an error naming the key. On failure the returned rules have `error` set.
static func parse_json(text: String) -> EscapePodRules:
	var json: JSON = JSON.new()
	if json.parse(text) != OK:
		return _rejected("invalid JSON at line %d: %s" % [json.get_error_line(),
			json.get_error_message()])
	if typeof(json.data) != TYPE_DICTIONARY:
		return _rejected("top level must be a JSON object")
	var data: Dictionary = json.data
	for key: Variant in data:
		if typeof(key) != TYPE_STRING or not KEYS.has(key):
			return _rejected("unknown key \"%s\"" % str(key))
	var values: Array[float] = []
	for index: int in KEYS.size():
		var key: String = KEYS[index]
		if not data.has(key):
			return _rejected("missing key \"%s\"" % key)
		var value: Variant = data[key]
		# A bool must not pass as 0 or 1.
		if typeof(value) != TYPE_FLOAT and typeof(value) != TYPE_INT:
			return _rejected("key \"%s\" must be a number" % key)
		if float(value) <= 0.0 or float(value) > LIMITS[index]:
			return _rejected("key \"%s\" is %s, must be above 0 and at most %s" \
				% [key, float(value), LIMITS[index]])
		values.append(float(value))
	var rules: EscapePodRules = EscapePodRules.new()
	rules.radius = values[0]
	rules.tow_reach = values[1]
	rules.tow_speed = values[2]
	rules.trail = values[3]
	rules.repair_reach = values[4]
	rules.restore_hull = values[5]
	return rules


func values_hash() -> int:
	return hash(["pod", radius, tow_reach, tow_speed, trail, repair_reach, restore_hull])


static func _rejected(reason: String) -> EscapePodRules:
	var rules: EscapePodRules = EscapePodRules.new()
	rules.error = reason
	return rules
