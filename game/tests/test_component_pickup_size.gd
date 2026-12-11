extends RefCounted

## Keeps `core/component_pickup.gd` under 260 lines (#2112), since M4b's
## component elements (LOT-3, CRF-1) land there, and checks that the fields,
## constants and rule questions moved to `ComponentPickupRules` are still
## reached through `ComponentPickup`. A file of its own so
## `test_component_pickup.gd` keeps its tests as they were.

const MAX_LINES: int = 260
const PATH: String = "res://core/component_pickup.gd"
const PICKUP: String = "res://data/components/pickup.json"


func test_component_pickup_stays_under_260_lines() -> String:
	var text: String = FileAccess.get_file_as_string(PATH)
	if text == "":
		return "could not read %s" % PATH
	var lines: int = text.split("\n").size()
	if text.ends_with("\n"):
		lines -= 1
	if lines > MAX_LINES:
		return "%s is %d lines, over %d" % [PATH, lines, MAX_LINES]
	return ""


func test_moved_names_are_reached_through_component_pickup() -> String:
	var rules: ComponentPickup = ComponentPickup.parse_json(FileAccess.get_file_as_string(PICKUP))
	if rules.error != "":
		return "the pickup file was rejected: %s" % rules.error
	if not (rules is ComponentPickupRules):
		return "ComponentPickup no longer extends ComponentPickupRules"
	if ComponentPickup.TIERS != 3 or ComponentPickup.GRANT_KEY != "reactor_grant" \
			or ComponentPickup.KEYS.size() != 1 or ComponentPickup.KEYS[0] != "pickup_reach":
		return "the moved constants are not reached through ComponentPickup"
	var plain: int = rules.values_hash()
	if rules.set_tier_weights([1, 2], {}) == "" or not rules.tier_weights.is_empty():
		return "two tier weights were taken"
	if rules.set_tier_weights([0, 0, 3], {"a": 1, "c": 3}) != "":
		return "valid tier weights were refused"
	var drop: ComponentDrop = ComponentDrop.new()
	drop.id = "a"
	drop.chance = 0.5
	if rules.chance_of(drop) != 0.0:
		return "a tier weighted 0 still drops: %s" % rules.chance_of(drop)
	drop.id = "c"
	if rules.chance_of(drop) != 1.0:
		return "a tier weighted 3 of mean 1 is not capped at 1.0: %s" % rules.chance_of(drop)
	if rules.values_hash() == plain:
		return "the tier weights did not join the rules hash"
	if rules.set_repairs({"patch": 0.0}) == "" or rules.set_repairs({"patch": 25}) != "":
		return "set_repairs did not check its amounts"
	if rules.repairs.get("patch", 0.0) != 25.0:
		return "the repair was not kept: %s" % rules.repairs
	return ""
