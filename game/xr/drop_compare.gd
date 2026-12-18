class_name DropCompare
extends RefCounted

## The cockpit pop-up that compares a dropped primary weapon with the one it
## would replace (#1919, part of #1886, SLV-1, CMB-1). The owner: "getting
## close will popup a screen in ship and high lite which component you see the
## extra atributes and compare to current layout".
##
## When the ship comes within `open_distance_m` of a floating primary weapon,
## the pop-up opens on the nearest one: its name, its roll's tag, and each
## number the look lists that differs from the weapon in the primary slot it
## would go to, marked better or worse. It stays on the nearest primary within
## `close_distance_m` and closes once none is, or the drop was taken. A taken
## drop's pop-up stays up `taken_hold_s` longer (#2547): with room in the hold
## the sim pulls a gun in within about a second of the pop-up opening, and the
## pilot still has to read what went into the hold.
##
## `at` is where the shown drop floats and `marked` is true while it floats,
## so the view can ring that one gun and no other (#2547).
##
## The slot it would go to is the one `PartSlotting.slot_held` fills: the first
## empty primary slot. With both full the pilot picks a slot in the slot popup,
## so it compares with the slot already holding the same weapon, else slot 1,
## as the Workbench's card does (`HubCardCompare`), and says which slot.
##
## It reads session copies of the ship and the floating parts and looks weapons
## up through `part_of` (the sim's catalogue, read only): it never takes input
## and writes no simulation state (ARC-3, MP-2).

## How far a floating part may drift between two frames and still be the
## drop that was shown, metres.
const TAKEN_SLACK_M: float = 1.0
## How far back `rings` reaches, sim ticks: 20 s, more than an acceptance
## flight needs, so a long session does not keep every frame.
const RINGS_KEPT_TICKS: int = 1200

var look: DropCompareLook
var is_open: bool = false
## The drop shown, while open: its part id, the name the pilot reads, its
## roll's tag ("" for an unrolled drop) and the 0-based slot compared with.
var part_id: String = ""
var title: String = ""
var tag: String = ""
var slot: int = -1
## The rows shown, while open: {"key", "label", "before", "after", "better": bool,
## "had": bool}, `before` and `after` as drawn; one row with key "" when no
## listed number differs.
var rows: Array[Dictionary] = []
## Where the shown drop floats (session coordinates), and whether it still
## does: false while closed and while the pop-up is held after a take.
var at: Vector3 = Vector3.ZERO
var marked: bool = false
## Every opening so far, for checks and tests: {"tick", "part_id", "title",
## "tag", "slot", "rows", "drop", "fitted"}, the last two the compared weapons.
var openings: Array[Dictionary] = []
## How the pop-up closed each time: "taken" when the part left the mine
## within reach, else "away".
var closings: Array[String] = []
## Where the view drew its ring (session coordinates), by the sim tick shown,
## for checks (#2608): what the pilot saw, against `at`, what was meant.
var rings: Dictionary[int, Vector3] = {}

var _drop: SalvageItem = null
## While the pop-up is held up after its drop was taken: the tick it closes on.
var _held_until: int = -1
## The session the openings and closings belong to (see `update`).
var _level: int = 0
var _tick: int = -1


func _init(p_look: DropCompareLook = null) -> void:
	look = p_look if p_look != null else DropCompareLook.load_file()


## Opens, keeps or closes the pop-up for `ship` among the floating parts
## `salvage` (session copies) on sim tick `tick`. `part_of` maps a part id to
## its catalogue `WeaponDef` or null. A new `level` (any number that differs
## between sessions, as `HoldMessages.update` takes) starts the pop-up over,
## closed and with no openings or closings: ticks restart with each session,
## and a drop shown in the last mine was neither taken nor left in this one
## (#2234, the acceptance runner flies many sessions in one scene).
func update(ship: ShipState, salvage: Array[SalvageItem], part_of: Callable, tick: int = -1, level: int = 0) -> void:
	if level != _level:
		_level = level
		_start_over()
	_tick = tick
	var holding: bool = is_open and _drop == null
	var reach: float = look.numbers["close_distance_m" if is_open and not holding else "open_distance_m"]
	var found: SalvageItem = null
	var base: WeaponDef = null
	if ship != null and not ship.is_destroyed():
		for item: SalvageItem in salvage:
			var weapon: WeaponDef = part_of.call(item.part_id) as WeaponDef
			if weapon == null or weapon.slot_kind != WeaponDef.SLOT_PRIMARY:
				continue
			var away: float = item.position.distance_to(ship.position)
			if away <= reach and (found == null or away < found.position.distance_to(ship.position)):
				found = item
				base = weapon
	if found == null:
		if holding:
			if tick < 0 or tick >= _held_until:
				is_open = false
				_forget_drop()
		elif is_open:
			_close(ship, salvage, tick)
		return
	var drop: WeaponDef = found.roll.apply(base) if found.roll != null else base
	var target: int = target_slot(ship, found.part_id)
	var fitted: WeaponDef = ship.primary_slots[target]
	var was: String = "%s|%s|%d" % [part_id, tag, slot]
	_drop = found
	at = found.position
	marked = true
	part_id = found.part_id
	title = name_of(drop, found.part_id)
	tag = found.roll.tag if found.roll != null else ""
	slot = target
	rows = compare(drop, fitted, look)
	if not is_open or holding or was != "%s|%s|%d" % [part_id, tag, slot]:
		openings.append({"tick": tick, "part_id": part_id, "title": title, "tag": tag, "slot": slot,
			"rows": rows.duplicate(true), "drop": drop, "fitted": fitted})
	is_open = true


## The primary slot of `ship` a held `id` would go to (see the class comment).
static func target_slot(ship: ShipState, id: String) -> int:
	var empty: int = ship.primary_slots.find(null)
	if empty >= 0:
		return empty
	return maxi(ship.primary_ids.find(id), 0)


## The rows comparing `drop` with `fitted` (null for an empty slot) in `look`'s
## order: only numbers that differ as drawn, each marked better or worse.
static func compare(drop: WeaponDef, fitted: WeaponDef, look: DropCompareLook) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for row: Dictionary in look.rows:
		var after: float = shown(drop, row)
		var after_text: String = HubCardCompare.number(after)
		if fitted == null:
			out.append({"key": row["key"], "label": row["label"], "before": look.texts["none_text"],
				"after": after_text, "better": true, "had": false})
			continue
		var before: float = shown(fitted, row)
		var before_text: String = HubCardCompare.number(before)
		if before_text == after_text:
			continue
		out.append({"key": row["key"], "label": row["label"], "before": before_text, "after": after_text,
			"better": (after > before) == bool(row["higher"]), "had": true})
	if out.is_empty():
		out.append({"key": "", "label": look.texts["same_text"], "before": "", "after": "", "better": true,
			"had": true})
	return out


## The number `row` shows for `weapon`: its value, or for a `per_second` row
## the shots a second its tick interval gives.
static func shown(weapon: WeaponDef, row: Dictionary) -> float:
	var value: float = float(weapon.get(row["key"]))
	if row["per_second"]:
		return 1.0 / (maxf(value, 1.0) * ShipState.TICK_DT)
	return value


## The name the pilot reads for `weapon`: its file's name, else its id made readable.
static func name_of(weapon: WeaponDef, id: String) -> String:
	return weapon.name if weapon != null and not weapon.name.is_empty() else id.capitalize()


## The pop-up's words, one line per row as drawn: the title, the tag, the
## slot, then "<mark> <label> <before> > <after>" with "+" for better and "-"
## for worse; [] while closed. Checks and tests read these.
func lines() -> Array[String]:
	var out: Array[String] = []
	if not is_open:
		return out
	out.append(title)
	if tag != "":
		out.append(tag)
	out.append(look.texts["slot_text"].replace("{slot}", str(slot + 1)))
	for row: Dictionary in rows:
		if row["key"] == "":
			out.append(row["label"])
		else:
			out.append("%s %s %s > %s" % ["+" if row["better"] else "-", row["label"], row["before"], row["after"]])
	return out


## Notes that the view drew its ring around session point `point` this frame.
func ringed(point: Vector3) -> void:
	rings[_tick] = point
	rings.erase(_tick - RINGS_KEPT_TICKS)


func _start_over() -> void:
	openings.clear()
	closings.clear()
	rings.clear()
	is_open = false
	_forget_drop()


## Closes the pop-up, or on a take with a known `tick` holds it up for the
## look's `taken_hold_s` with its gun no longer marked.
func _close(ship: ShipState, salvage: Array[SalvageItem], tick: int) -> void:
	# The salvage is copied every frame, so the drop is found by id and place.
	var gone: bool = _drop != null
	for item: SalvageItem in salvage:
		if gone and item.part_id == _drop.part_id and item.position.distance_to(_drop.position) <= TAKEN_SLACK_M:
			gone = false
	if gone and ship != null and _drop.position.distance_to(ship.position) > look.numbers["close_distance_m"]:
		gone = false
	closings.append("taken" if gone else "away")
	if gone and tick >= 0 and look.taken_hold_ticks() > 0:
		_drop = null
		marked = false
		_held_until = tick + look.taken_hold_ticks()
		return
	is_open = false
	_forget_drop()


func _forget_drop() -> void:
	_drop = null
	_held_until = -1
	at = Vector3.ZERO
	marked = false
	part_id = ""
	title = ""
	tag = ""
	slot = -1
	rows = []
