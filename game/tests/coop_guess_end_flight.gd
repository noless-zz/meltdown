class_name CoopGuessEndFlight
extends RefCounted

## A host and a joiner over a slow link on a level whose end the joiner guesses
## too early (#3025, MP-2, MP-6), for `test_coop_guessed_ends.gd`. The host's
## ship flies flat out at its goal and brakes just short of it. The joiner, a
## round trip ahead of the agreed game, still guesses it flying on, so it sees
## the end that the host's answer then takes back. Later the host's ship goes all
## the way and the end is real.
##
## `LOSS`: the goal is the joiner's ship, which breaks on one bump; the host's
## breaks with it. `ESCAPE`: the goal is the iris, which the joiner is already
## through, so the host's ship is the last one in the mine.

enum End { LOSS, ESCAPE }

const RUN_SEED: int = 3025
const ROOM_MIN_MM: Vector3i = Vector3i(-20000, -20000, -60000)
const ROOM_MAX_MM: Vector3i = Vector3i(20000, 20000, 3000)
## 15 m ahead of the joiner's guns, which nobody ever turns; off the host's way.
const REACTOR_JSON: String = '{"position": [8, 0, -15], "radius": 2, "hull": 1,' \
	+ ' "meltdown_seconds": 60, "exit_radius": 2}'
const COMPONENTS_JSON: String = '{"pickup_reach": 2.5, "reactor_grant":' \
	+ ' {"id": "core_glass", "first_level": 1, "count": 2, "per_level": 0}}'
const HOST_START: Vector3 = Vector3(0, 0, -40)
const JOINER_START: Vector3 = Vector3(8, 0, 0)
## In the host's way.
const LOSS_JOINER_START: Vector3 = Vector3(0, 0, -5)
## Where the host's ship ends its run: touching the joiner's, or inside the iris on the wall behind it.
const LOSS_EDGE: float = -7.0
const ESCAPE_EDGE: float = 1.0
const IRIS_FRONT: Vector3 = Vector3(0, 0, 1.5)
## From the goal's edge to where the host's ship starts to brake: longer than it
## takes to stop from full speed, shorter than it flies in a round trip of 300 ms.
const BRAKE_M: float = 5.0
## How long the host's ship then waits, past the round trip in which the end is taken back.
const WAIT_TICKS: int = 60
## How long the host's game is open before the joiner comes.
const LATE_TICKS: int = 120
const CONNECT_TRIES: int = 6000


## The host's end of the slow link. Its own player is on the same headset, so what
## that one sends, the first stream, is not held back.
class HostLink extends NetLink:
	func fate(stream: int, sequence: int) -> Dictionary:
		return {"delay_msec": 0, "tries": 1} if stream == 0 else super(stream, sequence)


## Flies flat out along +Z at `edge`, brakes `BRAKE_M` short of it, waits, goes on.
class Host extends ShipInputSource:
	var coop: HostedCoop = null
	var edge: float = 0.0
	var go: bool = false
	var _braked_for: int = -1

	func next_input(_tick: int) -> ShipInput:
		if not go:
			return ShipInput.new()
		var ship: ShipState = coop.sim().ships[0]
		if _braked_for < 0 and edge - ship.position.z > BRAKE_M:
			return ShipInput.new(Vector3i(0, 0, 1000))
		_braked_for += 1
		if _braked_for > WAIT_TICKS:
			return ShipInput.new(Vector3i(0, 0, 1000))
		return ShipInput.new(Vector3i(0, 0, clampi(roundi(-ship.velocity.z * 1000.0), -1000, 1000)))


## In `ESCAPE` shoots the reactor and flies to the iris; in `LOSS` holds still.
class Joiner extends ShipInputSource:
	var coop: HostedCoop = null
	var leaves: bool = false

	func next_input(_tick: int) -> ShipInput:
		if not leaves:
			return ShipInput.new()
		var sim: Sim = coop.client.sim
		if not sim.reactor.destroyed:
			return ShipInput.new(Vector3i.ZERO, Vector3i.ZERO, false, false, true)
		var ship: ShipState = coop.sim().ships[1]
		var push: Vector3 = ((IRIS_FRONT - ship.position) * 0.6 - ship.velocity * 0.8).limit_length(1.0)
		return ShipInput.new(Vector3i((push * 1000.0).round()))


var end: End = End.LOSS
## By ship: 0 is the host.
var games: Array[HostedCoop] = [HostedCoop.new(), HostedCoop.new()]
var sessions: Array[LocalSession] = []
var screens: Array[DestroyedWiring] = []

var _host: Host = Host.new()
var _joiner: Joiner = Joiner.new()
var _recentre: HeadRecentre = HeadRecentre.new()


## Starts the level with both in it, the joiner's packets held for `latency_msec` each way. Empty, or what went wrong.
func start(p_end: End, latency_msec: int) -> String:
	end = p_end
	_host.coop = games[0]
	_host.edge = LOSS_EDGE if end == End.LOSS else ESCAPE_EDGE
	_joiner.coop = games[1]
	_joiner.leaves = end == End.ESCAPE
	var problem: String = games[0].open(_header(), _host, "127.0.0.1")
	if problem == "":
		games[0].host.link = HostLink.new(RUN_SEED, latency_msec)
		games[0].links = [games[0].host.link]
		for early: int in LATE_TICKS:
			games[0].tick()
			OS.delay_usec(300)
		problem = games[1].join(_header(), _joiner, "127.0.0.1", games[0].port())
	if problem != "":
		return problem
	games[1].client.link = NetLink.new(RUN_SEED, latency_msec)
	games[1].links = [games[1].client.link]
	for tries: int in CONNECT_TRIES:
		for game: HostedCoop in games:
			game.tick()
		if not games.any(func(game: HostedCoop) -> bool: return game.waiting()):
			break
		OS.delay_usec(300)
	if games.any(func(game: HostedCoop) -> bool: return game.waiting()):
		return "the game never started: %s %s" % [games[0].problems(), games[1].problems()]
	for ship: int in games.size():
		var session: LocalSession = LocalSession.new(RUN_SEED)
		session.fly_hosted(games[ship])
		sessions.append(session)
		screens.append(_wiring(ship))
	return ""


## One frame on both headsets, no button down.
func frame() -> void:
	_host.go = end == End.LOSS or agreed(0).ships[1].escaped
	for ship: int in sessions.size():
		sessions[ship].advance(ShipState.TICK_DT)
		show(ship)
	OS.delay_usec(300)


## The end screens' part of a frame on ship `ship`'s headset.
func show(ship: int) -> void:
	screens[ship].update(sessions[ship], ShipState.TICK_DT, _recentre, false)


func agreed(ship: int) -> Sim:
	return games[ship].client.sim


## Whether `sim` has this level's end for `ship`: its own loss, or the team's escape.
func ended(sim: Sim, ship: int) -> bool:
	return sim.ships[ship].is_destroyed() if end == End.LOSS else sim.outcome() == ExitRule.Outcome.ESCAPED


## Whether either end screen of ship `ship`'s headset is up, or has the view at all dark.
func darkened(ship: int) -> bool:
	return screens[ship].end_screen_up() or screens[ship].fade_alpha() > 0.0


func stop() -> void:
	for index: int in [1, 0]:
		games[index].stop()
	for wiring: DestroyedWiring in screens:
		wiring.escape.choice.close()
		wiring.screen.free()
		wiring.escape.screen.free()


static func _wiring(ship: int) -> DestroyedWiring:
	var wiring: DestroyedWiring = DestroyedWiring.new()
	wiring.screen = DestroyedScreen.new(wiring.escape.lists)
	wiring.escape.screen = EscapeScreen.new(wiring.escape.look, wiring.escape.lists)
	wiring.escape.in_coop = true
	wiring.escape.coop_run = CoopRun.new(RUN_SEED, ship == 0)
	return wiring


func _header() -> Replay:
	var header: Replay = Replay.new(RUN_SEED, 2)
	header.set_box(ROOM_MIN_MM, ROOM_MAX_MM)
	header.set_start_pose(0, HOST_START, Vector3(0, 0, -1))
	header.set_start_pose(1, LOSS_JOINER_START if end == End.LOSS else JOINER_START, Vector3(0, 0, -1))
	header.reactor = ReactorState.parse_json(REACTOR_JSON)
	header.component_rules = ComponentPickup.parse_json(COMPONENTS_JSON)
	var tuning: ShipTuning = ShipTuning.parse_json(FileAccess.get_file_as_string(CoopLostPilotFlight.SHIP_FILE))
	var texts: Dictionary = {}
	for id: String in tuning.loadout.weapon_ids():
		texts[id] = FileAccess.get_file_as_string(CoopLostPilotFlight.WEAPON_DIR + id + ".json")
	tuning.loadout.resolve(texts)
	header.loadout = tuning.loadout
	if end == End.LOSS:
		tuning.max_hull = 1.0
		tuning.max_shield = 0.0
		for ship: int in 2:
			header.ship_tunings[ship] = tuning
	return header
