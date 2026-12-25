class_name CoopLostPilotFlight
extends RefCounted

## A host and a joiner over 127.0.0.1 on a level where one of them loses the
## ship twice (#2998, COOP-3, COOP-4, MP-1), for `test_coop_flow_lost_pilot.gd`.
## The level is one room. The lost pilot's ship breaks on one wall hit and only
## ever flies at the wall; the teammate tows its pod home once, and after the
## second loss, which leaves no pod, waits a while, shoots the reactor and flies
## out. Each side has its session and its end screens, as the scene has them, and
## presses the restart button every other frame. The team's run is a real one, so
## `pair.move_on` takes both to its next level.

const RUN_SEED: int = 2998
const SHIP_FILE: String = "res://data/ships/default_ship.json"
const WEAPON_DIR: String = "res://data/weapons/"
const POD_FILE: String = "res://data/coop/pod.json"
const ROOM_MIN_MM: Vector3i = Vector3i(-10000, -10000, -100000)
const ROOM_MAX_MM: Vector3i = Vector3i(10000, 10000, 3000)
## 15 m ahead of the guns of a ship at the origin, which nobody ever turns.
const REACTOR_JSON: String = '{"position": [0, 0, -15], "radius": 2, "hull": 1,' \
	+ ' "meltdown_seconds": 60, "exit_radius": 2}'
## Something to bank: the reactor grants it at once, at any depth.
const COMPONENTS_JSON: String = '{"pickup_reach": 2.5, "reactor_grant":' \
	+ ' {"id": "core_glass", "first_level": 1, "count": 2, "per_level": 0}}'
const REPAIR_MM: Vector3i = Vector3i(0, 5000, 0)
const IRIS_FRONT: Vector3 = Vector3(0, 0, 1.5)
## From the second loss until the teammate goes for the reactor: longer than the
## end screen's hold, so a prompt that comes back would show and be pressed.
const LINGER_TICKS: int = 300
const CONNECT_TRIES: int = 3000


## Flies at the wall on its own side of the room, always.
class Faller extends ShipInputSource:
	var side: float = 1.0

	func next_input(_tick: int) -> ShipInput:
		return ShipInput.from_floats(Vector3(side, 0.0, 0.0), Vector3.ZERO)


## Tows ship `lost`'s pod home, then ends the level alone.
class Teammate extends ShipInputSource:
	var sim: Sim = null
	var own: int = 0
	var lost: int = 1
	var _alone: int = 0

	func next_input(_tick: int) -> ShipInput:
		var ship: ShipState = sim.ships[own]
		if sim.reactor.destroyed:
			return _steer(ship, IRIS_FRONT)
		if not sim.pods.pods.is_empty():
			var pod: EscapePod = sim.pods.pods[0]
			return _steer(ship, pod.position if pod.towed_by < 0 else sim.pods.repair_point)
		_alone = _alone + 1 if sim.pods.ejected[lost] and sim.ships[lost].is_destroyed() else 0
		return _steer(ship, Vector3.ZERO, _alone > LINGER_TICKS)

	static func _steer(ship: ShipState, target: Vector3, firing: bool = false) -> ShipInput:
		var push: Vector3 = ((target - ship.position) * 0.6 - ship.velocity * 0.8).limit_length(1.0)
		return ShipInput.new(Vector3i((push * 1000.0).round()), Vector3i.ZERO, false, false, firing)


var pair: AcceptanceCoopRunPair = AcceptanceCoopRunPair.new()
## By ship: 0 is the host.
var flights: Array[CoopFlight] = []
var sessions: Array[LocalSession] = []
var screens: Array[DestroyedWiring] = []
var lost: int = 0

var _recentre: HeadRecentre = HeadRecentre.new()
var _frames: int = 0


## Starts the level with the host and the joiner in it. Empty, or what went wrong.
func start(p_lost: int) -> String:
	lost = p_lost
	var ships: Array[String] = [AcceptanceCoopRunPair._ship(), AcceptanceCoopRunPair._ship()]
	var host: CoopFlight = CoopFlight.new()
	host.run_seed = RUN_SEED
	host.coop_run = CoopRun.new(RUN_SEED, true)
	host.level_seed = host.coop_run.state.current_level_seed()
	host.ships = ships
	host.coop = HostedCoop.new()
	var joiner: CoopFlight = CoopFlight.joining(CoopLaunch.new(RUN_SEED, host.level_seed, ships), "127.0.0.1", [])
	joiner.coop_run = CoopRun.new(RUN_SEED, false)
	joiner.coop = HostedCoop.new()
	pair.host = host
	pair.bot = joiner
	flights = [host, joiner]
	var pilots: Array[ShipInputSource] = [_pilot(0), _pilot(1)]
	var problem: String = host.coop.open(_header(), pilots[0], "127.0.0.1")
	if problem == "":
		problem = joiner.coop.join(_header(), pilots[1], "127.0.0.1", host.coop.port())
	if problem != "":
		return problem
	(pilots[1 - lost] as Teammate).sim = flights[1 - lost].coop.client.sim
	for tries: int in CONNECT_TRIES:
		pair.tick()
		if not host.coop.waiting() and not joiner.coop.waiting():
			break
		OS.delay_msec(1)
	if host.coop.waiting() or joiner.coop.waiting():
		return "the game never started: %s %s" % [host.coop.problems(), joiner.coop.problems()]
	for flight: CoopFlight in flights:
		var session: LocalSession = LocalSession.new(RUN_SEED)
		session.fly_hosted(flight.coop)
		sessions.append(session)
		screens.append(_wiring(flight))
	return ""


## One frame on both headsets, the restart button down on every other one.
## Returns the ships whose screens asked for the way out of the level.
func frame() -> Array[int]:
	_frames += 1
	var asked: Array[int] = []
	for ship: int in flights.size():
		sessions[ship].advance(ShipState.TICK_DT)
		screens[ship].read_buttons({DestroyedWiring.KEYBOARD_BUTTON: _frames % 2 == 0})
		if screens[ship].update(sessions[ship], ShipState.TICK_DT, _recentre, false):
			asked.append(ship)
	return asked


func agreed(ship: int) -> Sim:
	return flights[ship].agreed_sim()


func stop() -> void:
	pair.stop()
	for wiring: DestroyedWiring in screens:
		wiring.screen.free()
		wiring.escape.screen.free()


func _pilot(ship: int) -> ShipInputSource:
	if ship == lost:
		var faller: Faller = Faller.new()
		faller.side = 1.0 if ship == 1 else -1.0  # Away from the other's start.
		return faller
	var teammate: Teammate = Teammate.new()
	teammate.own = ship
	teammate.lost = lost
	return teammate


static func _wiring(flight: CoopFlight) -> DestroyedWiring:
	var wiring: DestroyedWiring = DestroyedWiring.new()
	wiring.screen = DestroyedScreen.new(wiring.escape.lists)
	wiring.escape.screen = EscapeScreen.new(wiring.escape.look, wiring.escape.lists)
	wiring.escape.in_coop = true
	wiring.escape.coop_run = flight.coop_run
	return wiring


func _header() -> Replay:
	var header: Replay = Replay.new(RUN_SEED, 2)
	header.set_box(ROOM_MIN_MM, ROOM_MAX_MM)
	header.set_start_pose(0, Vector3.ZERO, Vector3(0, 0, -1))
	header.set_start_pose(1, Vector3(CoopStart.offset(1), 0, 0), Vector3(0, 0, -1))
	header.reactor = ReactorState.parse_json(REACTOR_JSON)
	header.component_rules = ComponentPickup.parse_json(COMPONENTS_JSON)
	header.pod_rules = EscapePodRules.parse_json(FileAccess.get_file_as_string(POD_FILE))
	header.repair_point_mm = REPAIR_MM
	var fragile: ShipTuning = ShipTuning.parse_json(FileAccess.get_file_as_string(SHIP_FILE))
	var texts: Dictionary = {}
	for id: String in fragile.loadout.weapon_ids():
		texts[id] = FileAccess.get_file_as_string(WEAPON_DIR + id + ".json")
	fragile.loadout.resolve(texts)
	header.loadout = fragile.loadout
	fragile.max_hull = 1.0
	fragile.max_shield = 0.0
	header.ship_tunings[lost] = fragile
	return header
