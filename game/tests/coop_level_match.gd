class_name CoopLevelMatch
extends RefCounted

## What the co-op tests hold a level to (#3019, COOP-1, MP-2): `of` compares the
## level a headset draws with every sim of its game, and `robots_problem`
## compares a sim's robots with what `data/run/coop.json` gives for its ships,
## read here from the file itself and placed by a plan scaled here.


## "" when `flight`'s level, drawn from `level_path`, has the walls, robots,
## debris, miners and pickups each of its sims starts with.
static func of(flight: CoopFlight) -> String:
	var side: String = "ship %d" % flight.coop.client.own_ship
	var source: String = SeedSource.for_ships(flight.coop_run.level_source(), flight.ships.size())
	if flight.level_path() != source:
		return "%s flies %s, the run %s" % [side, flight.level_path(), source]
	var level: LevelDef = LevelSwitch.load_level(source)
	var drawn: LocalSession = LocalSession.for_level(level)
	RunLevelRules.load_files().install(drawn, level)
	var sims: Array[Sim] = [flight.coop.client.sim, flight.coop.sim()]
	if flight.is_host():
		sims.append(flight.coop.host.sim)
	for sim: Sim in sims:
		var problem: String = differs(drawn.sim, sim)
		if problem == "":
			problem = robots_problem(flight, sim)
		if problem != "":
			return "%s, level %d: %s" % [side, flight.level_index + 1, problem]
	return ""


## "" when `flown` starts with what `drawn` has. Robots are compared by type
## alone once the game runs, for they fly; `robots_problem` checks their places.
static func differs(drawn: Sim, flown: Sim) -> String:
	if _walls(drawn) != _walls(flown):
		return "the drawn walls are not the flown ones"
	var types: Array = [drawn, flown].map(func(sim: Sim) -> Array:
		return sim.robots.map(func(robot: RobotState) -> String: return robot.def.id))
	if types[0] != types[1]:
		return "draws the robots %s, flies %s" % types
	var debris: Array = [drawn, flown].map(func(sim: Sim) -> String:
		return "" if sim.debris == null else sim.debris.to_json())
	if debris[0] != debris[1]:
		return "the drawn debris is not the flown debris"
	if drawn.rescue.trapped != flown.rescue.trapped:
		return "draws miners at %s, flies %s" % [drawn.rescue.trapped, flown.rescue.trapped]
	if drawn.salvage.size() != flown.salvage.size() or drawn.components.size() != flown.components.size():
		return "the drawn pickups are not the flown ones"
	return ""


## "" when `sim` has the robots the file gives `flight`'s number of ships on top
## of the shaft's own scale, each with its hull scaled once.
static func robots_problem(flight: CoopFlight, sim: Sim) -> String:
	var source: String = flight.level_path()
	return robots_of(sim, SeedSource.seed_of(source), SeedSource.robot_scale_of(source), SeedSource.depth_of(source),
		flight.ships.size())


static func robots_of(sim: Sim, level_seed: int, shaft_scale: float, depth: int, ships: int) -> String:
	var file: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SeedLevel.COOP_FILE))
	var inputs: SeedLevel = SeedLevel.load_inputs()
	var generator: MineGenerator = inputs.generate(level_seed)
	var plan: RobotPlan = inputs.robot_plan.for_depth(depth).scaled(
		shaft_scale * float(file["robot_count"][ships - 1]), generator.placements.size(), shaft_scale)
	var want: Array[RobotSpawn] = generator.to_level_def(inputs.reactor_plan, inputs.tuning.radius, plan,
		inputs.debris_plan, inputs.miner_plan).robots.spawns
	if sim.robots.size() != want.size():
		return "%d robots for %d ships, the file gives %d" % [sim.robots.size(), ships, want.size()]
	for index: int in want.size():
		var robot: RobotState = sim.robots[index]
		var def: RobotDef = RobotDef.parse_json(FileAccess.get_file_as_string("%s%s.json" % [
			SeedLevel.ROBOTS_DIR, want[index].id]))
		var hull: float = roundf(def.hull * float(file["robot_health"][ships - 1]))
		if robot.def.hull != hull:
			return "robot %d (%s) has hull %s for %d ships, the file gives %s" % [index, want[index].id,
				robot.def.hull, ships, hull]
		if sim.tick == 0 and robot.position != want[index].position():
			return "robot %d starts at %s, the plan places it at %s" % [index, robot.position, want[index].position()]
	return ""


static func _walls(sim: Sim) -> Array[Vector3i]:
	var corners: Array[Vector3i] = []
	for box: BoxBounds in sim.walls.boxes:
		corners.append(SessionSnapshots.to_mm(box.min_corner))
		corners.append(SessionSnapshots.to_mm(box.max_corner))
	return corners
