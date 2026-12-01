class_name ComponentSources
extends RefCounted

## Where each component kind comes from in a generated run, and from which
## depth (#1540, CRF-1, CRF-3, CRF-7): the one pure answer the data test
## ("every upgrade can be crafted") and the Workbench's "drops from" line
## (#1559) both read. A kind has a source when a robot type the generator
## places drops it, or when the reactor grants it.
##
## Built from parsed data, never from files (ARC-1): the robot types, the
## first run depth the generator places each type at (`RobotPlan.first_level_by_id`;
## a type missing from it is never placed and so is no source), and the
## reactor's grant (`ComponentPickup.reactor_grant`, null for none), and the
## ids to `skip`: repair kinds (#1601), which are spent when taken and never
## banked. Nothing here names a robot or a kind (ARC-4).

## Every source by component id, each list sorted by first level, then robots
## by id, then the reactor.
var _by_kind: Dictionary[String, Array] = {}


static func build(robots: Array[RobotDef], first_levels: Dictionary[String, int],
		grant: ReactorGrant = null, skip: Array = []) -> ComponentSources:
	var sources: ComponentSources = ComponentSources.new()
	var ordered: Array[RobotDef] = robots.duplicate()
	ordered.sort_custom(func(a: RobotDef, b: RobotDef) -> bool: return a.id < b.id)
	for robot: RobotDef in ordered:
		if not first_levels.has(robot.id):
			continue
		for drop: ComponentDrop in robot.components:
			if skip.has(drop.id):
				continue
			var source: ComponentSource = ComponentSource.new()
			source.robot_id = robot.id
			source.robot_name = robot.display_name
			source.first_level = first_levels[robot.id]
			source.chance = drop.chance
			source.count_min = drop.count_min
			source.count_max = drop.count_max
			sources._add(drop.id, source)
	if grant != null:
		var source: ComponentSource = ComponentSource.new()
		source.kind = ComponentSource.REACTOR
		source.first_level = grant.first_level
		source.count_min = grant.count
		source.count_max = grant.count
		source.per_level = grant.per_level
		sources._add(grant.id, source)
	for id: String in sources._by_kind:
		# A stable order: the lists were filled robots first, in id order.
		var listed: Array = sources._by_kind[id]
		var sorted: Array = []
		var levels: Array[int] = []
		for source: ComponentSource in listed:
			if not levels.has(source.first_level):
				levels.append(source.first_level)
		levels.sort()
		for level: int in levels:
			for source: ComponentSource in listed:
				if source.first_level == level:
					sorted.append(source)
		sources._by_kind[id] = sorted
	return sources


## The sources of component `id`, shallowest first; empty when nothing in a
## run gives it.
func of(id: String) -> Array[ComponentSource]:
	var found: Array[ComponentSource] = []
	found.assign(_by_kind.get(id, []))
	return found


## The shallowest run depth component `id` can be had at; 0 when nothing in a
## run gives it.
func first_level_of(id: String) -> int:
	var found: Array[ComponentSource] = of(id)
	return found[0].first_level if not found.is_empty() else 0


## The sources of component `id` a level of run depth `depth` has.
func at_depth(id: String, depth: int) -> Array[ComponentSource]:
	var found: Array[ComponentSource] = []
	for source: ComponentSource in of(id):
		if source.first_level <= depth:
			found.append(source)
	return found


## Every component id with a source, sorted.
func kinds() -> Array[String]:
	var ids: Array[String] = []
	ids.assign(_by_kind.keys())
	ids.sort()
	return ids


func _add(id: String, source: ComponentSource) -> void:
	var listed: Array = _by_kind.get(id, [])
	listed.append(source)
	_by_kind[id] = listed
