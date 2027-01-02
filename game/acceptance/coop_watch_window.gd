class_name CoopWatchWindow
extends RefCounted

## One measured stretch of the m5 `coop_watch_frames` step (#3199, PRF-1, PRF-2, PRF-9):
## the scene's pilot, out of the mine as the game's host or as a joiner, watches a
## teammate with a new picture every `every` frames. It opens the game, takes in its
## frames and says what they were; `CoopWatchFrames` drives it.
##
## As the host the scene flies the game a hosting headset does: the host, its own
## player and three players who hold no simulation here (`CoopTimedHosting`). As a
## joiner it has a host beside it in the same process (`CoopJoinedGame`). That is another
## headset's work, so it is timed and taken out of the joiner's CPU time. It cannot be
## taken out of the time between two drawn frames, so a joiner's are only reported.

const HOST: String = "host"
const JOINER: String = "joiner"
const SEATS: Array[String] = [JOINER, HOST]

var seat: String
var every: int
## What went wrong, or "".
var problem: String = ""
## Seconds between drawn frames.
var frames: Array[float] = []
var times: AcceptanceCpuGpuTimes = AcceptanceCpuGpuTimes.new()
var picture: AcceptancePictureTimes = AcceptancePictureTimes.new()
## Where the host's frames went; null for a joiner.
var parts: CoopWatchParts = null
var pictures: int = 0
var ticks: int = 0
var robots: int = 0
## What `CoopWatchHeld` found of the pictures; "" when it was not looked at.
var held: String = ""

var _game: HostedCoop = null
var _root: Viewport = null
var _pictures_before: int = 0
var _tick_before: int = 0
## The stand-in host's milliseconds in the frame before, whose CPU time is read in this one.
var _host_ms: float = 0.0
var _host_usec: int = 0


func _init(p_seat: String, p_every: int) -> void:
	seat = p_seat
	every = p_every


## The number of the ship of the scene's pilot, who is out.
static func own_ship(p_seat: String) -> int:
	return 0 if p_seat == HOST else CoopJoinedGame.OWN_SHIP


## Opens the game of `flown` with the scene's pilot out of the mine before the first
## tick in each of its sims, as the inputs were worked out. Null with `problem` set.
func open(flown: Replay) -> HostedCoop:
	var own: int = own_ship(seat)
	var source: ShipInputSource = ReplayInputSource.new(flown, false, own)
	if seat == HOST:
		var bots: Array[ShipInputSource] = []
		for ship: int in range(1, flown.ship_count):
			bots.append(ReplayInputSource.new(flown, false, ship))
		_game = CoopTimedHosting.new()
		problem = _game.start(AcceptanceCoopHost.header_of(flown), source, bots)
	else:
		_game = CoopJoinedGame.new()
		problem = (_game as CoopJoinedGame).begin(flown, source, false)
	if problem != "":
		return null
	if seat == HOST:
		AcceptancePatientWatch.bear([_game])  # A joiner's game does so itself.
	for sim: Sim in _sims():
		if sim.tick != 0:
			problem = "the game was at tick %d before its first frame" % sim.tick
			return null
		sim.ships[own].escaped = true
	return _game


## The measuring starts: `main` is the scene, `watched` its picture.
func begin(main: Node, watched: WatchPicture, draws: bool) -> void:
	_root = main.get_tree().root if main.is_inside_tree() else null
	picture.start(watched.viewport)
	_pictures_before = watched.pictures
	_tick_before = _game.sim().tick
	if seat == HOST:
		(_game as CoopTimedHosting).take()
		parts = CoopWatchParts.new(_game as CoopTimedHosting, draws)
		parts.begin(main)
		times = parts.times
	else:
		_host_usec = (_game as CoopJoinedGame).hosting_usec
		if _root != null:
			times.start(_root)


func add_frame(seconds: float) -> void:
	frames.append(seconds)
	var before: Vector2i = Vector2i(times.cpu_ms.size(), times.gpu_ms.size())
	var stand_in: float = stand_in_ms()
	if parts != null:
		parts.add_frame(seconds)
	elif _root != null:
		times.add_frame(_root)
	AcceptancePictureTimes.add_to(times, before, picture.read() - Vector2(stand_in, 0.0))


## What a joiner's stand-in host took in the frame before this one, whose CPU time is
## read now; 0 for a host. Once a frame.
func stand_in_ms() -> float:
	var joined: CoopJoinedGame = _game as CoopJoinedGame
	if joined == null:
		return 0.0
	var before: float = _host_ms
	_host_ms = (joined.hosting_usec - _host_usec) / 1000.0
	_host_usec = joined.hosting_usec
	return before


## The measuring ends; the game goes on until `close`.
func finish(watched: WatchPicture) -> void:
	pictures = watched.pictures - _pictures_before
	ticks = _game.sim().tick - _tick_before
	robots = _game.sim().robots.size()
	_stop_timing()


## Also for a window cut short.
func close() -> void:
	_stop_timing()
	if _game == null:
		return
	if problem == "":
		problem = _game.problems()
	_game.stop()
	_game = null


func seconds() -> float:
	var total: float = 0.0
	for frame: float in frames:
		total += frame
	return total


func ticks_per_second() -> float:
	return ticks / maxf(seconds(), 0.001)


func label() -> String:
	return "%s, picture every %s" % [seat, "frame" if every == 1 else "%d frames" % every]


func _stop_timing() -> void:
	picture.end()
	if parts != null:
		parts.end()
	elif _root != null:
		times.end(_root.get_tree())
	_root = null


## Every simulation of the game, both ends' agreed ones and the guesses drawn from them.
func _sims() -> Array[Sim]:
	var sims: Array[Sim] = []
	for end: HostedCoop in [_game, (_game as CoopJoinedGame).hosting if seat == JOINER else null]:
		if end == null:
			continue
		if end.host != null:
			sims.append(end.host.sim)
		sims.append_array([end.client.sim, end.sim()])
	return sims
