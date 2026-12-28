extends RefCounted

## The `coop_go_on` check (#3156, MP-1, RUN-3, CMF-8, decision records 0005 and 0024):
## the escape screen says who is ready and who is waited for. In `suites/m5.json`:
##
##     {"id": "coop_go_on", "run": 12345, "replay": "res://...craft_and_fit_idle.replay",
##      "checks": ["no_script_errors", "coop_go_on"]}
##
## After the replay the scene takes the joiner's seat of a team of two
## (`AcceptanceCoopRunPair`), both ships escape level 1, and the scene's own frames run
## until its escape screen offers its press, which must read as ever. Three times,
## each in a game of its own:
##
## - **first:** the scene presses; it reads that Pilot 1 is waited for, and stays until
##   the host presses too.
## - **last:** the host presses; the scene reads that Pilot 1 is ready and where a press
##   leads, and its press opens the shaft panel.
## - **time_out:** the host presses and the scene does not; the seconds count down from
##   ten to one and the shaft panel opens without a press.
##
## Before that the same screen is shown to a team of two and of four with no game behind
## it, once with this pilot ready and once with all the others, and photographed once
## drawn as `<step>_pressed_2_pilots.png`, `<step>_not_pressed_2_pilots.png` and so on;
## headless they are skipped. The prompt must stand clear of the time and the rows
## (`AcceptanceRowsOnBoard`). Only scratch profiles are written.
## Whether both pilots read it at a glance stays a headset check.

const CHECK: String = "coop_go_on"
const BOARD_CHECK: GDScript = preload("res://acceptance/checks/coop_escape_board_check.gd")
const RUN_CHECK: GDScript = preload("res://acceptance/checks/coop_run_check.gd")
const MENU_CHECK: GDScript = preload("res://acceptance/checks/menu_at_base_check.gd")
const SCENE_CHECK: GDScript = preload("res://acceptance/checks/end_summary_scene_check.gd")
const PROFILE_FILE: String = "user://meltdown_acceptance_coop_go_on_profile.json"
const FITTING_FILE: String = "user://meltdown_acceptance_coop_go_on_fitting.json"
## The screen's hold is a few seconds and the team's wait ten; 30 s of frames is ample.
const WAIT_FRAMES: int = 1800
## Half a second in which one press alone must lead nowhere.
const ALONE_FRAMES: int = 30
const HAUL: Dictionary = {"scrap_alloy": 3}
const HOST_NAME: String = "Pilot 1"

var _main: Node
var _measured: Dictionary
var _seed: int
var _pair: AcceptanceCoopRunPair = null
## What the scene flew before, by property, put back as the step ends.
var _before: Dictionary[String, Variant] = {}


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func frame_work() -> Dictionary[String, Callable]:
	return {CHECK: _start}


## The pictures: the scene's own screen over a team of two and of four, with no game behind it.
static func _start(_step: AcceptanceStep, runner: AcceptanceRunner, frames: AcceptanceFrameHook) -> void:
	var base: AcceptanceDrawnBase = AcceptanceDrawnBase.begin(CHECK, runner, frames)
	var destroyed: DestroyedWiring = runner.main.get("destroyed") as DestroyedWiring
	frames.on_end(func() -> void: BOARD_CHECK._put_back(destroyed))
	var steps: Array[Callable] = []
	for pilots: int in [2, 4] as Array[int]:
		for pressed: bool in [true, false] as Array[bool]:
			steps.append(_show.bind(base, pilots, pressed))
			steps.append(_look.bind(base, pilots, pressed))
	base.run(frames, steps)


static func _show(base: AcceptanceDrawnBase, pilots: int, pressed: bool) -> String:
	var destroyed: DestroyedWiring = base.runner.main.get("destroyed") as DestroyedWiring
	var problem: String = BOARD_CHECK._show(base, pilots)
	if problem != "":
		return problem
	var team: CoopEscapeReady = CoopEscapeReady.new()
	var ships: Array[int] = []
	ships.assign(range(pilots))
	if pressed:
		team.goes_on(true)
	team.hear({"pilots": ships, "ready": ships.slice(0, 1) if pressed else ships.slice(1), "seconds_left": 8,
		"stand": CoopEscapeReady.Stand.TOGETHER})
	destroyed.escape.team = team
	RUN_CHECK._end_frame(base.runner, destroyed, BOARD_CHECK._escaped(pilots), false)
	destroyed.escape.team = null
	return AcceptanceRowsOnBoard.prompt_problem(destroyed.escape.screen)


static func _look(base: AcceptanceDrawnBase, pilots: int, pressed: bool) -> String:
	var screen: EscapeScreen = (base.runner.main.get("destroyed") as DestroyedWiring).escape.screen
	var shot_name: String = "%s_%d_pilots" % ["pressed" if pressed else "not_pressed", pilots]
	base.measured[shot_name] = screen.prompt_text().replace("\n", " / ")
	return SCENE_CHECK._shoot(base, shot_name, screen)


static func _judge(step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	BOARD_CHECK._put_back(runner.main.get("destroyed") as DestroyedWiring)
	var pictures: Array = AcceptanceDrawnBase.judge(CHECK, runner, measurements)
	if pictures[0] != AcceptanceReport.RESULT_PASS:
		return pictures
	var level_start: LevelStart = runner.main.get("level_start") as LevelStart
	if level_start == null or level_start.run == null or not level_start.run.active():
		return [AcceptanceReport.RESULT_FAIL, "the scene flies no run"]
	var check: RefCounted = new()
	check._main = runner.main
	check._measured = measurements
	check._seed = step.run_seed
	check._take_scene(level_start)
	var problem: String = check._press_first()
	if problem == "":
		problem = check._press_last()
	if problem == "":
		problem = check._time_out()
	check._put_back()
	if problem != "":
		return [AcceptanceReport.RESULT_FAIL, problem]
	return [AcceptanceReport.RESULT_PASS, "the escape screen names who is waited for and who is ready, and goes on when the time is out%s"
		% AcceptanceDrawnBase.of(CHECK, runner).unjudged]


func _press_first() -> String:
	var problem: String = _to_the_prompt()
	if problem != "":
		return problem
	_press()
	problem = _reads("first", [1], true, ["Waiting for " + HOST_NAME])
	if problem != "":
		return problem
	_pair.host.escape_ready.goes_on(true)
	return "" if _frames_until(_escape().choice.is_open) else "both pressed, and the shaft panel never opened"


func _press_last() -> String:
	var problem: String = _to_the_prompt()
	if problem != "":
		return problem
	_pair.host.escape_ready.goes_on(true)
	problem = _reads("last", [0], false, [HOST_NAME, _leads()])
	if problem != "":
		return problem
	_press()
	return "" if _frames_until(_escape().choice.is_open) else "the last press opened no shaft panel"


func _time_out() -> String:
	var problem: String = _to_the_prompt()
	if problem != "":
		return problem
	_pair.host.escape_ready.goes_on(true)
	var read: Array[int] = []
	var opened: bool = _frames_until(func() -> bool:
		var left: int = _left()
		if _escape().choice.is_open():
			return true
		if left > 0 and (read.is_empty() or read[-1] != left) and _prompt().contains("%d s" % left):
			read.append(left)
		return false)
	_measured["time_out_seconds"] = str(read)
	var want: Array[int] = []
	want.assign(range(ceili(_pair.host.escape_ready.wait.wait_msec / 1000.0), 0, -1))
	if not opened:
		return "the time ran out and the shaft panel never opened"
	if read != want:
		return "the seconds on the screen went %s, not %s" % [read, want]
	return ""


## Waits until the scene has heard of the one press, by the ship in `ready` and by the
## scene's own pilot when `pressed`. Judges its words, each of `named` among them, and
## sees that nothing goes on by itself.
func _reads(what: String, ready: Array[int], pressed: bool, named: Array[String]) -> String:
	var counted: bool = _frames_until(func() -> bool: return _pair.bot.escape_ready.seconds_left >= 0)
	for waited: int in ALONE_FRAMES:
		_frame()
	var read: String = _prompt()
	_measured["words_%s" % what] = read.replace("\n", " / ")
	var want: String = _words().prompt([0, 1], ready, 1, pressed, _left(), _leads())
	if not counted or read != want or named.any(func(name: String) -> bool: return not read.contains(name)):
		return "pressed %s, the prompt reads \"%s\", not \"%s\"" % [what, read, want]
	if _escape().choice.is_open() or not _escape().screen.prompt_visible():
		return "pressed %s, one press alone went on" % what
	return AcceptanceRowsOnBoard.prompt_problem(_escape().screen)


## Seats the scene as the joiner of a new game whose level both have escaped, until
## its escape screen offers its press in the words it has when nobody has pressed.
func _to_the_prompt() -> String:
	_leave_game()
	_pair = AcceptanceCoopRunPair.new()
	var problem: String = _pair.start(_seed)
	if problem != "":
		return problem
	var level_start: LevelStart = _main.get("level_start") as LevelStart
	level_start.coop_flown = _pair.bot
	level_start.source = _pair.bot.level_path()
	_main.set("session", _pair.bot_session)
	for sim: Sim in [_pair.host.coop.host.sim, _pair.host.agreed_sim(), _pair.bot.agreed_sim()]:
		sim.collected.assign(HAUL)
		for ship: ShipState in sim.ships:
			ship.escaped = true
	if not _frames_until(func() -> bool: return _escape().screen != null and _escape().screen.prompt_visible()):
		return "the escape screen never offered its press"
	_frame()
	return "" if _prompt() == _leads() else "before any press the prompt reads \"%s\"" % _prompt()


func _press() -> void:
	_frame()
	_frame({"buttons": {MENU_CHECK.A: true}})


func _escape() -> EscapeEndWiring:
	return (_main.get("destroyed") as DestroyedWiring).escape


func _words() -> EscapeScreenTeam:
	return _escape().team_words


func _prompt() -> String:
	return _escape().screen.prompt_text()


## Today's prompt: where the press leads.
func _leads() -> String:
	return _escape().lists.shaft_prompt(bool(_main.get("_xr_running")), _escape().choice.aiming.hand())


## The seconds the scene's screen shows.
func _left() -> int:
	return _pair.bot.escape_ready.seconds_to_show()


## One frame of the scene and one of the game; the host has no scene, so its count is followed here.
func _frame(changes: Dictionary = {}) -> void:
	MENU_CHECK.frame(_main, changes)
	CoopEscapeTogether.follow(_pair.host, 0)
	_pair.tick()


func _frames_until(done: Callable) -> bool:
	for waited: int in WAIT_FRAMES:
		if done.call():
			return true
		_frame()
	return done.call()


## Keeps what the scene flies and gives its run scratch files to bank into.
func _take_scene(level_start: LevelStart) -> void:
	_before = {"session": _main.get("session"), "source": level_start.source, "store": level_start.run.store,
		"fittings": level_start.run.ship.fittings}
	AcceptanceDrawnBase.remove_scratch([PROFILE_FILE, FITTING_FILE])
	level_start.run.store = ProfileStore.new(PROFILE_FILE)
	level_start.run.ship.fittings = FittingStore.new(FITTING_FILE)


func _leave_game() -> void:
	(_main.get("destroyed") as DestroyedWiring).reset()  # Closes the shaft panel too.
	(_main.get("level_start") as LevelStart).coop_flown = null
	if _pair != null:
		_pair.stop()
	_pair = null


func _put_back() -> void:
	_leave_game()
	var level_start: LevelStart = _main.get("level_start") as LevelStart
	_main.set("session", _before["session"])
	level_start.source = _before["source"]
	level_start.run.store = _before["store"]
	level_start.run.ship.fittings = _before["fittings"]
	AcceptanceDrawnBase.remove_scratch([PROFILE_FILE, FITTING_FILE])
