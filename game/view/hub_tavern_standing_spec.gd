class_name HubTavernStandingSpec
extends RefCounted

## The `standing` block of `res://view/hub_tavern_crowd.json` (#1769, CRW-2,
## ARC-4): the free floor the miners without a seat stand on. What each key
## means is said in `HubTavernCrowdSpec`; `HubTavernPlaces` works out the places.

const KEYS: Array[String] = ["areas", "from_m", "spacing_m", "edge_m", "prop_clear_m", "seat_clear_m",
	"gather_around", "keep_clear_m", "path_width_m", "path_length_m", "stations_file", "keep_off", "yaw_jitter_deg",
	"place_jitter_m", "height_jitter"]
const AREA_KEYS: Array[String] = ["floor_area", "fill", "face_m", "spacing_m", "optional"]
const FILLS: Array[String] = ["far_first", "near_first"]


## Reads `raw` into `standing`, numbers as floats and points as Vector2; returns
## why it was refused, or "".
static func read(raw: Variant, standing: Dictionary) -> String:
	var problem: String = HubTavernCrowdSpec._unknown_or_missing(raw, KEYS, "standing.")
	if problem != "":
		return problem
	for key: String in ["spacing_m", "edge_m", "prop_clear_m", "seat_clear_m", "yaw_jitter_deg", "place_jitter_m", "height_jitter",
			"keep_clear_m", "path_width_m", "path_length_m"]:
		problem = MinerLook.check_number("standing." + key, raw[key], HubTavernCrowdSpec.RANGES[key])
		if problem != "":
			return problem
		standing[key] = float(raw[key])
	var from: Variant = HubTavernCrowdSpec._point(raw["from_m"], "standing.from_m")
	if from is String:
		return from
	standing["from"] = from
	if typeof(raw["gather_around"]) != TYPE_ARRAY or (raw["gather_around"] as Array).is_empty():
		return "\"standing.gather_around\" must be a list of prop ids"
	standing["gather_around"] = (raw["gather_around"] as Array).map(func(id: Variant) -> String: return str(id))
	if typeof(raw["stations_file"]) != TYPE_STRING or not str(raw["stations_file"]).begins_with("res://"):
		return "\"standing.stations_file\" must be a res:// path to the stations' places"
	standing["stations_file"] = str(raw["stations_file"])
	if typeof(raw["keep_off"]) != TYPE_ARRAY:
		return "\"standing.keep_off\" must be a list of prop or detail id prefixes"
	standing["keep_off"] = (raw["keep_off"] as Array).map(func(id: Variant) -> String: return str(id))
	if typeof(raw["areas"]) != TYPE_ARRAY or (raw["areas"] as Array).is_empty():
		return "\"standing.areas\" must be a list of floor areas"
	var areas: Array[Dictionary] = []
	for i: int in (raw["areas"] as Array).size():
		var field: String = "standing.areas[%d]." % i
		var entry: Variant = raw["areas"][i]
		if typeof(entry) != TYPE_DICTIONARY or not entry.has("floor_area") or not entry.has("fill"):
			return "\"%s\" must be {\"floor_area\", \"fill\"}" % field.trim_suffix(".")
		for key: Variant in entry:
			if not AREA_KEYS.has(str(key)):
				return "\"%s%s\" is not a key it knows" % [field, key]
		if not FILLS.has(str(entry["fill"])):
			return "\"%sfill\" must be one of %s" % [field, FILLS]
		var area: Dictionary = {"floor_area": str(entry["floor_area"]), "fill": str(entry["fill"]),
			"optional": entry.get("optional", false) == true}
		if entry.has("face_m"):
			var face: Variant = HubTavernCrowdSpec._point(entry["face_m"], field + "face_m")
			if face is String:
				return face
			area["face"] = face
		if entry.has("spacing_m"):
			problem = MinerLook.check_number(field + "spacing_m", entry["spacing_m"], HubTavernCrowdSpec.RANGES["spacing_m"])
			if problem != "":
				return problem
			area["spacing"] = float(entry["spacing_m"])
		areas.append(area)
	standing["areas"] = areas
	return ""
