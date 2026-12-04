extends RefCounted

## The preset-1 bot aims by look-aim (#1805, CMB-8, CMF-6): it asks for the
## robot's lead point as its aim, fires once the guns are on it, and leaves the
## cone and the gimbal rate to the simulation, which reads them from
## `data/aim/look_aim.json` as it does for a pilot.

const SHIP: String = "res://data/ships/default_ship.json"
const ROBOTS: String = "res://data/robots/"
const Levels := preload("res://tests/bot_sweep_levels.gd")
const RECORDED_SEED: int = 3
const RECORDED_TICKS: int = 3000


## Feeds the session the bot's input and keeps every input it sent.
class RecordingSource extends ShipInputSource:
	var bot: BotPilot = null
	var sent: Array[ShipInput] = []

	func next_input(tick: int) -> ShipInput:
		var input: ShipInput = bot.next_input(tick) if bot != null else ShipInput.new()
		sent.append(input)
		return input


## An armed ship at the origin facing -z.
func _ship() -> ShipState:
	var sim: Sim = Sim.new(3, 1)
	sim.equip(LocalSession.load_tuning(SHIP).loadout)
	return sim.ships[0]


func _robot(id: String, position: Vector3) -> RobotState:
	var def: RobotDef = RobotDef.parse_json(FileAccess.get_file_as_string(ROBOTS + id + ".json"))
	return RobotState.new(def, position)


func test_the_aim_is_the_lead_point_in_ship_space() -> String:
	var ship: ShipState = _ship()
	ship.orientation = Basis(Vector3.UP, deg_to_rad(30.0))
	var robot: RobotState = _robot("drone", Vector3(-6.0, 2.0, -20.0))
	var out: ShipInput = BotLookAim.apply(ShipInput.new(), ship, robot, true)
	var wanted: Vector3i = ShipInput.aim_q_from(ship.orientation.transposed()
			* (robot.position - ship.position))
	if out.aim_q != wanted:
		return "aim %s, expected %s" % [out.aim_q, wanted]
	return ""


func test_it_fires_when_the_guns_are_on_the_robot_not_the_nose() -> String:
	var ship: ShipState = _ship()
	var robot: RobotState = _robot("drone", Vector3(-8.0, 0.0, -20.0))
	# Nose straight ahead, robot about 22 degrees left: inside the cone.
	if BotLookAim.apply(ShipInput.new(), ship, robot, true).fire_primary:
		return "fired with the guns still on the nose"
	ship.gun_direction = (robot.position - ship.position).normalized()
	if not BotLookAim.apply(ShipInput.new(), ship, robot, true).fire_primary:
		return "held fire with the guns on the robot"
	if BotAim.should_fire(ship, robot.position - ship.position):
		return "set-up: the nose alone would have fired"
	return ""


func test_out_of_sight_the_guns_go_back_to_the_nose() -> String:
	var ship: ShipState = _ship()
	var robot: RobotState = _robot("drone", Vector3(-8.0, 0.0, -20.0))
	var firing: ShipInput = ShipInput.new()
	firing.fire_primary = true
	firing.aim_q = Vector3i(-300, 0, -950)
	var out: ShipInput = BotLookAim.apply(firing, ship, robot, false)
	if out.aim_q != ShipInput.NOSE_AIM_Q:
		return "aim %s, expected the nose" % out.aim_q
	if not out.fire_primary:
		return "dropped a shot at the reactor with the guns on the nose"
	ship.gun_direction = Vector3(-0.4, 0.0, -1.0).normalized()
	if BotLookAim.apply(firing, ship, null, false).fire_primary:
		return "fired with the guns still off the nose"
	if not firing.fire_primary or firing.aim_q != Vector3i(-300, 0, -950):
		return "the bot's own input was changed"
	return ""


## A flight against robots: the bot turns its guns off the nose and shoots
## from there, the cone and rate are the shipped file's, and the guns never
## leave the cone.
func test_a_preset_one_flight_shoots_from_off_the_nose_within_the_cone() -> String:
	var levels: Levels = Levels.new(true)
	var level: LevelDef = levels.level_of(levels.generate(RECORDED_SEED))
	var source: RecordingSource = RecordingSource.new()
	var session: LocalSession = LocalSession.for_level(level, 0, source, levels.tuning)
	AimData.apply(session)
	source.bot = BotPilot.new(session.sim, 0, level)
	source.bot.preset_one = true
	var sim: Sim = session.sim
	var shipped: LookAim = AimData.load_look_aim(AimData.LOOK_AIM_PATH)
	if shipped == null or sim.look_aim.to_json() != shipped.to_json():
		return "the sim does not fly the shipped look-aim file"
	var off_nose_shots: int = 0
	var seen: Dictionary[int, bool] = {}
	while sim.outcome() == ExitRule.Outcome.RUNNING and sim.ships[0].hull > 0.0 \
			and sim.tick < RECORDED_TICKS:
		session.advance(ShipState.TICK_DT)
		var ship: ShipState = sim.ships[0]
		var edge: float = sim.look_aim.edge_half_angle(ship.gun_direction)
		if LookAim.NOSE.angle_to(ship.gun_direction) > edge + 1e-4:
			return "tick %d: guns %s outside the cone" % [sim.tick, ship.gun_direction]
		var nose: Vector3 = -ship.orientation.z.normalized()
		for shot: Projectile in sim.projectiles:
			if shot.owner_index != 0 or seen.has(shot.get_instance_id()):
				continue
			seen[shot.get_instance_id()] = true
			if nose.angle_to(shot.velocity) > deg_to_rad(2.0):
				off_nose_shots += 1
	var aimed_off: int = 0
	for input: ShipInput in source.sent:
		if input.aims_off_nose():
			aimed_off += 1
	if aimed_off == 0:
		return "the bot never aimed off the nose"
	if off_nose_shots == 0:
		return "no shot left from off the nose in %d ticks" % sim.tick
	return ""
