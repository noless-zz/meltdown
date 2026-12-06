extends RefCounted

## The rolls table dropped primaries draw their modifiers from (#1918, SLV-1,
## ARC-2, ARC-4): parsing, refusing bad files, the seeded draw and a roll's
## numbers on a weapon.

const ROLLS_FILE: String = "res://data/loot/primary_rolls.json"
const PULSE_CANNON: String = "res://data/weapons/pulse_cannon.json"
const BAD_FILE: String = "user://test_primary_rolls_bad.json"
const SERIALS: int = 60


func _shipped() -> PrimaryRolls:
	return PrimaryRolls.parse_json(FileAccess.get_file_as_string(ROLLS_FILE))


func _describe(roll: WeaponRoll) -> String:
	return "none" if roll == null else "%s %s %s" % [roll.keys, roll.amounts, roll.tag]


func _table(modifiers: Array, counts: Array = [1, 1, 1, 1]) -> String:
	return JSON.stringify({"modifier_counts": counts, "modifiers": modifiers})


func _modifier(key: String = "damage", low: Variant = 1.1, high: Variant = 1.3, weight: Variant = 1,
		tag: Variant = "Heavy") -> Dictionary:
	return {"key": key, "tag": tag, "low": low, "high": high, "weight": weight}


func test_the_shipped_table_parses_and_changes_the_three_numbers() -> String:
	var table: PrimaryRolls = _shipped()
	if table.error != "":
		return "%s: %s" % [ROLLS_FILE, table.error]
	var keys: Array = table.modifiers.map(func(entry: Dictionary) -> String: return entry["key"])
	for wanted: String in ["fire_interval_ticks", "shot_radius", "damage"]:
		if not keys.has(wanted):
			return "the shipped table never changes %s: %s" % [wanted, keys]
	return ""


func test_the_same_seed_rolls_the_same_and_other_seeds_differ() -> String:
	var table: PrimaryRolls = _shipped()
	var again: PrimaryRolls = PrimaryRolls.parse_json(table.to_json())
	var differ: int = 0
	var rolled: int = 0
	for serial: int in SERIALS:
		var first: String = _describe(table.roll(20261206, serial))
		if first != _describe(again.roll(20261206, serial)):
			return "serial %d rolled %s, then %s" % [serial, first, _describe(again.roll(20261206, serial))]
		if first != _describe(table.roll(20261207, serial)):
			differ += 1
		if first != "none":
			rolled += 1
	if differ == 0:
		return "seeds 20261206 and 20261207 rolled the same %d drops" % SERIALS
	if rolled == 0 or rolled == SERIALS:
		return "%d of %d drops rolled; the counts' weights allow none too" % [rolled, SERIALS]
	return ""


func test_a_roll_stays_inside_the_table() -> String:
	var table: PrimaryRolls = _shipped()
	for serial: int in SERIALS:
		var roll: WeaponRoll = table.roll(3, serial)
		if roll == null:
			continue
		if roll.size() > 3:
			return "serial %d rolled %d modifiers" % [serial, roll.size()]
		var tags: PackedStringArray = PackedStringArray()
		for index: int in roll.size():
			var entry: Dictionary = table.modifiers.filter(
				func(found: Dictionary) -> bool: return found["key"] == roll.keys[index])[0]
			if roll.keys.count(roll.keys[index]) != 1:
				return "serial %d changes %s twice" % [serial, roll.keys[index]]
			if roll.amounts[index] < entry["low"] or roll.amounts[index] > entry["high"]:
				return "serial %d: %s by %s, outside %s..%s" % [serial, roll.keys[index], roll.amounts[index],
					entry["low"], entry["high"]]
			tags.append(entry["tag"])
		if roll.tag != " ".join(tags):
			return "serial %d is tagged '%s', its modifiers '%s'" % [serial, roll.tag, " ".join(tags)]
	return ""


func test_no_modifiers_is_no_roll() -> String:
	var table: PrimaryRolls = PrimaryRolls.parse_json(_table([_modifier()], [1, 0, 0, 0]))
	if table.error != "":
		return table.error
	for serial: int in 10:
		if table.roll(1, serial) != null:
			return "a table weighing only 0 modifiers rolled %s" % _describe(table.roll(1, serial))
	return ""


func test_a_rolled_weapon_carries_its_rolled_numbers() -> String:
	var base: WeaponDef = WeaponDef.parse_json(FileAccess.get_file_as_string(PULSE_CANNON))
	var roll: WeaponRoll = WeaponRoll.new()
	roll.keys.assign(["fire_interval_ticks", "shot_radius", "damage", "energy_cost"])
	roll.amounts.assign([0.8, 0.25, 1.5, 0.5])
	var rolled: WeaponDef = roll.apply(base)
	if rolled.fire_interval_ticks != roundi(base.fire_interval_ticks * 0.8):
		return "fire interval %d from %d at 0.8" % [rolled.fire_interval_ticks, base.fire_interval_ticks]
	if not is_equal_approx(rolled.damage, base.damage * 1.5) or not is_equal_approx(rolled.shot_radius, 0.25):
		return "damage %s, shot size %s" % [rolled.damage, rolled.shot_radius]
	if not is_equal_approx(rolled.energy_cost, base.energy_cost * 0.5) \
			or rolled.projectile_speed != base.projectile_speed or rolled.lifetime != base.lifetime:
		return "energy %s, speed %s, lifetime %s" % [rolled.energy_cost, rolled.projectile_speed, rolled.lifetime]
	if base.shot_radius != 0.0 or rolled.values_hash() == base.values_hash():
		return "the base changed, or the rolled weapon hashes as the base"
	return ""


func test_bad_tables_are_refused_with_the_reason() -> String:
	var cases: Dictionary = {
		"outside": _table([_modifier("damage", 1.1, 9.0)]),
		"not a weapon number": _table([_modifier("lifetime")]),
		"not a weapon number ": _table([_modifier("bogus")]),
		"whole number 1": _table([_modifier("damage", 1.1, 1.3, 0)]),
		"whole number": _table([_modifier("damage", 1.1, 1.3, 1.5)]),
		"above 0": _table([_modifier()], [0, 0, 0, 0]),
		"\"low\" is above": _table([_modifier("damage", 1.3, 1.1)]),
		"missing key \"tag\"": JSON.stringify({"modifier_counts": [1, 1, 1, 1],
			"modifiers": [{"key": "damage", "low": 1.1, "high": 1.2, "weight": 1}]}),
		"unknown key": JSON.stringify({"modifier_counts": [1, 1, 1, 1], "modifiers": [_modifier()], "extra": 1}),
		"weights": _table([_modifier()], [1, 1]),
	}
	for wanted: String in cases:
		var table: PrimaryRolls = PrimaryRolls.parse_json(cases[wanted])
		if table.error.find(wanted.strip_edges()) < 0:
			return "%s gave '%s', wanted '%s'" % [cases[wanted], table.error, wanted]
		if table.roll(1, 0) != null:
			return "a refused table rolled"
	return ""


## A refused file leaves the run level unrolled, and a sim refuses a refused table.
func test_a_refused_file_leaves_drops_unrolled() -> String:
	var file: FileAccess = FileAccess.open(BAD_FILE, FileAccess.WRITE)
	file.store_string(_table([_modifier("damage", 0.0, 1.0)]))
	file.close()
	var read: PrimaryRolls = RunLevelRules.read_rolls(BAD_FILE)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(BAD_FILE))
	if read != null:
		return "a table with a factor of 0 was read"
	if RunLevelRules.read_rolls(ROLLS_FILE) == null:
		return "the shipped table was refused"
	var sim: Sim = Sim.new(1, 1)
	if sim.set_primary_rolls(PrimaryRolls.parse_json("{}")) == "" or sim.rules.primary_rolls != null:
		return "the sim took a refused table"
	return ""
