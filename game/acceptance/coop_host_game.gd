class_name CoopHostGame
extends CoopBotHost

## The m5 `coop_host` step's session (#2703, PRF-9): what a hosting headset
## runs for a game of four, and no more. It is the game's own `HostedCoop`:
## the host, one predicting client for the headset's pilot, and three `NetBot`s
## that hold no simulation, as remote players' simulations run on their own
## headsets. `CoopBotHost`, whose four clients all hold one, stays the soak's,
## which compares their hashes.
##
## The level is `CoopBotHost`'s: four armed ships and three armed drones. The
## pilots fly the hosting replay's inputs, which cost nothing to work out, and
## never fire; the ships are too tough to be shot down. So every measured frame
## has four live ships, three live robots and shots in the air: with `BotPilot`s
## the last drone was dead before the measuring began.

const PILOTS: String = "res://acceptance/replays/m5_hosting.replay"
## Hull and shield of each ship: the most `ShipTuning` allows.
const TOUGHNESS: float = 10000.0

var hosted: CoopTimedHosting = null

var _latency_msec: int = 0
var _loss: float = 0.0
var _link_seed: int = 0
## Local ticks the wall time has asked for so far, flown or dropped.
var _ticks_asked: int = 0


## `latency_msec` and `loss` of 0 give a plain local link.
func _init(latency_msec: int = 0, loss: float = 0.0, link_seed: int = 0) -> void:
	_latency_msec = latency_msec
	_loss = loss
	_link_seed = link_seed


func start() -> String:
	var pilots: Replay = Replay.load_file(PILOTS)
	if pilots.error != "" or pilots.ship_count != PLAYERS:
		error = "%s: %s" % [PILOTS, pilots.error if pilots.error != "" else "does not fly %d ships" % PLAYERS]
		return error
	var bot_pilots: Array[ShipInputSource] = []
	for ship: int in range(1, PLAYERS):
		bot_pilots.append(ReplayInputSource.new(pilots, true, ship))
	hosted = CoopTimedHosting.new()
	error = hosted.start(header(), ReplayInputSource.new(pilots, true, 0), bot_pilots)
	host = hosted.host
	if error != "":
		return error
	clients = [hosted.client]
	if _latency_msec > 0 or _loss > 0.0:
		hosted.condition(_latency_msec, _loss, _link_seed)
		links = hosted.links
	hosted.take()  # Connecting is no frame's work.
	return ""


func connected() -> bool:
	return hosted != null and host != null and host.started


func players() -> int:
	return host.client_count() if host != null else 0


## Flies the local ticks due at `now_msec`. As in the game (`LocalSession.advance`)
## a frame flies only so many and drops the rest, so a machine too slow for the
## game shows as too few ticks a second and not as ever longer frames.
func frame(now_msec: int) -> void:
	if error != "" or hosted == null:
		return
	var due: int = now_msec * 60 / 1000 - _ticks_asked
	_ticks_asked += due
	for tick: int in mini(due, LocalSession.MAX_TICKS_PER_ADVANCE):
		hosted.tick()
	var problems: String = hosted.problems()
	if problems != "" and desyncs().is_empty():  # A desync is the judge's to name.
		error = problems


func stop() -> void:
	if hosted != null:
		hosted.stop()


## The level as every end builds it: a replay header with no ticks.
static func header() -> Replay:
	var level: Replay = Replay.new(SESSION_SEED, PLAYERS)
	level.tuning = LocalSession.load_tuning(SHIP)
	level.tuning.max_hull = TOUGHNESS
	level.tuning.max_shield = TOUGHNESS
	level.loadout = level.tuning.loadout
	var def: RobotDef = RobotDef.parse_json(FileAccess.get_file_as_string(DRONE))
	var weapon: WeaponDef = WeaponDef.parse_json(FileAccess.get_file_as_string(WEAPONS + def.weapon + ".json"))
	for i: int in DRONES:
		var place: Vector3i = Vector3i(-12 + 12 * i, 0, -40) * RobotSpawn.SCALE
		level.robots.append(RobotSpawn.new(def, place, Vector3i(0, 0, -RobotSpawn.SCALE), weapon))
	for ship: int in PLAYERS:
		level.set_start_pose(ship, Vector3(-6.0 + 4.0 * ship, 0.0, 0.0), Vector3.FORWARD)
	return level
