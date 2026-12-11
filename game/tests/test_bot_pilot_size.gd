extends RefCounted

## Keeps `net/bot_pilot.gd` under 260 lines (#2125), since bots learn each new
## weapon and robot there (M7), and checks that the constants, fields and
## queries moved to `BotPilotSight` are still reached through `BotPilot`. A
## file of its own so `test_bot_pilot.gd` keeps its tests as they were.

const MAX_LINES: int = 260
const PATH: String = "res://net/bot_pilot.gd"
const SHIP: String = "res://data/ships/default_ship.json"
const DRONE: String = "res://data/robots/drone.json"
const WEAPONS: String = "res://data/weapons/"


func test_bot_pilot_stays_under_260_lines() -> String:
	var text: String = FileAccess.get_file_as_string(PATH)
	if text == "":
		return "could not read %s" % PATH
	var lines: int = text.split("\n").size()
	if text.ends_with("\n"):
		lines -= 1
	if lines > MAX_LINES:
		return "%s is %d lines, over %d" % [PATH, lines, MAX_LINES]
	return ""


func test_bot_pilot_still_answers_for_what_it_sees() -> String:
	var sim: Sim = Sim.new(17, 1)
	sim.equip(LocalSession.load_tuning(SHIP).loadout)
	var def: RobotDef = RobotDef.parse_json(FileAccess.get_file_as_string(DRONE))
	var weapon: WeaponDef = WeaponDef.parse_json(
		FileAccess.get_file_as_string(WEAPONS + def.weapon + ".json"))
	sim.spawn_robot(def, Vector3(0.0, 0.0, -30.0), Basis.IDENTITY, weapon)
	var bot: BotPilot = BotPilot.new(sim, 0)
	if not (bot is BotPilotSight):
		return "BotPilot no longer extends BotPilotSight"
	if BotPilot.ENGAGE_DISTANCE != 15.0 or BotPilot.ROUTE_SPEED != 10.0 \
			or BotPilot.CORNER_SPEED != 3.0:
		return "BotPilot's tuning constants are not reached through BotPilot"
	if BotPilot.FIRE_CONE_HALF_ANGLE_DEG != BotAim.FIRE_CONE_HALF_ANGLE_DEG \
			or BotPilot.RETREAT_SHIELD != BotFallback.RETREAT_SHIELD:
		return "BotPilot's forwarded constants no longer match their owners"
	if bot.preset_one:
		return "a new bot starts in preset-1 mode"
	if bot.nearest_robot(Vector3.ZERO) != sim.robots[0]:
		return "nearest_robot is not reached through BotPilot"
	var ship: ShipState = sim.ships[0]
	var offset: Vector3 = sim.robots[0].position - ship.position
	if BotPilot.should_fire(ship, offset) != BotAim.should_fire(ship, offset):
		return "should_fire is not reached through BotPilot"
	if BotPilot.turn_towards(Vector3(0.0, 0.0, -1.0)) != BotAim.turn_towards(Vector3(0.0, 0.0, -1.0)):
		return "turn_towards is not reached through BotPilot"
	return ""
