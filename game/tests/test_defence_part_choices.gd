extends RefCounted

## A ship has one hull slot and one shield slot, so the parts of a tier are only
## a choice while none is as good as another in every number (#3245, SLV-2, CRF-3,
## CRF-6). Every file in `data/ship_parts/` is read, so a new part cannot bring
## that back. Engine parts are `test_engine_part_speeds.gd`'s, as they are flown.

const Engines: GDScript = preload("res://tests/test_engine_part_speeds.gd")
const Stations: GDScript = preload("res://tests/test_hub_stations.gd")
const KINDS: Array[String] = ["hull", "shield"]
const HULL: String = "max_hull"
const WALL: String = "wall_damage_per_speed"
const MOST_HULL: String = "ribbed_frame"
const LEAST_WALL: String = "spar_lattice"
const MIDDLE: String = "keel_brace"
## A head-on hit at the shipped ship's cruising speed, metres per second.
const HIT_SPEED: float = 20.0


## How good `part` is in `stat`, higher being better.
static func _worth(part: ShipPartDef, stat: String) -> float:
	var value: float = float(part.stats.get(stat, 1.0))
	return -value if HubFitCompare.LOWER_IS_BETTER.has(stat) else value


static func _as_good_in_every_number(part: ShipPartDef, other: ShipPartDef) -> bool:
	return ShipPartDef.STAT_KEYS[part.kind].all(func(stat: String) -> bool:
		return _worth(part, stat) >= _worth(other, stat))


## The first of `parts` that leaves nothing to choose against one of its own kind
## and its own tier or a higher one, in words; "" when there is none.
static func _beaten(parts: Array[ShipPartDef], tiers: Dictionary[String, int]) -> String:
	for part: ShipPartDef in parts:
		for other: ShipPartDef in parts:
			if part.id == other.id or part.kind != other.kind or tiers[other.id] < tiers[part.id]:
				continue
			if _as_good_in_every_number(part, other):
				return "%s (tier %d) is as good as %s (tier %d) or better in every number" % [
					part.id, tiers[part.id], other.id, tiers[other.id]]
	return ""


static func _shipped() -> Array[ShipPartDef]:
	var parts: Array[ShipPartDef] = Engines._parts()
	return parts.filter(func(part: ShipPartDef) -> bool: return KINDS.has(part.kind))


static func _hull(id: String, hull: float, wall: float) -> ShipPartDef:
	var part: ShipPartDef = ShipPartDef.new()
	part.id = id
	part.kind = "hull"
	part.stats = {HULL: hull, WALL: wall}
	return part


## The tier 2 hull parts by id.
static func _choices() -> Dictionary[String, ShipPartDef]:
	var tiers: Dictionary[String, int] = Engines._tiers()
	var found: Dictionary[String, ShipPartDef] = {}
	for part: ShipPartDef in _shipped():
		if part.kind == "hull" and tiers[part.id] == 2:
			found[part.id] = part
	return found


## How many components the upgrade `id` costs.
static func _cost(id: String) -> int:
	var data: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string(UpgradeTree.UPGRADES_DIR.path_join(id + ".json")))
	var total: int = 0
	for amount: Variant in (data["cost"] as Dictionary).values():
		total += int(amount)
	return total


## Head-on wall hits until the shipped ship with `part` and no shield is lost.
static func _hits_survived(part: ShipPartDef) -> int:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Engines.SHIP_PATH))
	data["max_shield"] = 0.0
	var ship: ShipState = ShipState.new()
	ShipTuning.parse_json(JSON.stringify(ShipPartDef.apply(data, [part] as Array[ShipPartDef]))).apply_to(ship)
	var hits: int = 0
	while not ship.is_destroyed() and hits < 1000:
		ship.take_wall_hit(HIT_SPEED)
		hits += 1
	return hits


func test_no_hull_or_shield_part_leaves_nothing_to_choose_in_its_tier() -> String:
	var parts: Array[ShipPartDef] = _shipped()
	for part: ShipPartDef in parts:
		if part.error != "":
			return part.error
	for kind: String in KINDS:
		if not parts.any(func(part: ShipPartDef) -> bool: return part.kind == kind):
			return "no %s part was read" % kind
	return _beaten(parts, Engines._tiers())


## The three as they were before #3245.
func test_the_old_hull_numbers_are_caught() -> String:
	var old: Array[ShipPartDef] = [_hull(MIDDLE, 1.15, 0.85), _hull(MOST_HULL, 1.1, 0.7), _hull(LEAST_WALL, 1.2, 0.6)]
	var said: String = _beaten(old, {MIDDLE: 2, MOST_HULL: 2, LEAST_WALL: 2})
	return "" if said.begins_with(LEAST_WALL) else "the old numbers gave \"%s\"" % said


func test_each_tier_2_hull_part_is_best_at_something() -> String:
	var found: Dictionary[String, ShipPartDef] = _choices()
	if found.size() != 3 or not found.has_all([MOST_HULL, LEAST_WALL, MIDDLE]):
		return "tier 2 has the hull parts %s" % [found.keys()]
	for id: String in found:
		if id != MOST_HULL and _worth(found[id], HULL) >= _worth(found[MOST_HULL], HULL):
			return "%s has as much hull as %s" % [id, MOST_HULL]
		if id != LEAST_WALL and _worth(found[id], WALL) >= _worth(found[LEAST_WALL], WALL):
			return "%s takes as little from a wall as %s" % [id, LEAST_WALL]
		if id != MIDDLE and _cost(id) <= _cost(MIDDLE):
			return "%s costs no more than %s" % [id, MIDDLE]
	return ""


## What the pilot feels: the lattice outlasts the others against walls by more
## than one hit, and the frame, its opposite, still beats the bare ship.
func test_the_spar_lattice_outlasts_the_others_against_walls() -> String:
	var found: Dictionary[String, ShipPartDef] = _choices()
	var lattice: int = _hits_survived(found[LEAST_WALL])
	var middle: int = _hits_survived(found[MIDDLE])
	var frame: int = _hits_survived(found[MOST_HULL])
	var bare: int = _hits_survived(_hull("none", 1.0, 1.0))
	if lattice <= middle + 1 or middle <= frame or frame <= bare + 1:
		return "hits survived: lattice %d, brace %d, frame %d, bare %d" % [lattice, middle, frame, bare]
	return ""


## The parts before and after them in the tree stay as they were (#3245).
func test_the_tiers_around_them_keep_their_numbers() -> String:
	var kept: Dictionary[String, Array] = {"layered_plating": [1.25, 1.0], "fused_bulkhead": [1.4, 0.8]}
	for part: ShipPartDef in _shipped():
		if kept.has(part.id):
			var has: Array = [part.stats.get(HULL, 1.0), part.stats.get(WALL, 1.0)]
			if has != kept[part.id]:
				return "%s is %s, was %s" % [part.id, has, kept[part.id]]
			kept.erase(part.id)
	return "" if kept.is_empty() else "not read: %s" % [kept.keys()]


## The Workbench's card and the Fitting Bay's dialog read the part files, so both
## say what the ship will fly.
func test_the_cards_show_the_numbers_of_the_files() -> String:
	var hub: HubText = Stations._hub(Profile.new())
	hub.model.parts = HubPartInfo.load_shipped()
	var stock: Dictionary = {HULL: 100.0, WALL: 0.5}
	var found: Dictionary[String, ShipPartDef] = _choices()
	for id: String in found:
		var shown: Array[String] = []
		for entry: Dictionary in HubCardCompare.changes(hub.model, id)[HubCardCompare.DEFAULT]:
			var expected: float = float(stock[entry["key"]]) * found[id].stats[entry["key"]]
			if not is_equal_approx(entry["after"], expected):
				return "the card of %s says %s for %s, expected %s" % [id, entry["after"], entry["key"], expected]
			shown.append(entry["key"])
		if shown.size() != 2:
			return "the card of %s shows only %s" % [id, shown]
	return ""
