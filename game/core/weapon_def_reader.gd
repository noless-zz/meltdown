class_name WeaponDefReader
extends RefCounted

## Reads the text of a weapon data file into a `WeaponDef` (#2066). Split out
## of `WeaponDef` so that the definition holds the fields, keys and ranges that
## random loot (M4b, LOT-1 to LOT-6) will grow, while the checks that read them
## stay in one place. Moved unchanged: `WeaponDef.parse_json` hands its text
## here, so every caller and every error message is the same as before.


## Parses the text of a weapon data file; see `WeaponDef.parse_json`.
static func parse(text: String) -> WeaponDef:
	var json: JSON = JSON.new()
	if json.parse(text) != OK:
		return _failed("invalid JSON at line %d: %s" % [json.get_error_line(), json.get_error_message()])
	if typeof(json.data) != TYPE_DICTIONARY:
		return _failed("top level must be a JSON object")
	var data: Dictionary = json.data
	for key: Variant in data:
		if typeof(key) != TYPE_STRING or not (WeaponDef.KEYS.has(key) or WeaponDef.OPTIONAL_KEYS.has(key)
				or WeaponDef.FLAG_KEYS.has(key) or WeaponDef.TEXT_KEYS.has(key)
				or WeaponDef.SECONDARY_KEYS.has(key) or key == WeaponDef.SLOT_KIND_KEY
				or key == WeaponDef.FLARE_KEY or key == WeaponDef.SHOT_KEY):
			return _failed("unknown key \"%s\"" % str(key))
	var weapon: WeaponDef = WeaponDef.new()
	for key: String in WeaponDef.FLAG_KEYS:
		if data.has(key):
			if typeof(data[key]) != TYPE_BOOL:
				return _failed("key \"%s\" must be true or false" % key)
			weapon.set(key, data[key])
	for key: String in WeaponDef.TEXT_KEYS:
		if data.has(key):
			if typeof(data[key]) != TYPE_STRING or String(data[key]).strip_edges().is_empty() \
					or String(data[key]).length() > WeaponDef.MAX_NAME_LENGTH:
				return _failed("key \"%s\" must be text of 1 to %d characters" % [key, WeaponDef.MAX_NAME_LENGTH])
			weapon.set(key, String(data[key]).strip_edges())
	for key: String in WeaponDef.KEYS + WeaponDef.OPTIONAL_KEYS:
		if not data.has(key):
			if WeaponDef.OPTIONAL_KEYS.has(key):
				continue
			return _failed("missing key \"%s\"" % key)
		var message: String = _set_number(weapon, key, data[key])
		if message != "":
			return _failed(message)
	if data.has(WeaponDef.SHOT_KEY):
		var shot_problem: String = _set_number(weapon, WeaponDef.SHOT_KEY, data[WeaponDef.SHOT_KEY])
		if shot_problem != "":
			return _failed(shot_problem)
	var problem: String = _read_secondary(weapon, data)
	if problem != "":
		return _failed(problem)
	return weapon


## Reads `slot_kind` and the secondary keys of `data` into `weapon`; returns
## the problem, naming the field, or "".
static func _read_secondary(weapon: WeaponDef, data: Dictionary) -> String:
	var slot_key: String = WeaponDef.SLOT_KIND_KEY
	if data.has(slot_key):
		if typeof(data[slot_key]) != TYPE_STRING or not WeaponDef.SLOT_KINDS.has(data[slot_key]):
			return "key \"%s\" must be one of %s" % [slot_key, WeaponDef.SLOT_KINDS]
		weapon.slot_kind = data[slot_key]
	for key: String in WeaponDef.SECONDARY_KEYS + [WeaponDef.FLARE_KEY]:
		if not data.has(key):
			continue
		if not weapon.is_secondary():
			return "key \"%s\" needs \"%s\": \"%s\"" % [key, slot_key, WeaponDef.SLOT_SECONDARY]
		var message: String = _set_number(weapon, key, data[key])
		if message != "":
			return message
	if weapon.ammo_start > weapon.ammo_max:
		return "key \"ammo_start\" is %d, more than \"ammo_max\" %d" % [weapon.ammo_start, weapon.ammo_max]
	if (weapon.seek_turn_rate > 0.0) != (weapon.seek_cone_degrees > 0.0):
		return "key \"seek_turn_rate\" and key \"seek_cone_degrees\" must both be above 0 or both 0"
	if weapon.is_flare() and (weapon.is_guided() or weapon.blast_radius > 0.0):
		return "key \"%s\": a flare neither seeks nor bursts" % WeaponDef.FLARE_KEY
	return ""


## Checks one number key and sets it on `weapon`; returns the problem or "".
static func _set_number(weapon: WeaponDef, key: String, value: Variant) -> String:
	# JSON numbers arrive as floats. A bool must not pass as 0 or 1.
	if typeof(value) != TYPE_FLOAT and typeof(value) != TYPE_INT:
		return "key \"%s\" must be a number" % key
	var number: float = float(value)
	var low: float = WeaponDef.RANGES[key][0]
	var high: float = WeaponDef.RANGES[key][1]
	if number < low:
		return "key \"%s\" is %s, must be at least %s" % [key, number, low]
	if number > high:
		return "key \"%s\" is %s, must be at most %s" % [key, number, high]
	if WeaponDef.WHOLE_KEYS.has(key):
		if number != floorf(number):
			return "key \"%s\" is %s, must be a whole number" % [key, number]
		weapon.set(key, int(number))
	else:
		weapon.set(key, number)
	return ""


static func _failed(message: String) -> WeaponDef:
	var weapon: WeaponDef = WeaponDef.new()
	weapon.error = message
	return weapon
