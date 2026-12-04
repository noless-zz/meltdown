extends RefCounted

## Since the reactor is solid to ships (#1802), the bot pilot flies round an
## intact one instead of pressing against it (RUN-2, DEV-6, ARC-2): a leg that
## meets it is swapped for a point beside it, on the side the ship is on, the
## same every time; a clear leg and a destroyed reactor change nothing.

const BotFlankTest := preload("res://tests/test_bot_flank.gd")
const G2Level := preload("res://tests/test_m2_g2_level.gd")


func _flank(level: LevelDef) -> Array:
	var sim: Sim = Sim.new(1802, 1)
	sim.set_reactor(level.reactor.fresh_copy())
	return [sim, BotFlank.new(sim, level.union, LevelRoute.new(level))]


func test_a_clear_leg_is_kept() -> String:
	var level: LevelDef = BotFlankTest.box_level()
	var parts: Array = _flank(level)
	var flank: BotFlank = parts[1]
	var waypoint: Vector3 = Vector3(8, 0, -10)
	var got: Vector3 = flank.around_reactor(Vector3(8, 0, 0), waypoint, 1.0)
	if got != waypoint:
		return "a leg well clear of the reactor became %s" % got
	return ""


## Head on from the start at the drone behind the reactor: the point is off
## the leg, outside the reactor with room for the ship, held by the walls, and
## from it the straight way on to the drone no longer meets the reactor.
func test_a_blocked_leg_goes_round_the_reactor() -> String:
	var level: LevelDef = BotFlankTest.box_level()
	var parts: Array = _flank(level)
	var sim: Sim = parts[0]
	var flank: BotFlank = parts[1]
	var target: Vector3 = Vector3(0, 0, -30)
	var got: Vector3 = flank.around_reactor(Vector3.ZERO, target, 1.0)
	if got == target:
		return "the leg through the reactor was kept"
	var centre: Vector3 = sim.reactor.position()
	if got.distance_to(centre) < sim.reactor.radius() + 1.0 + BotFlank.DETOUR_CLEARANCE:
		return "the detour point %s is too near the reactor" % got
	if not level.union.holds(got, 1.0):
		return "the detour point %s is outside the walls" % got
	if Projectile.segment_entry(Vector3.ZERO, got, centre, sim.reactor.radius() + 1.0) >= 0.0:
		return "the way to the detour point %s meets the reactor" % got
	if flank.around_reactor(Vector3.ZERO, target, 1.0) != got:
		return "the same leg gave a different detour"
	return ""


## Already beside the reactor, the ship keeps to its own side.
func test_the_detour_keeps_the_ship_side() -> String:
	var level: LevelDef = BotFlankTest.box_level()
	var parts: Array = _flank(level)
	var flank: BotFlank = parts[1]
	var got: Vector3 = flank.around_reactor(Vector3(-2, 0, -8), Vector3(0, 0, -30), 1.0)
	if got.x >= 0.0:
		return "a ship on the -x side was sent to %s" % got
	return ""


func test_a_destroyed_reactor_changes_nothing() -> String:
	var level: LevelDef = BotFlankTest.box_level()
	var parts: Array = _flank(level)
	var sim: Sim = parts[0]
	var flank: BotFlank = parts[1]
	sim.reactor.apply_damage(sim.reactor.max_hull)
	var target: Vector3 = Vector3(0, 0, -30)
	if flank.around_reactor(Vector3.ZERO, target, 1.0) != target:
		return "a destroyed reactor still made the bot detour"
	return ""


## The bot that flanks the drone behind the reactor never grinds against it:
## a few bumps at most, never a ship held on its surface tick after tick.
func test_the_flank_flight_does_not_grind_on_the_reactor() -> String:
	var source: BotFlankTest.BotSource = BotFlankTest.BotSource.new()
	var level: LevelDef = BotFlankTest.box_level()
	var session: LocalSession = LocalSession.for_level(level, 0, source,
		LocalSession.load_tuning(BotFlankTest.SHIP_TUNING_PATH))
	session.sim.set_reactor(level.reactor.fresh_copy())
	source.bot = BotPilot.new(session.sim, 0, level)
	var contact_ticks: int = 0
	while G2Level.live_robots(session.sim) > 0 and session.sim.tick < BotFlankTest.BOX_TICK_LIMIT:
		session.advance(ShipState.TICK_DT)
		var ship: ShipState = session.sim.ships[0]
		if ship.position.distance_to(session.sim.reactor.position()) \
				< session.sim.reactor.radius() + ship.radius + 0.01:
			contact_ticks += 1
	if G2Level.live_robots(session.sim) > 0:
		return "the drone is still alive after %d ticks" % session.sim.tick
	if contact_ticks > 10:
		return "the ship touched the reactor on %d ticks" % contact_ticks
	return ""
