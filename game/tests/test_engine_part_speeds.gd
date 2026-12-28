extends RefCounted

## An engine part keeps the speeds its card promises (#3202, CRF-3, SLV-2, FLT-1,
## FLT-2): damping holds a ship at about its thrust divided by its damping, so a
## part that raises a top speed without the thrust to reach it does nothing. Every
## file in `data/ship_parts/` is flown, so a new part cannot bring that back.

const SHIP_PATH: String = "res://data/ships/default_ship.json"
const TOP_SPEEDS: Array[String] = ["max_speed", "afterburner_max_speed"]
## The least of a promised top speed that must be reached.
const REACHED: float = 0.95
const TICKS: int = 600
const FASTEST_CRUISE: String = "coldfire_nozzle"
## The one engine number that is better when it is lower.
const DRAIN: String = "afterburner_drain"


static func _parts() -> Array[ShipPartDef]:
	var parts: Array[ShipPartDef] = []
	for file: String in DirAccess.get_files_at(ShipPartDef.PARTS_DIR):
		if file.ends_with(".json"):
			parts.append(ShipPartDef.parse_json(
				FileAccess.get_file_as_string(ShipPartDef.PARTS_DIR.path_join(file)), file))
	return parts


static func _engines() -> Array[ShipPartDef]:
	return _parts().filter(func(part: ShipPartDef) -> bool: return part.kind == "engine")


## The highest speed the shipped ship with `part` reaches in ten seconds of full
## thrust from rest. With `boost` the afterburner is held until the pool is empty.
static func _reached(part: ShipPartDef, boost: bool) -> float:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SHIP_PATH))
	var ship: ShipState = ShipState.new()
	ShipTuning.parse_json(JSON.stringify(ShipPartDef.apply(data, [part] as Array[ShipPartDef]))).apply_to(ship)
	var fastest: float = 0.0
	for tick: int in TICKS:
		ship.step(Vector3.FORWARD, Vector3.ZERO, boost)
		fastest = maxf(fastest, ship.velocity.length())
	return fastest


## "" when `part` reaches every top speed it raises.
static func _falls_short(part: ShipPartDef) -> String:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SHIP_PATH))
	for stat: String in TOP_SPEEDS:
		if float(part.stats.get(stat, 1.0)) <= 1.0:
			continue
		var promised: float = float(data[stat]) * part.stats[stat]
		var reached: float = _reached(part, stat == "afterburner_max_speed")
		if reached < promised * REACHED:
			return "%s promises %s %.1f m/s and reaches %.1f" % [part.id, stat, promised, reached]
	return ""


## How good `part` is in `stat`, higher being better.
static func _worth(part: ShipPartDef, stat: String) -> float:
	var value: float = float(part.stats.get(stat, 1.0))
	return -value if stat == DRAIN else value


static func _beats_in_every_number(part: ShipPartDef, other: ShipPartDef) -> bool:
	return ShipPartDef.STAT_KEYS["engine"].all(func(stat: String) -> bool:
		return _worth(part, stat) >= _worth(other, stat))


static func _tiers() -> Dictionary[String, int]:
	var tiers: Dictionary[String, int] = {}
	for file: String in DirAccess.get_files_at(UpgradeTree.UPGRADES_DIR):
		if file.ends_with(".json"):
			var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(UpgradeTree.UPGRADES_DIR.path_join(file)))
			tiers[str(data["grants"])] = int(data["tier"])
	return tiers


func test_every_part_reaches_the_top_speeds_it_raises() -> String:
	var raising: int = 0
	for part: ShipPartDef in _parts():
		if part.error != "":
			return part.error
		var problem: String = _falls_short(part)
		if problem != "":
			return problem
		raising += int(TOP_SPEEDS.any(func(stat: String) -> bool: return float(part.stats.get(stat, 1.0)) > 1.0))
	return "" if raising > 0 else "no part raises a top speed, so nothing was flown"


## The Coldfire Nozzle as it was: both of its top speeds were out of reach.
func test_a_top_speed_without_the_thrust_for_it_is_caught() -> String:
	for stat: String in TOP_SPEEDS:
		var part: ShipPartDef = ShipPartDef.new()
		part.id = "all_promise"
		part.kind = "engine"
		part.stats = {stat: 1.3 if stat == "max_speed" else 1.2}
		if _falls_short(part) == "":
			return "%s alone passes" % stat
	return ""


func test_the_coldfire_nozzle_cruises_fastest_and_drains_most() -> String:
	var engines: Array[ShipPartDef] = _engines()
	var coldfire: ShipPartDef = null
	for part: ShipPartDef in engines:
		if part.id == FASTEST_CRUISE:
			coldfire = part
	if coldfire == null:
		return "no %s" % FASTEST_CRUISE
	var cruise: float = _reached(coldfire, false)
	for part: ShipPartDef in engines:
		if part == coldfire:
			continue
		if _reached(part, false) >= cruise:
			return "%s cruises at %.1f m/s, the Coldfire Nozzle at %.1f" % [part.id, _reached(part, false), cruise]
		if _worth(part, DRAIN) <= _worth(coldfire, DRAIN):
			return "%s drains the afterburner as fast as the Coldfire Nozzle" % part.id
	return ""


func test_no_engine_part_beats_one_of_its_tier_or_higher_in_every_number() -> String:
	var tiers: Dictionary[String, int] = _tiers()
	for part: ShipPartDef in _engines():
		for other: ShipPartDef in _engines():
			if part.id == other.id or tiers[other.id] < tiers[part.id]:
				continue
			if _beats_in_every_number(part, other):
				return "%s (tier %d) is as good as %s (tier %d) or better in every number" % [
					part.id, tiers[part.id], other.id, tiers[other.id]]
	return ""
