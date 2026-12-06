extends RefCounted

## The shipped data gives every component a real source in a run (#1540,
## CRF-1, CRF-3, CRF-7): the owner's playtest found Core Glass granted by
## nothing, with seven upgrades costing it, and the warden, one of two robots
## dropping Circuit Shards, never placed. Read through `ComponentSourcesFiles`,
## the same files a run's levels are built from.

const RUN_FILE: String = "res://data/run/run.json"
const LEVEL_ONE: Array[String] = ["drone", "glider", "needler", "skimmer", "hauler"]


func _texts(dir: String) -> Dictionary:
	var texts: Dictionary = {}
	for file: String in DirAccess.get_files_at(dir):
		if file.ends_with(".json"):
			texts[file] = FileAccess.get_file_as_string(dir.path_join(file))
	return texts


## The depth every run reaches: the first run's last level (runs only grow, #1889).
func _shortest_run() -> int:
	return RunPlan.build(1, FileAccess.get_file_as_string(RUN_FILE)).first_levels


## "" when every component in an upgrade's cost has a source by depth `deepest`
## in `sources`, else the first upgrade and component that has none.
func _uncraftable(sources: ComponentSources, deepest: int) -> String:
	var tree: UpgradeTree = UpgradeTree.parse(_texts(UpgradeTree.UPGRADES_DIR))
	if tree.error != "":
		return "upgrades: %s" % tree.error
	if tree.upgrades.is_empty():
		return "no upgrades were read"
	for upgrade: UpgradeDef in tree.upgrades:
		for component: String in upgrade.cost:
			var first: int = sources.first_level_of(component)
			if first == 0:
				return "%s costs %s, which nothing in a run gives" % [upgrade.id, component]
			if first > deepest:
				return "%s costs %s, first given at level %d, below the shortest run's %d levels" \
						% [upgrade.id, component, first, deepest]
	return ""


func test_every_upgrade_can_be_crafted_from_what_a_run_gives() -> String:
	var loaded: ComponentSourcesFiles = ComponentSourcesFiles.load_shipped()
	if loaded.error != "":
		return loaded.error
	return _uncraftable(loaded.sources, _shortest_run())


func test_every_component_kind_has_a_source() -> String:
	var loaded: ComponentSourcesFiles = ComponentSourcesFiles.load_shipped()
	var kinds: ComponentList = ComponentList.parse(_texts(ComponentList.COMPONENTS_DIR))
	if loaded.error != "" or kinds.error != "":
		return "%s %s" % [loaded.error, kinds.error]
	for id: String in kinds.ids():
		if loaded.sources.first_level_of(id) == 0:
			return "%s has no source" % id
	for id: String in loaded.sources.kinds():
		if not kinds.has_kind(id):
			return "a source gives %s, which is not a component kind" % id
	return ""


## The data as it stood before #1540 fails the same check, so the check is
## what guards it: without the reactor's grant Core Glass has no source.
func test_the_check_catches_core_glass_without_the_reactor_grant() -> String:
	var loaded: ComponentSourcesFiles = ComponentSourcesFiles.load_shipped(
			{ComponentSourcesFiles.PICKUP_FILE: '{"pickup_reach": 2.5}'})
	if loaded.error != "":
		return loaded.error
	var problem: String = _uncraftable(loaded.sources, _shortest_run())
	if not problem.contains("core_glass") or not problem.contains("nothing in a run gives"):
		return "without the grant the check says \"%s\"" % problem
	return ""


## A robot the generator never places is no source, whatever its file drops.
func test_a_robot_outside_the_spawn_list_is_no_source() -> String:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SeedLevel.ROBOTS_FILE))
	# Only the two robots whose tables carry no Circuit Shards (#1655).
	data["types"] = ["drone", "glider"]
	data.erase(RobotPlan.FIRST_LEVEL_KEY)
	var loaded: ComponentSourcesFiles = ComponentSourcesFiles.load_shipped(
			{SeedLevel.ROBOTS_FILE: JSON.stringify(data)})
	if loaded.error != "":
		return loaded.error
	if loaded.sources.first_level_of("circuit_shards") != 0:
		return "circuit_shards still has a source with no shard carrier placed"
	return ""


func test_tiers_follow_depth() -> String:
	var loaded: ComponentSourcesFiles = ComponentSourcesFiles.load_shipped()
	var kinds: ComponentList = ComponentList.parse(_texts(ComponentList.COMPONENTS_DIR))
	if loaded.error != "" or kinds.error != "":
		return "%s %s" % [loaded.error, kinds.error]
	# CRF-7: the top tier is not handed out on a run's first level.
	for kind: ComponentDef in kinds.kinds:
		var first: int = loaded.sources.first_level_of(kind.id)
		if kind.tier == 1 and first != 1:
			return "tier 1 %s is first given at level %d" % [kind.id, first]
		if kind.tier == ComponentPickup.TIERS and first < 2:
			return "tier %d %s is given at level %d" % [kind.tier, kind.id, first]
	return ""


## CRW-3: the first level keeps the five types it had; the warden waits.
func test_level_one_keeps_its_five_robot_types_and_the_warden_comes_at_two() -> String:
	var plan: RobotPlan = RobotPlan.parse_json(FileAccess.get_file_as_string(SeedLevel.ROBOTS_FILE),
			SeedLevel.robot_texts())
	if plan.error != "":
		return plan.error
	if plan.types != LEVEL_ONE:
		return "level 1 places %s" % str(plan.types)
	var levels: Dictionary[String, int] = plan.first_level_by_id()
	if levels.get("warden", 0) != 2:
		return "the warden's first level is %d" % levels.get("warden", 0)
	if not plan.for_depth(2).types.has("warden") or plan.for_depth(1).types.has("warden"):
		return "depth 1 places %s, depth 2 places %s" % [str(plan.for_depth(1).types),
				str(plan.for_depth(2).types)]
	return ""


## The warden and the hauler are the Circuit Shards sources, the warden the
## richer one, so the tougher robot pays more.
func test_circuit_shards_come_from_the_hauler_and_richer_from_the_warden() -> String:
	var loaded: ComponentSourcesFiles = ComponentSourcesFiles.load_shipped()
	if loaded.error != "":
		return loaded.error
	var found: Dictionary[String, ComponentSource] = {}
	for source: ComponentSource in loaded.sources.of("circuit_shards"):
		found[source.robot_id] = source
	if not found.has("hauler") or not found.has("warden"):
		return "circuit_shards sources are %s" % str(found.keys())
	if found["hauler"].first_level != 1 or found["warden"].first_level != 2:
		return "hauler from level %d, warden from level %d" % [found["hauler"].first_level,
				found["warden"].first_level]
	if found["warden"].chance <= found["hauler"].chance or found["hauler"].chance < 0.2:
		return "hauler chance %s, warden chance %s" % [found["hauler"].chance, found["warden"].chance]
	return ""
