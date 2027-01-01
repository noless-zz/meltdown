class_name AcceptanceCoopSeat
extends RefCounted

## The scene in the joiner's seat of a team of two, for a check that photographs a
## screen of a co-op game over drawn frames (#3232, DEV-6, MP-1, MP-8).
##
## A check starts with `take`, puts each of its steps in `in_game` and gives them to
## `base.run`. Both games stand still while frames are drawn between two steps. The
## scene has its own session back meanwhile, because the runner ends a game it finds
## there. As the step ends, timed out or not, the seat is left, the base closed and the
## scratch files gone.

## What `frames.results` keeps the seat under, behind the check's name: a Callable of a
## RefCounted does not keep it.
const KEPT_AS: String = "_seat"

var base: AcceptanceDrawnBase = null
var pair: AcceptanceCoopRunPair = AcceptanceCoopRunPair.new()
var main: Node = null
var level_start: LevelStart = null
## What one step leaves for a later one.
var kept: Dictionary[String, Variant] = {}

var _own_session: LocalSession = null
var _own_source: String = ""
## The session the game's last step left in the scene.
var _seated: LocalSession = null


## A seat for `check`, whose run's profile and fitting are kept in scratch files. With
## `base.problem` set there is none, and `base.run` does nothing.
static func take(check: String, runner: AcceptanceRunner, frames: AcceptanceFrameHook, profile_file: String,
		fitting_file: String) -> AcceptanceCoopSeat:
	var seat: AcceptanceCoopSeat = AcceptanceCoopSeat.new()
	frames.results[check + KEPT_AS] = seat
	frames.on_end(seat._leave)  # Before the base's own, which closes the base and removes the files.
	seat.main = runner.main
	seat.base = AcceptanceDrawnBase.begin_lost(check, runner, frames, profile_file, fitting_file)
	seat.level_start = runner.main.get("level_start") as LevelStart
	return seat


## `work`, a step of the check, with the scene in the game.
func in_game(work: Callable) -> Callable:
	return _with_game.bind(work)


## Launches the team's run at `run_seed` and seats the scene as its joiner. Empty, or what went wrong.
func sit(run_seed: int) -> String:
	var problem: String = pair.start(run_seed)
	if problem != "":
		return problem
	pair.bear_long_frames()
	(main.get("destroyed") as DestroyedWiring).reset()
	level_start.coop_flown = pair.bot
	level_start.source = pair.bot.level_path()
	main.set("session", pair.bot_session)
	return ""


func _with_game(work: Callable) -> String:
	if _own_session == null:
		_own_session = main.get("session") as LocalSession
		_own_source = level_start.source
	else:
		main.set("session", _seated)
	var problem: String = work.call()
	_seated = main.get("session") as LocalSession
	main.set("session", _own_session)
	return problem


func _leave() -> void:
	if _own_session == null:
		return
	(main.get("destroyed") as DestroyedWiring).reset()  # Closes the shaft panel too.
	var hub: HubWiring = main.get("hub") as HubWiring
	if hub.coop != null:
		hub.coop.offer_rejoin(null)
	level_start.coop_flown = null
	level_start.source = _own_source
	pair.stop()
	_own_session = null
