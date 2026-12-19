class_name HubTavernStandingSpec
extends RefCounted

## The `standing` block of `res://view/hub_tavern_crowd.json` (#1769, #2751,
## CRW-2, ARC-4): the free floor the miners without a seat stand on, in small
## groups. `HubTavernPlaces` and `HubTavernGroups` work out the places.
##
## - `floor_areas`: ids of the room's floor areas; the first the room has is used.
## - `group_sizes`: how many each group holds, taken in turn, until every group
##   has started; after that they grow to 5.
## - `group_spacing_m` between the middles of neighbouring groups when all are
##   there, `group_radius_m` from a group's middle to its miners, `group_jitter_deg`
##   the most a group is turned from facing `open_to_m`.
## - `apart_m`: the least between two standing miners, middle to middle. Not
##   under a figure's width with its arms, or they overlap.
## - `open_to_m`: the point in the doorway the groups open to, and `turn`: how far
##   each miner turns from it to the group's middle, 0 to 1.
## - `lane_m`: two groups less than this to each other's side, as seen from
##   `open_to_m`, are in line, which the order of the groups avoids.
## - `edge_m`, `prop_clear_m`, `seat_clear_m`: the least from a miner's middle to a
##   wall, to a piece whose id starts with one of `keep_off`, and to a taken seat.
##
## The kept-clear keys are said in `HubTavernCrowdSpec`.

const KEYS: Array[String] = ["floor_areas", "group_sizes", "group_spacing_m", "group_radius_m", "group_jitter_deg", "apart_m",
	"open_to_m", "turn", "lane_m", "edge_m", "prop_clear_m", "seat_clear_m", "keep_clear_m", "path_width_m", "path_length_m",
	"stations_file", "keep_off", "yaw_jitter_deg", "height_jitter"]
const NUMBERS: Array[String] = ["group_spacing_m", "group_radius_m", "group_jitter_deg", "apart_m", "turn", "lane_m", "edge_m",
	"prop_clear_m", "seat_clear_m", "keep_clear_m", "path_width_m", "path_length_m", "yaw_jitter_deg", "height_jitter"]


## Reads `raw` into `standing`, numbers as floats and points as Vector2; returns
## why it was refused, or "".
static func read(raw: Variant, standing: Dictionary) -> String:
	var problem: String = HubTavernCrowdSpec._unknown_or_missing(raw, KEYS, "standing.")
	if problem != "":
		return problem
	for key: String in NUMBERS:
		problem = MinerLook.check_number("standing." + key, raw[key], HubTavernCrowdSpec.RANGES[key])
		if problem != "":
			return problem
		standing[key] = float(raw[key])
	var open_to: Variant = HubTavernCrowdSpec._point(raw["open_to_m"], "standing.open_to_m")
	if open_to is String:
		return open_to
	standing["open_to"] = open_to
	var sizes: Variant = raw["group_sizes"]
	if typeof(sizes) != TYPE_ARRAY or (sizes as Array).is_empty():
		return "\"standing.group_sizes\" must be a list of sizes"
	standing["sizes"] = []
	for i: int in (sizes as Array).size():
		problem = MinerLook.check_number("standing.group_sizes[%d]" % i, sizes[i],
			[float(HubTavernGroups.MIN_SIZE), float(HubTavernGroups.MAX_SIZE)])
		if problem != "":
			return problem
		(standing["sizes"] as Array).append(int(sizes[i]))
	if typeof(raw["stations_file"]) != TYPE_STRING or not str(raw["stations_file"]).begins_with("res://"):
		return "\"standing.stations_file\" must be a res:// path to the stations' places"
	standing["stations_file"] = str(raw["stations_file"])
	if typeof(raw["keep_off"]) != TYPE_ARRAY:
		return "\"standing.keep_off\" must be a list of prop or detail id prefixes"
	standing["keep_off"] = (raw["keep_off"] as Array).map(func(id: Variant) -> String: return str(id))
	if typeof(raw["floor_areas"]) != TYPE_ARRAY or (raw["floor_areas"] as Array).is_empty():
		return "\"standing.floor_areas\" must be a list of floor area ids"
	standing["floor_areas"] = (raw["floor_areas"] as Array).map(func(id: Variant) -> String: return str(id))
	return ""
