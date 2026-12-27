class_name ServerMain
extends RefCounted

## Runs the dedicated server in place of the main scene when the launch asks
## for it after `--` (MP-3, MP-4, ARC-6): `--host` hosts one run (#2292),
## `--rooms` answers room codes until it is stopped (#2294).
##
##   meltdown-server.x86_64 --headless -- --host --port 24750 --seed 7 --players 2
##   meltdown-server.x86_64 --headless -- --rooms --port 24760
##
## For `--host` it builds the seed's level as `--seed=<n>` flies it (`SeedLevel`), with
## the robots `--players` ships meet (COOP-1, #3019), widens it to every player's
## ship (`CoopStart`) and hands it to a `DedicatedServer`.
## The level has the shipped drops, miner rescue and alarm at depth 1, as one
## a headset hosts outside a run has (`CoopLevelTerms`, #3020).
## Nothing of the scene starts: no XR, rig, view or sound, only what the main
## scene's script already holds when it loads. It sits beside `SeedLevel`
## because it reads data files, which `net/` never does.
##
## Each change of state is one log line starting `Meltdown server:`, for
## `journalctl`. The process ends with exit code 0 when the run is over and 1
## when the options or the level are refused. The room server only ends when
## it is stopped, or with exit code 1 if its socket fails.

const LOG_PREFIX: String = "Meltdown server:"
const SHIP_FILE: String = "res://data/ships/default_ship.json"
## Polls per second at most while a player is connected: a relayed input
## waits about 4 ms for the next poll.
const MAX_POLLS_PER_SECOND: int = 240
## Polls per second while no one is connected, so a server waiting for its
## players leaves a small VM idle (an e2-micro is throttled under steady
## load); a joining headset waits at most 0.1 s more for its first answer.
const IDLE_POLLS_PER_SECOND: int = 10
## Polls per second of the room server: an answer waits at most 50 ms, and
## the VM stays idle between headsets asking.
const ROOMS_POLLS_PER_SECOND: int = 20

var server: DedicatedServer = null
## The room-code server with `--rooms`; null otherwise.
var room_service: RoomService = null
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
	args = launch_args(args, OS.has_feature("dedicated_server"))
	if not ServerOptions.requested(args):
		return null
	var launched: ServerMain = ServerMain.new()
	launched.start(ServerOptions.parse(args), build)
	if launched.server != null or launched.room_service != null:
		launched._paces_engine = true
		Engine.max_fps = launched.polls_per_second()
	return launched


## The server build launched with no options answers room codes: the service
## the install script set up before `--rooms` existed starts it that way, and
## would otherwise run the whole game with no players. Any other launch keeps
## its options.
static func launch_args(args: PackedStringArray, server_build: bool) -> PackedStringArray:
	return PackedStringArray(["--rooms"]) if server_build and args.is_empty() else args


## The co-op header for `level_seed` with `players` ships, or null with the
## reason in `problem[0]`, its robots as many and as tough as `players` ships
## meet (`CoopScaling`, COOP-1, #3019). `rules`, when given, turns drops, miner
## rescue and the alarm on, written into the header so every peer flies them (#2297).
## Every co-op header carries the escape pods and the level's repair point (#2392).
static func header_for(level_seed: int, players: int, problem: Array[String] = [],
		rules: RunLevelRules = null) -> Replay:
	var level: LevelDef = SeedLevel.load_level(level_seed, LevelSwitch.DEFAULTS_FILE, "", {}, 1.0, 1, players)
	return _header_of(level, level_seed, players, problem, rules)


## The one-ship header of a run's level, for `CoopLevelTerms.header` to widen:
## `source` names its run depth, robot scale and the team's ships too
## (`SeedSource`, #2933, #3019), so the robot count is the team's already.
static func header_from(source: String, problem: Array[String] = [],
		rules: RunLevelRules = null) -> Replay:
	return _header_of(LevelSwitch.load_level(source), SeedSource.seed_of(source), 1, problem, rules)


static func _header_of(level: LevelDef, level_seed: int, players: int, problem: Array[String],
		rules: RunLevelRules) -> Replay:
	if level == null or level.error != "":
		problem.append("seed %d builds no level%s" % [
				level_seed, "" if level == null else ": " + level.error])
		return null
	var session: LocalSession = LocalSession.for_level(level, level_seed, null,
			LocalSession.load_tuning(SHIP_FILE))
	if rules != null:
		rules.install(session, level)
	CoopPodFile.add_to(session.replay, level)
	var header: Replay = CoopStart.header(session.replay, players)
	if header == null:
		problem.append("seed %d's level could not be widened to %d ships" % [level_seed, players])
		return null
	scale_hulls(header)
	return header


## Scales the robots' hulls in `header`, just widened to its ships, for that many
## (COOP-1). The level's session was built for one ship and scaled nothing, so
## call this once per header.
static func scale_hulls(header: Replay) -> void:
	header.robots = SpawnLoader.load_coop().scaled_spawns(header.robots, header.ship_count)


## Starts the server for `options`, or logs why it cannot.
func start(options: ServerOptions, build: String = "", address: String = "*") -> void:
	if not options.error.is_empty():
		_fail("refused: %s" % options.error)
		return
	if options.rooms:
		_start_rooms(options, address)
		return
	var problem: Array[String] = []
	var header: Replay = header_for(options.level_seed, options.players, problem,
			RunLevelRules.load_files())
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
	if _failed:
		return true
	if room_service != null:
		return _advance_rooms()
	if server == null:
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


## Starts the room-code server; codes are drawn from a generator seeded from the clock.
func _start_rooms(options: ServerOptions, address: String) -> void:
	var registry: RoomRegistry = RoomRegistry.new(int(Time.get_unix_time_from_system() * 1000.0) ^ Time.get_ticks_usec(),
			options.max_rooms)
	room_service = RoomService.new(registry)
	if room_service.start(options.port, address) != OK:
		_fail("cannot start: %s" % room_service.error)
		room_service = null
		return
	_log("answering room codes on UDP port %d, at most %d rooms" % [room_service.port, options.max_rooms])


func _advance_rooms() -> bool:
	room_service.poll(Time.get_ticks_msec() / 1000.0)
	for line: String in room_service.events:
		_log(line)
	room_service.events.clear()
	if _paces_engine:
		Engine.max_fps = polls_per_second()  # Fast only while relaying (#2295).
	if not room_service.error.is_empty():
		_fail("stopped: %s" % room_service.error)
		return true
	return false


## How often the process should poll: rarely until a player is connected, and
## the room server at `ROOMS_POLLS_PER_SECOND` unless it is relaying a game,
## which needs the game's rate (#2295).
func polls_per_second() -> int:
	if room_service != null:
		return MAX_POLLS_PER_SECOND if room_service.relaying() else ROOMS_POLLS_PER_SECOND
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
