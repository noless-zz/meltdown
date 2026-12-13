class_name ServerMain
extends RefCounted

## Runs the dedicated server in place of the main scene when the launch asks
## for it with `--host` after `--` (MP-3, ARC-6, #2292):
##
##   meltdown.x86_64 --headless -- --host --port 24750 --seed 7 --players 2
##
## It builds the seed's level as `--seed=<n>` flies it (`SeedLevel`), widens
## it to every player's ship (`CoopStart`) and hands it to a `DedicatedServer`.
## Nothing of the scene starts: no XR, rig, view or sound, only what the main
## scene's script already holds when it loads. It sits beside `SeedLevel`
## because it reads data files, which `net/` never does.
##
## Each change of state is one log line starting `Meltdown server:`, for
## `journalctl`. The process ends with exit code 0 when the run is over and 1
## when the options or the level are refused.

const LOG_PREFIX: String = "Meltdown server:"
const SHIP_FILE: String = "res://data/ships/default_ship.json"
## Polls per second at most while a player is connected: a relayed input
## waits about 4 ms for the next poll.
const MAX_POLLS_PER_SECOND: int = 240
## Polls per second while no one is connected, so a server waiting for its
## players leaves a small VM idle (an e2-micro is throttled under steady
## load); a joining headset waits at most 0.1 s more for its first answer.
const IDLE_POLLS_PER_SECOND: int = 10

var server: DedicatedServer = null
## The process's exit code once `advance` returns true.
var exit_code: int = 0
## Every line logged, for tests.
var log_lines: Array[String] = []

var _joined: int = 0
var _failed: bool = false
## Set by `from_launch`: this server sets the engine's frame rate to
## `polls_per_second`. Tests leave it off and drive `advance` themselves.
var _paces_engine: bool = false


## A started server when `args` ask for one, else null; a refused start is
## still returned, so the launch can end with its reason and exit code 1.
static func from_launch(args: PackedStringArray, build: String = "") -> ServerMain:
	if not ServerOptions.requested(args):
		return null
	var launched: ServerMain = ServerMain.new()
	launched.start(ServerOptions.parse(args), build)
	if launched.server != null:
		launched._paces_engine = true
		Engine.max_fps = launched.polls_per_second()
	return launched


## The co-op header for `level_seed` with `players` ships, or null with the
## reason in `problem[0]`.
static func header_for(level_seed: int, players: int, problem: Array[String] = []) -> Replay:
	var level: LevelDef = SeedLevel.load_level(level_seed)
	if level == null or level.error != "":
		problem.append("seed %d builds no level%s" % [
				level_seed, "" if level == null else ": " + level.error])
		return null
	var session: LocalSession = LocalSession.for_level(level, level_seed, null,
			LocalSession.load_tuning(SHIP_FILE))
	var header: Replay = CoopStart.header(session.replay, players)
	if header == null:
		problem.append("seed %d's level could not be widened to %d ships" % [level_seed, players])
	return header


## Starts the server for `options`, or logs why it cannot.
func start(options: ServerOptions, build: String = "", address: String = "*") -> void:
	if not options.error.is_empty():
		_fail("refused: %s" % options.error)
		return
	var problem: Array[String] = []
	var header: Replay = header_for(options.level_seed, options.players, problem)
	if header == null:
		_fail("refused: %s" % problem[0])
		return
	server = DedicatedServer.new(header, build)
	if server.start(options.port, address) != OK:
		_fail("cannot start: %s" % server.error)
		return
	_log("hosting seed %d for %d player(s) on UDP port %d, build %s" % [
			options.level_seed, options.players, server.port(), build if build != "" else "unknown"])


## Runs the server one poll, `msec` after the last. Returns true when the
## process should end, with `exit_code` set.
func advance(msec: int = 0) -> bool:
	if _failed or server == null:
		return true
	var connected: int = server.connected()
	server.advance(msec)
	if server.joined() != _joined:
		_joined = server.joined()
		_log("%d of %d player(s) joined" % [_joined, server.host.sim.ships.size()])
	if server.connected() != connected and _paces_engine:
		Engine.max_fps = polls_per_second()
	if server.ended:
		_log(server.end_reason)
		exit_code = 0
		return true
	return false


## How often the process should poll: rarely until a player is connected.
func polls_per_second() -> int:
	var connected: int = 0 if server == null else server.connected()
	return MAX_POLLS_PER_SECOND if connected > 0 else IDLE_POLLS_PER_SECOND


func _fail(reason: String) -> void:
	_failed = true
	exit_code = 1
	_log(reason)


func _log(line: String) -> void:
	var text: String = "%s %s" % [LOG_PREFIX, line]
	log_lines.append(text)
	print(text)
