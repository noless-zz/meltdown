class_name CoopWatchFlight
extends RefCounted

## The flight a co-op pilot who is out watches in the m5 `coop_watch_frames` step
## (#3199, PRF-9, MP-1, ARC-2): four ships in the first level of a team's run, as a
## launch from the base builds it, with its robots.
##
## The inputs are worked out before anything is timed, on a sim of its own, and kept as
## a replay. A game then flies them for nothing, as real teammates' pilots cost a headset
## nothing, and every game of the step flies the same way, so their frames compare.
## They are not kept in a file, which a change to the generator would leave flying into
## rock.
##
## Each ship goes round the places of the level's robots, every ship beginning at another
## one, and fires in bursts. The ships are too tough to be lost on the way. The pilot who
## is out is out from the first tick.

const SHIPS: int = 4
## Hull and shield of each ship: the most `ShipTuning` allows.
const TOUGHNESS: float = 10000.0
const SPEED: float = 9.0
## A waypoint counts as reached this near.
const NEAR_M: float = 1.5
const THRUST_GAIN: float = 0.5
## A bend this near is flown at this many metres per second for each metre left.
const SLOW_GAIN: float = 2.0
const SLOWEST: float = 2.5
const TURN_GAIN: float = 1.5
## Of every `BURST_EVERY` ticks a ship fires for the first `BURST_TICKS`.
const BURST_EVERY: int = 90
const BURST_TICKS: int = 30
## A ship that has not reached its waypoint after this many ticks looks for another way.
const PATIENCE_TICKS: int = 300

## The level's path for `MainScene.use_level`.
var level_path: String = ""
## The inputs recorded so far.
var replay: Replay = null
var error: String = ""

var _sim: Sim = null
var _route: LevelRoute = null
var _goals: Array[Vector3] = []
## Per ship: the goal it flies to, the points on the way and the ticks since the last one.
var _goal: Array[int] = []
var _way: Array[Array] = []
var _since: Array[int] = []


## The first level of run `run_seed`, with ship `out` out of it. `error` says why there is none.
func _init(run_seed: int, out: int) -> void:
	var tuning: ShipTuning = SpawnLoader.load_tuning(LevelStart.SHIP_TUNING_PATH)
	tuning.max_hull = TOUGHNESS
	tuning.max_shield = TOUGHNESS
	var ships: Array[String] = []
	for ship: int in SHIPS:
		ships.append(ReplayShipLines.ship_text(tuning, tuning.loadout))
	var run: CoopRun = CoopRun.new(run_seed, true, CoopRun.levels_after(0))
	if not run.active():
		error = "run %d has no level" % run_seed
		return
	var launch: CoopLaunch = CoopLaunch.new(run_seed, run.state.current_level_seed(), ships,
		run.state.plan.level_count())
	var flight: CoopFlight = CoopFlight.joining(launch, "127.0.0.1", [] as Array[int])
	var problem: Array[String] = []
	replay = flight.level_terms().header(launch, problem)
	level_path = flight.level_path()
	var level: LevelDef = LevelSwitch.load_level(level_path)
	if replay == null or level == null or level.error != "" or replay.robots.is_empty():
		error = "no level with robots for run %d: %s" % [run_seed, problem]
		return
	_sim = replay.run()
	_sim.ships[out].escaped = true
	_route = LevelRoute.new(level)
	for robot: RobotState in _sim.robots:
		_goals.append(robot.position)
	for ship: int in SHIPS:
		_goal.append(ship * _goals.size() / SHIPS)
		_way.append([])
		_since.append(0)


## Records up to `count` more ticks, no further than `last`. True once there.
func record(count: int, last: int) -> bool:
	for step: int in count:
		if replay.frames.size() >= last:
			break
		var inputs: Array[ShipInput] = []
		for ship: int in SHIPS:
			inputs.append(ShipInput.new() if _sim.ships[ship].escaped else _input(ship))
		_sim.step(inputs)
		replay.add_tick(inputs)
	return replay.frames.size() >= last


## Where ship `ship` is after the ticks recorded.
func place(ship: int) -> Vector3:
	return _sim.ships[ship].position


func robots_left() -> int:
	return _sim.robots.size()


func _input(ship: int) -> ShipInput:
	var state: ShipState = _sim.ships[ship]
	var way: Array = _way[ship]
	_since[ship] += 1
	if not way.is_empty() and state.position.distance_to(way[0]) < NEAR_M:
		way.pop_front()
		_since[ship] = 0
	if way.is_empty() or _since[ship] > PATIENCE_TICKS:
		_goal[ship] = (_goal[ship] + 1) % _goals.size()
		_since[ship] = 0
		way.assign(_route.waypoints(state.position, _goals[_goal[ship]], state.radius))
	var offset: Vector3 = way[0] - state.position
	var distance: float = offset.length()
	var wanted: Vector3 = offset / maxf(distance, 0.01) * clampf(distance * SLOW_GAIN, SLOWEST, SPEED)
	var to_ship: Basis = state.orientation.transposed()
	var ahead: Vector3 = (to_ship * offset).normalized()
	# Forward is -z: up on the nose turns about +x, left about +y.
	var turn: Vector3 = Vector3(ahead.y, -ahead.x, 0.0) * TURN_GAIN
	if ahead.z > 0.0 and Vector2(ahead.x, ahead.y).length() < 0.5:
		turn = Vector3(0.0, 1.0, 0.0)  # Straight behind there is no nearer side.
	var input: ShipInput = ShipInput.from_floats(to_ship * ((wanted - state.velocity) * THRUST_GAIN).limit_length(1.0),
		turn.limit_length(1.0))
	input.fire_primary = _sim.tick % BURST_EVERY < BURST_TICKS
	return input
