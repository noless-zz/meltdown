extends RefCounted

## The bot flies past debris that fills only the middle of an opening (#3008,
## RUN-4, GEN-3, DEV-3): it used to hover in front of the rock until the
## countdown ended, since its route went through the opening's centre.

const SHIP_TUNING_PATH: String = "res://data/ships/default_ship.json"
const SHIP_RADIUS: float = 1.0
## A start room (box 0), a short corridor to the reactor room (1, then 2) and a
## longer way round (3, 4), as in `test_bot_escape_debris.gd`. `%s` is the debris.
const TWO_ROUTE_LEVEL: String = """{
	"boxes": [
		{"min": [-10.0, -6.0, -10.0], "max": [10.0, 6.0, 10.0]},
		{"min": [-4.0, -4.0, -60.0], "max": [4.0, 4.0, -6.0]},
		{"min": [-10.0, -6.0, -120.0], "max": [30.0, 6.0, -56.0]},
		{"min": [6.0, -6.0, -10.0], "max": [30.0, 6.0, 10.0]},
		{"min": [22.0, -6.0, -60.0], "max": [30.0, 6.0, -6.0]}
	],
	"start": {"position": [0.0, 0.0, 0.0], "facing": [0.0, 0.0, -1.0]},
	"robots": [],
	"reactor": {"position": [20, 0, -100], "radius": 2, "hull": 40, "meltdown_seconds": 60},
	"debris": [%s]
}"""
## Leaves a ship room in the opening's corners.
const HALF_ROCK: String = '{"position": [0.0, 0.0, -8.0], "radius": 2.5, "after_seconds": 0.5}'
## Stands in the corridor with its middle past the end of the ship's way through the
## opening (`OpeningWay`, z -11.85): `OpeningClearance` calls the opening open, but no
## straight line past the whole rock has room for the ship. Until #3099 a rock
## 2.45 m further forward did that too.
const TIGHT_ROCK: String = '{"position": [0.0, 0.0, -13.0], "radius": 2.85, "after_seconds": 0.5}'
## Two rooms joined by a box so short that one rock fills both its openings.
const SHORT_BOX_LEVEL: String = """{
	"boxes": [
		{"min": [-10.0, -6.0, -10.0], "max": [10.0, 6.0, 10.0]},
		{"min": [-4.0, -4.0, -13.0], "max": [4.0, 4.0, -7.0]},
		{"min": [-10.0, -6.0, -60.0], "max": [10.0, 6.0, -10.0]}
	],
	"start": {"position": [0.0, 0.0, 0.0], "facing": [0.0, 0.0, -1.0]},
	"robots": [],
	"reactor": {"position": [0, 0, -50], "radius": 2, "hull": 40, "meltdown_seconds": 60},
	"debris": [{"position": [0.0, 0.0, -10.0], "radius": 2.5, "after_seconds": 0.5}]
}"""
## A room of two halves set off sideways (boxes 2 and 3), as the generator lays them,
## with a rock beside the bend: a ship out of the opening between the halves is level
## with the rock, and a straight line on to the corridor (1) runs into it. Level
## seeds 99, 126, 149, 170 and 193 have this place.
const BENT_ROOM_LEVEL: String = """{
	"boxes": [
		{"min": [0.0, -6.0, -38.0], "max": [24.0, 6.0, -17.0]},
		{"min": [8.0, -4.0, -20.0], "max": [16.0, 4.0, 3.0]},
		{"min": [2.0, -5.0, 0.0], "max": [17.0, 5.0, 22.0]},
		{"min": [-5.0, -5.0, 16.0], "max": [10.0, 5.0, 40.0]},
		{"min": [-35.0, -5.0, 30.0], "max": [-2.0, 5.0, 40.0]}
	],
	"start": {"position": [12.0, 0.0, -28.0], "facing": [0.0, 0.0, 1.0]},
	"robots": [],
	"reactor": {"position": [-30, 0, 35], "radius": 2, "hull": 40, "meltdown_seconds": 60},
	"debris": [{"position": [9.5, 0.0, 11.0], "radius": 2.754, "after_seconds": 0.5}]
}"""
## The ship passes that rock at 1.4 m; without `LevelRouteGaps.way_out` it strikes it.
const BENT_ROOM_CLEAR_M: float = 0.5
const START_ROOM: int = 0
const CORRIDOR: int = 1
const REACTOR_ROOM: int = 2
const FAR_POINT: Vector3 = Vector3(20.0, 0.0, -100.0)
## The long way's far side: past this x the ship is in box 4.
const LONG_WAY_X: float = 22.0
const TICK_LIMIT: int = 12000
## The level seeds the fault was seen on (#2962), and how long the ship waits by
## the reactor, 20 s, for the debris to come down first.
const HUNG_SEEDS: Array[int] = [20, 26, 31]
const WAIT_TICKS: int = 1200


## The bot, except that it does nothing for `wait` ticks once the reactor is gone.
class WaitingSource extends ShipInputSource:
	var bot: BotPilot = null
	var sim: Sim = null
	var wait: int = 0
	var _leaves_at: int = -1

	func next_input(tick: int) -> ShipInput:
		if bot == null:
			return ShipInput.new()
		if sim.reactor.destroyed and _leaves_at < 0:
			_leaves_at = tick + wait
		return ShipInput.new() if tick < _leaves_at else bot.next_input(tick)


class Flight extends RefCounted:
	var sim: Sim = null
	## Closest the hull came to a solid rock, metres.
	var closest: float = INF
	var took_long_way: bool = false

	## "" when the ship escaped.
	func escaped() -> String:
		if sim.outcome() == ExitRule.Outcome.ESCAPED:
			return ""
		return "outcome %s at tick %d, ship at %v" % [ExitRule.Outcome.keys()[sim.outcome()], sim.tick,
			sim.ships[0].position]


static func _fly(level: LevelDef, wait: int = 0) -> Flight:
	var source: WaitingSource = WaitingSource.new()
	var session: LocalSession = LocalSession.for_level(level, 0, source,
		LocalSession.load_tuning(SHIP_TUNING_PATH))
	var sim: Sim = session.sim
	source.sim = sim
	source.wait = wait
	source.bot = BotPilot.new(sim, 0, level)
	var flight: Flight = Flight.new()
	flight.sim = sim
	while sim.outcome() == ExitRule.Outcome.RUNNING and sim.ships[0].hull > 0.0 \
			and sim.tick < TICK_LIMIT:
		session.advance(ShipState.TICK_DT)
		var ship: ShipState = sim.ships[0]
		flight.took_long_way = flight.took_long_way or ship.position.x > LONG_WAY_X
		for index: int in sim.debris.size():
			if sim.debris.is_solid(index) and not sim.debris.is_box(index):
				flight.closest = minf(flight.closest, ship.position.distance_to(
					sim.debris.position(index)) - ship.radius - sim.debris.radius(index))
	return flight


static func _two_routes(rock: String) -> LevelDef:
	return LevelDef.parse_json(TWO_ROUTE_LEVEL % rock)


## The route of `level` with all its debris down.
static func _route(level: LevelDef) -> LevelRoute:
	var debris: MeltdownDebris = level.debris.fresh_copy()
	for index: int in debris.size():
		debris.elapsed_ticks = maxi(debris.elapsed_ticks, debris.after_ticks[index])
	var route: LevelRoute = LevelRoute.new(level)
	route.close_blocked(debris, SHIP_RADIUS)
	return route


func test_the_line_past_a_rock_touches_neither_rock_nor_lips() -> String:
	var level: LevelDef = _two_routes(HALF_ROCK)
	if level.error != "":
		return level.error
	var route: LevelRoute = _route(level)
	if route.is_closed(START_ROOM, CORRIDOR):
		return "the rock closed the opening; the test needs it open"
	var gap: LevelRouteGap = route.gap_between(CORRIDOR, START_ROOM)
	if gap == null or not gap.passable():
		return "no way past the rock was found"
	if route.gap_between(CORRIDOR, REACTOR_ROOM) != null:
		return "the opening without a rock got a gap"
	var line: Array[Vector3] = gap.points(true)
	var rock: Vector3 = Vector3(0.0, 0.0, -8.0)
	var lips: LevelLips = LevelLips.build(level.union)
	for step: int in 101:
		var at: Vector3 = line[0].lerp(line[2], step / 100.0)
		if at.distance_to(rock) < SHIP_RADIUS + 2.5:
			return "the line meets the rock at %v" % at
		for index: int in lips.size():
			if at.distance_to(at.clamp(lips.lows[index], lips.highs[index])) < SHIP_RADIUS:
				return "the line meets a lip at %v" % at
	return ""


func test_the_bot_flies_past_a_rock_that_leaves_room() -> String:
	var flight: Flight = _fly(_two_routes(HALF_ROCK))
	if flight.escaped() != "":
		return flight.escaped()
	if flight.took_long_way:
		return "the ship went the long way round"
	if flight.closest == INF or flight.closest <= 0.0 or flight.closest > 1.0:
		return "the ship passed the rock at %.3f m; expected close by and untouched" % flight.closest
	return ""


func test_the_bot_goes_round_where_its_ship_does_not_fit() -> String:
	var level: LevelDef = _two_routes(TIGHT_ROCK)
	var route: LevelRoute = _route(level)
	if route.is_closed(START_ROOM, CORRIDOR):
		return "the rock closed the opening; the test needs it to count as open"
	if route.gap_between(START_ROOM, CORRIDOR) == null or route.gap_between(START_ROOM, CORRIDOR).passable():
		return "the ship should not fit past this rock"
	var chain: Array[int] = route.chain(FAR_POINT, Vector3.ZERO, SHIP_RADIUS)
	if chain != [REACTOR_ROOM, 4, 3, START_ROOM]:
		return "the chain is %s" % [chain]
	var flight: Flight = _fly(level)
	if flight.escaped() != "":
		return flight.escaped()
	return "" if flight.took_long_way else "the ship did not go the long way round"


func test_a_tight_opening_is_used_when_there_is_no_other_way() -> String:
	var level: LevelDef = _two_routes(TIGHT_ROCK)
	var blocked: String = '{"position": [26, 0, -30], "size": [8, 12, 1], "after_seconds": 0.5}'
	level.debris = MeltdownDebris.parse_json("[%s, %s]" % [TIGHT_ROCK, blocked])
	if level.debris.error != "":
		return level.debris.error
	var chain: Array[int] = _route(level).chain(FAR_POINT, Vector3.ZERO, SHIP_RADIUS)
	return "" if chain == [REACTOR_ROOM, CORRIDOR, START_ROOM] else "the chain is %s" % [chain]


func test_one_rock_in_both_openings_of_a_short_box_does_not_turn_the_ship_back() -> String:
	var level: LevelDef = LevelDef.parse_json(SHORT_BOX_LEVEL)
	if level.error != "":
		return level.error
	var route: LevelRoute = _route(level)
	if route.gap_between(0, 1) == null or route.gap_between(1, 2) == null:
		return "the rock should stand in both openings"
	return _fly(level).escaped()


func test_a_ship_in_a_gap_does_not_turn_off_into_the_rock() -> String:
	var level: LevelDef = LevelDef.parse_json(BENT_ROOM_LEVEL)
	if level.error != "":
		return level.error
	if _route(level).gap_between(2, 3) == null:
		return "the rock should stand in the way through the bend"
	var flight: Flight = _fly(level)
	if flight.escaped() != "":
		return flight.escaped()
	if flight.closest == INF or flight.closest < BENT_ROOM_CLEAR_M:
		return "the ship passed the rock at %.3f m; it turned off before it was clear" % flight.closest
	return ""


func test_the_seeds_that_hung_are_flown_to_the_exit() -> String:
	for level_seed: int in HUNG_SEEDS:
		var level: LevelDef = SeedLevel.load_level(level_seed)
		# The debris is what is tested; robots only decide whether the ship lives.
		level.robots = RobotSpawnList.new()
		var flight: Flight = _fly(level, WAIT_TICKS)
		if flight.escaped() != "":
			return "seed %d: %s" % [level_seed, flight.escaped()]
	return ""
