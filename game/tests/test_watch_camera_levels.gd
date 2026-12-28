extends RefCounted

## The watching camera on generated levels (#3195, MP-10, GEN-5, RUN-4): the bot
## flies in, destroys the reactor and escapes past the falling debris, and on
## every tick of it the camera of each view is out of rock with nothing solid
## between it and the ship. The checks ask the core's own unshrunk shapes.

const Levels := preload("res://tests/bot_sweep_levels.gd")
const Sweep := preload("res://tests/bot_escape_sweep.gd")
const FIRST_SEED: int = 1
const SEEDS: int = 20
## The camera keeps `clearance_m` from walls; this much of it is held here.
const WALL_GAP_M: float = 0.2
## Rounding allowed on one tick's turn: 32-bit angles are that coarse.
const TURN_SLACK_DEG: float = 0.1


## What one level's flight showed.
class Seen extends RefCounted:
	var problem: String = ""
	var escaped: bool = false
	var solid_debris: bool = false
	var ticks: int = 0
	## Ticks on which a camera at its full distance would have broken a rule.
	var pushed_in: int = 0
	## Ticks with the behind camera nearer to the ship's middle than 1.5 m.
	var close: int = 0


## What is wrong with a camera at `eye` that watches a ship at `ship`, or "".
static func _wrong(sim: Sim, ship: Vector3, eye: Vector3) -> String:
	if not sim.walls.holds(eye, WALL_GAP_M):
		return "is in rock"
	if not LineOfSight.clear(sim.walls, ship, eye):
		return "has a wall before the ship"
	if sim.debris != null and sim.debris.segment_entry(ship, eye) >= 0.0:
		return "has debris before the ship"
	if sim.lips.segment_entry(ship, eye) >= 0.0:
		return "has a lip before the ship"
	if sim.reactor.segment_entry(ship, eye) >= 0.0:
		return "has the reactor before the ship"
	return ""


static func _fly(levels: Levels, level_seed: int) -> Seen:
	var seen: Seen = Seen.new()
	var level: LevelDef = levels.level_of(levels.generate(level_seed))
	if level.debris != null:
		# The bot is out before most of it falls; here all of it that the route
		# guard lets fall is down for the whole way out.
		level.debris.after_ticks.fill(1)
	var source: Sweep.BotSource = Sweep.BotSource.new()
	var session: LocalSession = LocalSession.for_level(level, 0, source, levels.tuning)
	source.bot = BotPilot.new(session.sim, 0, level)
	var sim: Sim = session.sim
	var look: Dictionary = WatchCameraLook.load_file()
	var room: WatchCameraRoom = WatchCameraRoom.new(sim.walls, sim.lips, sim.debris, sim.reactor, look["clearance_m"])
	var cameras: Dictionary[String, WatchCamera] = {}
	for view: String in WatchCameraLook.VIEWS:
		cameras[view] = WatchCamera.new(look)
	var offset: Vector3 = look["views"][WatchCameraLook.BEHIND]["offset_m"]
	var most_deg: float = float(look["turn_deg_per_s"]) * ShipState.TICK_DT + TURN_SLACK_DEG
	var before: Quaternion = Quaternion.IDENTITY
	while sim.outcome() == ExitRule.Outcome.RUNNING and sim.ships[0].hull > 0.0 and sim.tick < Sweep.TICK_LIMIT:
		session.advance(ShipState.TICK_DT)
		var ship: ShipState = sim.ships[0]
		var pose: Transform3D = Transform3D(ship.orientation, ship.position)
		for view: String in cameras:
			var eye: Transform3D = cameras[view].follow(room, 0, pose, view, ShipState.TICK_DT)
			var wrong: String = _wrong(sim, ship.position, eye.origin)
			if wrong != "":
				seen.problem = "seed %d tick %d: the camera %s at %s %s, ship at %s" % [
						level_seed, sim.tick, view, eye.origin, wrong, ship.position]
				return seen
			if view != WatchCameraLook.BEHIND:
				continue
			var turn: Quaternion = eye.basis.get_rotation_quaternion()
			var turned_deg: float = rad_to_deg(before.angle_to(turn))
			if seen.ticks > 0 and turned_deg > most_deg:
				seen.problem = "seed %d tick %d: turned %.2f degrees in a tick" % [level_seed, sim.tick, turned_deg]
				return seen
			before = turn
			var tail: Vector3 = ship.position + Basis.looking_at(-ship.orientation.z, ship.orientation.y) * offset
			seen.pushed_in += 1 if _wrong(sim, ship.position, tail) != "" else 0
			seen.close += 1 if cameras[view].distance() < 1.5 else 0
		seen.ticks += 1
	seen.escaped = sim.outcome() == ExitRule.Outcome.ESCAPED
	for index: int in sim.debris.size() if sim.debris != null else 0:
		seen.solid_debris = seen.solid_debris or sim.debris.is_solid(index)
	return seen


func test_no_view_is_ever_in_rock_or_hides_the_ship_on_generated_levels() -> String:
	var levels: Levels = Levels.new(false, true)
	if levels.broken() != "":
		return levels.broken()
	var escaped: int = 0
	var with_debris: int = 0
	var ticks: int = 0
	var pushed_in: int = 0
	var close: int = 0
	for level_seed: int in range(FIRST_SEED, FIRST_SEED + SEEDS):
		var seen: Seen = _fly(levels, level_seed)
		if seen.problem != "":
			return seen.problem
		escaped += 1 if seen.escaped else 0
		with_debris += 1 if seen.solid_debris else 0
		ticks += seen.ticks
		pushed_in += seen.pushed_in
		close += seen.close
	print("  %d levels, %d escaped, %d with solid debris, %d ticks: pushed in on %d, under 1.5 m on %d" % [
			SEEDS, escaped, with_debris, ticks, pushed_in, close])
	# Without these the flights would prove nothing about the escape, debris or walls.
	if escaped < SEEDS - 1 or with_debris * 2 < SEEDS:
		return "only %d escaped and %d had debris down" % [escaped, with_debris]
	if pushed_in == 0:
		return "no flight ever had a wall behind the ship"
	return ""
