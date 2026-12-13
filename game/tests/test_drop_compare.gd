extends RefCounted

## The cockpit pop-up comparing a dropped gun with the fitted one (#1919, part
## of #1886, SLV-1, CMB-1, ARC-3, MP-2, CMF-4): what it lists for a sample roll
## against a sample fitted weapon, which slot it compares with, its open and
## close distances, that it writes nothing back, and its file.

const GUN: String = "needle_gun"
const OTHER: String = "pulse_cannon"


static func _weapon(damage: float, interval: int, speed: float, energy: float, name: String = "") -> WeaponDef:
	var weapon: WeaponDef = WeaponDef.new()
	weapon.damage = damage
	weapon.fire_interval_ticks = interval
	weapon.projectile_speed = speed
	weapon.energy_cost = energy
	weapon.name = name
	return weapon


static func _catalogue() -> Dictionary:
	var secondary: WeaponDef = _weapon(30.0, 30, 60.0, 0.0, "Seeker")
	secondary.slot_kind = WeaponDef.SLOT_SECONDARY
	return {GUN: _weapon(8.0, 10, 120.0, 2.0, "Needle Gun"), OTHER: _weapon(12.0, 20, 100.0, 4.0, "Pulse Cannon"),
		"seeker": secondary}


static func _part_of(id: String) -> WeaponDef:
	return _catalogue().get(id) as WeaponDef


## Heavy (damage x1.25) and Lean (energy x0.5).
static func _roll() -> WeaponRoll:
	var roll: WeaponRoll = WeaponRoll.new()
	roll.keys.assign(["damage", "energy_cost"])
	roll.amounts.assign([1.25, 0.5])
	roll.tag = "Heavy Lean"
	return roll


static func _ship(fitted: Array[WeaponDef], ids: Array[String]) -> ShipState:
	var ship: ShipState = ShipState.new()
	for slot: int in fitted.size():
		ship.primary_slots[slot] = fitted[slot]
		ship.primary_ids[slot] = ids[slot]
	return ship


static func _drop(at: Vector3, id: String = GUN, rolled: bool = true) -> SalvageItem:
	var item: SalvageItem = SalvageItem.new(id, at)
	item.roll = _roll() if rolled else null
	return item


static func _list(a: String, b: String = "", c: String = "") -> Array[String]:
	var out: Array[String] = []
	for text: String in [a, b, c]:
		if text != "":
			out.append(text)
	return out


static func _compare() -> DropCompare:
	return DropCompare.new(DropCompareLook.load_file())


func test_shipped_look_loads() -> String:
	var look: DropCompareLook = DropCompareLook.load_file()
	if look.error != "":
		return look.error
	if look.numbers["close_distance_m"] < look.numbers["open_distance_m"]:
		return "the pop-up would close nearer than it opens"
	if look.rows.size() != 5:
		return "the shipped look compares %d numbers, wanted all five a roll can change" % look.rows.size()
	return ""


func test_a_sample_roll_against_a_sample_fitted_weapon() -> String:
	var compare: DropCompare = _compare()
	# Slot 1 holds a faster-shooting gun with faster bolts; slot 2 a pulse cannon.
	var fitted: WeaponDef = _weapon(8.0, 8, 150.0, 2.0, "Needle Gun")
	var ship: ShipState = _ship([fitted, _weapon(12.0, 20, 100.0, 4.0)], [GUN, OTHER])
	compare.update(ship, [_drop(Vector3(0, 0, -5))] as Array[SalvageItem], _part_of)
	var want: Array[String] = ["Needle Gun", "Heavy Lean", "vs PRI 1", "+ Damage 8 > 10", "- Shots/s 7.5 > 6",
		"- Speed 150 > 120", "+ Energy 2 > 1"]
	if compare.lines() != want:
		return "lines %s, wanted %s" % [compare.lines(), want]
	return ""


func test_an_empty_slot_is_the_one_compared_and_every_number_is_new() -> String:
	var compare: DropCompare = _compare()
	var ship: ShipState = _ship([_weapon(12.0, 20, 100.0, 4.0), null], [OTHER, ""])
	compare.update(ship, [_drop(Vector3(0, 0, -5))] as Array[SalvageItem], _part_of)
	if compare.slot != 1:
		return "compared with slot %d, wanted the empty slot 2" % (compare.slot + 1)
	for row: Dictionary in compare.rows:
		if row["had"] or not row["better"] or row["before"] != "none":
			return "row %s against an empty slot" % row
	if compare.rows.size() != 5:
		return "%d rows against an empty slot, wanted 5" % compare.rows.size()
	return ""


func test_with_both_slots_full_it_compares_the_same_gun_else_slot_one() -> String:
	var ship: ShipState = _ship([_weapon(12.0, 20, 100.0, 4.0), _weapon(8.0, 10, 120.0, 2.0)], [OTHER, GUN])
	if DropCompare.target_slot(ship, GUN) != 1:
		return "a second Needle Gun compared with slot %d, not the Needle Gun in slot 2" % (DropCompare.target_slot(ship, GUN) + 1)
	if DropCompare.target_slot(ship, "arc_lance") != 0:
		return "a new gun compared with slot %d, not slot 1" % (DropCompare.target_slot(ship, "arc_lance") + 1)
	return ""


func test_an_unrolled_same_gun_says_so() -> String:
	var compare: DropCompare = _compare()
	var ship: ShipState = _ship([_weapon(8.0, 10, 120.0, 2.0, "Needle Gun"), _weapon(1.0, 10, 120.0, 2.0)], [GUN, OTHER])
	compare.update(ship, [_drop(Vector3(0, 0, -5), GUN, false)] as Array[SalvageItem], _part_of)
	if compare.lines() != _list("Needle Gun", "vs PRI 1", "Same numbers"):
		return "lines %s" % [compare.lines()]
	return ""


func test_opens_within_the_open_distance_and_closes_past_the_close_one() -> String:
	var compare: DropCompare = _compare()
	var open: float = compare.look.numbers["open_distance_m"]
	var close: float = compare.look.numbers["close_distance_m"]
	var ship: ShipState = _ship([null, null], ["", ""])
	var drop: Array[SalvageItem] = [_drop(Vector3(0, 0, -(open + 0.5)))]
	compare.update(ship, drop, _part_of)
	if compare.is_open:
		return "open %s m away, past the open distance %s m" % [open + 0.5, open]
	ship.position = Vector3(0, 0, -1.0)
	compare.update(ship, drop, _part_of, 5)
	if not compare.is_open or compare.openings.size() != 1 or compare.openings[0]["tick"] != 5:
		return "did not open once within %s m: %s" % [open, compare.openings]
	ship.position = Vector3(0, 0, -(open + 0.5) + (open + close) * 0.5)
	compare.update(ship, drop, _part_of)
	if not compare.is_open:
		return "closed between the open and close distances"
	ship.position = Vector3(0, 0, -(open + 0.5) + close + 0.5)
	compare.update(ship, drop, _part_of)
	if compare.is_open or compare.closings != _list("away"):
		return "past the close distance: open %s, closings %s" % [compare.is_open, compare.closings]
	if not compare.lines().is_empty() or compare.openings.size() != 1:
		return "a closed pop-up still lists %s" % [compare.lines()]
	return ""


func test_closes_when_the_drop_is_taken() -> String:
	var compare: DropCompare = _compare()
	var ship: ShipState = _ship([null, null], ["", ""])
	compare.update(ship, [_drop(Vector3(0, 0, -2))] as Array[SalvageItem], _part_of)
	compare.update(ship, [] as Array[SalvageItem], _part_of)
	if compare.is_open or compare.closings != _list("taken"):
		return "after the pickup: open %s, closings %s" % [compare.is_open, compare.closings]
	return ""


## A new session starts the pop-up over (#2234): ticks restart with it, and
## a drop shown in the last mine was neither taken nor left in this one.
func test_a_new_session_starts_it_over() -> String:
	var compare: DropCompare = _compare()
	var ship: ShipState = _ship([null, null], ["", ""])
	compare.update(ship, [_drop(Vector3(0, 0, -2))] as Array[SalvageItem], _part_of, 40, 1)
	compare.update(ship, [_drop(Vector3(0, 0, -2))] as Array[SalvageItem], _part_of, 41, 1)
	if not compare.is_open or compare.openings.size() != 1:
		return "did not open in the first session: %s" % [compare.openings]
	compare.update(ship, [] as Array[SalvageItem], _part_of, 0, 2)
	if compare.is_open or not compare.openings.is_empty() or not compare.closings.is_empty():
		return "the next session kept open %s, openings %s, closings %s" % [
			compare.is_open, compare.openings, compare.closings]
	compare.update(ship, [_drop(Vector3(0, 0, -3), OTHER, false)] as Array[SalvageItem], _part_of, 7, 2)
	if compare.openings.size() != 1 or compare.openings[0]["tick"] != 7 or compare.part_id != OTHER:
		return "the next session's opening: %s" % [compare.openings]
	return ""


func test_only_primary_weapons_open_it() -> String:
	var compare: DropCompare = _compare()
	var ship: ShipState = _ship([null, null], ["", ""])
	compare.update(ship, [_drop(Vector3(0, 0, -2), "seeker", false), _drop(Vector3(0, 0, -3), "hull_plating", false)]
		as Array[SalvageItem], _part_of)
	if compare.is_open:
		return "opened for a secondary or a ship part"
	return ""


func test_it_shows_the_nearest_primary() -> String:
	var compare: DropCompare = _compare()
	var ship: ShipState = _ship([null, null], ["", ""])
	compare.update(ship, [_drop(Vector3(0, 0, -6), GUN), _drop(Vector3(0, 0, -3), OTHER, false)]
		as Array[SalvageItem], _part_of)
	if compare.part_id != OTHER:
		return "shows %s, not the nearer %s" % [compare.part_id, OTHER]
	return ""


func test_it_writes_nothing_back() -> String:
	var compare: DropCompare = _compare()
	var ship: ShipState = _ship([_weapon(8.0, 10, 120.0, 2.0), null], [GUN, ""])
	var items: Array[SalvageItem] = [_drop(Vector3(0, 0, -2))]
	var ship_hash: int = ship.state_hash()
	var item_hash: int = items[0].state_hash() if items[0].has_method("state_hash") else 0
	var catalogue_gun: float = _part_of(GUN).damage
	compare.update(ship, items, _part_of)
	compare.update(ship, [] as Array[SalvageItem], _part_of)
	if ship.state_hash() != ship_hash:
		return "the ship's state changed"
	if items[0].has_method("state_hash") and items[0].state_hash() != item_hash:
		return "the drop's state changed"
	if not is_equal_approx(_part_of(GUN).damage, catalogue_gun):
		return "the catalogue weapon changed"
	return ""


func test_a_destroyed_ship_shows_nothing() -> String:
	var compare: DropCompare = _compare()
	var ship: ShipState = _ship([null, null], ["", ""])
	ship.hull = 0.0
	compare.update(ship, [_drop(Vector3(0, 0, -2))] as Array[SalvageItem], _part_of)
	return "opened for a destroyed ship" if compare.is_open and ship.is_destroyed() else ""


func test_rejected_files_name_the_problem() -> String:
	var shipped: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DropCompareLook.DEFAULT_FILE))
	var cases: Dictionary[String, Callable] = {
		"close_distance_m": func(d: Dictionary) -> void: d["close_distance_m"] = 4,
		"unknown key": func(d: Dictionary) -> void: d["extra"] = 1,
		"rows[0].key": func(d: Dictionary) -> void: d["rows"][0]["key"] = "lifetime",
		"rows[1].better": func(d: Dictionary) -> void: d["rows"][1]["better"] = "more",
		"listed twice": func(d: Dictionary) -> void: d["rows"][1]["key"] = "damage",
		"same_text": func(d: Dictionary) -> void: d["same_text"] = "Far too many words here",
		"better_mark": func(d: Dictionary) -> void: d["better_mark"] = {"color": [1, 1, 1]},
	}
	for expected: String in cases:
		var data: Dictionary = shipped.duplicate(true)
		cases[expected].call(data)
		var look: DropCompareLook = DropCompareLook.parse_json(JSON.stringify(data))
		if not expected in look.error:
			return "a bad %s gave \"%s\"" % [expected, look.error]
	return ""
