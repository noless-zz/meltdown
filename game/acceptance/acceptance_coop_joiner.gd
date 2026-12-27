class_name AcceptanceCoopJoiner
extends ReplayInputSource

## A step's `coop_join` (#3024, DEV-3, MP-8, MP-10, MP-2): the scene joins a co-op
## game instead of hosting it (`AcceptanceCoopHost`), so a suite draws what a joiner
## sees. A host without a scene (`CoopJoinedGame`) hosts the replay's level over
## 127.0.0.1 and flies ship 0; this source flies ship 1 with the replay's inputs.
## The scene is handed the joiner's `CoopFlight` as after a launch from the base, so
## its own watch on the host runs. `finish` takes that flight back, or the scene
## would go home once the step's game closes.
##
## In a suite: `"coop_join": true`, with a replay of two ships or more and no
## `seed`, `level`, `controls` or `coop_host`. With the `coop_joiner` check the host
## also falls silent at `SILENT_AT_TICK`.

const KEY: String = "coop_join"
const CHECK: String = "coop_joiner"
const SILENT_AT_TICK: int = 180

var _step: AcceptanceStep
var _runner: AcceptanceRunner


func _init(step: AcceptanceStep, replay: Replay, runner: AcceptanceRunner) -> void:
	super(replay, step.loop_replay, CoopJoinedGame.OWN_SHIP)
	_step = step
	_runner = runner


## Reads `coop_join` from a step's JSON into `step`; "" or the problem, with the
## field named. Runs after `coop_host` was read.
static func parse_step(data: Dictionary, field: String, step: AcceptanceStep) -> String:
	if not data.has(KEY):
		return ""
	var where: String = "%s.%s" % [field, KEY]
	if typeof(data[KEY]) != TYPE_BOOL:
		return "%s: must be true or false" % where
	if data[KEY] and step.coop_host:
		return "%s: a step hosts (%s) or joins, not both" % [where, AcceptanceCoopHost.KEY]
	if data[KEY] and (step.replay_path == "" or step.controls_path != "" or step.level != ""
			or step.level_seed != AcceptanceStep.NO_SEED):
		return "%s: needs a replay and no seed, level or controls" % where
	step.coop_join = data[KEY]
	return ""


## The step's input: this source for a step that joins, otherwise the replay's or
## the scripted controls'.
static func source_for(step: AcceptanceStep, replay: Replay, runner: AcceptanceRunner) -> ReplayInputSource:
	if step.coop_join:
		return AcceptanceCoopJoiner.new(step, replay, runner)
	return AcceptanceControlsScript.source_for(step, replay, runner.main)


## A session in the joined game. A game that cannot start says why, and the
## scene flies alone, which the check fails.
func new_session() -> LocalSession:
	var session: LocalSession = LocalSession.new(_replay.run_seed, self)
	var game: CoopJoinedGame = CoopJoinedGame.new()
	var problem: String = game.begin(_replay, self, _looping)
	var level_start: LevelStart = _runner.main.get("level_start") as LevelStart
	if problem == "" and level_start == null:
		problem = "the scene has no level start"
	if problem != "":
		game.stop()
		print("%s joining did not start: %s" % [AcceptanceCoopHost.LOG_PREFIX, problem])
		return session
	if _step.has_check(CHECK):
		game.silent_at_tick = SILENT_AT_TICK
		game.sees_sign = reads_host_sign.bind(_runner.main, HostSilence.new().sign_text)
		game.take_picture = func(shot: String) -> void:
			_runner.screenshots.take_named(shot, AcceptanceFrameHook.draws_here())
	var flight: CoopFlight = CoopFlight.joining(CoopLaunch.new(_replay.run_seed), "127.0.0.1", [] as Array[int])
	flight.coop = game
	level_start.coop_flown = flight
	session.fly_hosted(game)
	return session


## Also called for a step that timed out.
func finish() -> void:
	var level_start: LevelStart = _runner.main.get("level_start") as LevelStart
	if level_start == null or level_start.coop_flown == null:
		return
	level_start.coop_flown.stop()
	level_start.coop_flown = null


## Whether the pilot in `main` reads `words` on the co-op sign now.
static func reads_host_sign(main: Node, words: String) -> bool:
	var wiring: CoopAwayWiring = main.get("away") as CoopAwayWiring
	return wiring != null and wiring.wait_sign != null and wiring.wait_sign.visible and wiring.wait_sign.text() == words
