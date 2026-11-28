extends RefCounted

## `ComponentSources` (#1540, CRF-1, CRF-7): which sources give a component and
## from which run depth, from parsed data only.

const HAULER: String = '{"id": "hauler", "name": "Hauler", "hull": 40.0, "radius": 1.6, "max_speed": 6.0,' \
	+ ' "acceleration": 8.0, "turn_rate": 60.0, "movement": "chase", "weapon": "robot_slug", "salvage": "slug_thrower",' \
	+ ' "components": [{"id": "scrap_alloy", "chance": 0.7, "count": [1, 3]},' \
	+ ' {"id": "circuit_shards", "chance": 0.25, "count": [1, 1]}]}'
const WARDEN: String = '{"id": "warden", "name": "Warden", "hull": 90.0, "radius": 2.0, "max_speed": 2.0,' \
	+ ' "acceleration": 4.0, "turn_rate": 45.0, "movement": "hover", "weapon": "robot_slug", "salvage": "slug_thrower",' \
	+ ' "components": [{"id": "circuit_shards", "chance": 0.6, "count": [1, 2]}]}'
const GRANT: String = '{"pickup_reach": 2.5, "reactor_grant": {"id": "core_glass", "first_level": 2, "count": 1, "per_level": 1}}'


func _robots() -> Array[RobotDef]:
	# Out of id order on purpose: the answer must not depend on the caller's order.
	return [RobotDef.parse_json(WARDEN), RobotDef.parse_json(HAULER)]


func _sources(first_levels: Dictionary[String, int], with_grant: bool = true) -> ComponentSources:
	var grant: ReactorGrant = ComponentPickup.parse_json(GRANT).reactor_grant if with_grant else null
	return ComponentSources.build(_robots(), first_levels, grant)


func test_robot_files_parse() -> String:
	for robot: RobotDef in _robots():
		if robot.error != "":
			return robot.error
	return ""


func test_sources_are_listed_shallowest_first_with_their_drop_line() -> String:
	var sources: ComponentSources = _sources({"hauler": 1, "warden": 2})
	var shards: Array[ComponentSource] = sources.of("circuit_shards")
	if shards.size() != 2 or shards[0].robot_id != "hauler" or shards[1].robot_id != "warden":
		return "circuit_shards has %d sources" % shards.size()
	var warden: ComponentSource = shards[1]
	if warden.kind != ComponentSource.ROBOT or warden.robot_name != "Warden" or warden.first_level != 2 \
			or warden.chance != 0.6 or warden.count_min != 1 or warden.count_max != 2:
		return "the warden's line reads %s %s level %d chance %s count %d..%d" % [warden.kind,
				warden.robot_name, warden.first_level, warden.chance, warden.count_min, warden.count_max]
	if sources.first_level_of("circuit_shards") != 1 or sources.first_level_of("scrap_alloy") != 1:
		return "first levels are %d and %d" % [sources.first_level_of("circuit_shards"),
				sources.first_level_of("scrap_alloy")]
	return ""


func test_a_deeper_first_level_sorts_a_robot_after_a_shallower_one() -> String:
	var sources: ComponentSources = _sources({"hauler": 3, "warden": 2})
	var shards: Array[ComponentSource] = sources.of("circuit_shards")
	if shards.size() != 2 or shards[0].robot_id != "warden" or sources.first_level_of("circuit_shards") != 2:
		return "the shallowest source is %s" % (shards[0].robot_id if not shards.is_empty() else "none")
	if sources.at_depth("circuit_shards", 2).size() != 1 or sources.at_depth("circuit_shards", 1).size() != 0 \
			or sources.at_depth("circuit_shards", 3).size() != 2:
		return "at_depth gives %d, %d and %d sources at depths 1, 2 and 3" % [
				sources.at_depth("circuit_shards", 1).size(), sources.at_depth("circuit_shards", 2).size(),
				sources.at_depth("circuit_shards", 3).size()]
	return ""


func test_a_robot_that_is_never_placed_is_no_source() -> String:
	var sources: ComponentSources = _sources({"warden": 2})
	if sources.first_level_of("scrap_alloy") != 0 or not sources.of("scrap_alloy").is_empty():
		return "scrap_alloy has a source though the hauler is never placed"
	if sources.of("circuit_shards").size() != 1:
		return "circuit_shards has %d sources" % sources.of("circuit_shards").size()
	return ""


func test_the_reactor_grant_is_a_source_from_its_first_level() -> String:
	var sources: ComponentSources = _sources({"hauler": 1, "warden": 2})
	var glass: Array[ComponentSource] = sources.of("core_glass")
	if glass.size() != 1 or glass[0].kind != ComponentSource.REACTOR or glass[0].robot_id != "" \
			or glass[0].first_level != 2 or glass[0].count_min != 1 or glass[0].per_level != 1:
		return "core_glass has %d sources" % glass.size()
	if sources.kinds() != ["circuit_shards", "core_glass", "scrap_alloy"]:
		return "the kinds are %s" % str(sources.kinds())
	if not _sources({"hauler": 1, "warden": 2}, false).of("core_glass").is_empty():
		return "core_glass has a source without a grant"
	return ""


func test_an_unknown_component_has_no_source() -> String:
	var sources: ComponentSources = _sources({"hauler": 1, "warden": 2})
	if sources.first_level_of("moon_dust") != 0 or not sources.of("moon_dust").is_empty():
		return "moon_dust has a source"
	return ""
