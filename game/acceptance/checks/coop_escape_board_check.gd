extends RefCounted

## The `coop_escape_board` check (#3078, RUN-7, COOP-5, CMF-8, decision record
## 0005), a part of the m5 step `coop_run`: the escape screen of a team's second
## level, for a team of two and then of four pilots, is the longest the end
## screens show. Every row must stand on the board behind it
## (`AcceptanceRowsOnBoard`), and each screen is photographed once it has been
## drawn, as `<step>_escape_two_pilots.png` and `<step>_escape_four_pilots.png`, and
## one more of a kept run flown on, `<step>_escape_flown_on.png` (#3237)
## (`AcceptanceDrawnBase`). Headless there is no picture and the step says "not
## judged". The team's run is one of its own, kept in memory; no profile is
## written. Whether the list is read without bending the head stays a headset check.

const CHECK: String = "coop_escape_board"
const RUN_CHECK: GDScript = preload("res://acceptance/checks/coop_run_check.gd")
const SCENE_CHECK: GDScript = preload("res://acceptance/checks/end_summary_scene_check.gd")
const RUN_SEED: int = 3078
## What each pilot took out of level 2, in ship order, and the miners they carry.
const TAKEN: Array[Dictionary] = [{"scrap_alloy": 12, "cell_salts": 5, "circuit_shards": 3, "core_glass": 2},
	{"scrap_alloy": 7, "circuit_shards": 11}, {}, {"cell_salts": 4}]
const MINERS: Array[int] = [1, 0, 0, 1]
## What the team banked on level 1.
const KEPT: Dictionary = {"scrap_alloy": 21, "cell_salts": 8, "circuit_shards": 6}
const TEAMS: Dictionary[int, String] = {2: "escape_two_pilots", 4: "escape_four_pilots"}
## A kept run flown on from level 2 (#3237), at the end of level 3.
const FLOWN_ON: String = "escape_flown_on"
const FLOWN_ON_PILOTS: int = 4


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func frame_work() -> Dictionary[String, Callable]:
	return {CHECK: _start}


static func _start(_step: AcceptanceStep, runner: AcceptanceRunner, frames: AcceptanceFrameHook) -> void:
	var base: AcceptanceDrawnBase = AcceptanceDrawnBase.begin(CHECK, runner, frames)
	var steps: Array[Callable] = []
	for pilots: int in TEAMS:
		steps.append(_show.bind(base, pilots))
		steps.append(_look.bind(base, pilots, TEAMS[pilots]))
	steps.append(_show.bind(base, FLOWN_ON_PILOTS, true))
	steps.append(_look.bind(base, FLOWN_ON_PILOTS, FLOWN_ON))
	var destroyed: DestroyedWiring = runner.main.get("destroyed") as DestroyedWiring
	frames.on_end(func() -> void: _put_back(destroyed))
	base.run(frames, steps)


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	# The checks after this one find the scene's end screens as they were.
	_put_back(runner.main.get("destroyed") as DestroyedWiring)
	return AcceptanceDrawnBase.judge(CHECK, runner, measurements)


static func _put_back(destroyed: DestroyedWiring) -> void:
	if destroyed == null:
		return
	destroyed.reset()
	destroyed.escape.in_coop = false
	destroyed.escape.coop_run = null


## Plays the scene's escape screen for `pilots` ships out of level 2 until its prompt shows.
## `flown_on`: out of level 3 of a kept run launched again at level 2.
static func _show(base: AcceptanceDrawnBase, pilots: int, flown_on: bool = false) -> String:
	var destroyed: DestroyedWiring = base.runner.main.get("destroyed") as DestroyedWiring
	if destroyed == null or destroyed.escape.screen == null:
		return "the scene has no escape screen"
	destroyed.reset()
	destroyed.escape.in_coop = true
	destroyed.escape.coop_run = _flown_on() if flown_on else _second_level()
	var ended: LocalSession = _escaped(pilots)
	for frame: int in RUN_CHECK.WAIT_FRAMES:
		RUN_CHECK._end_frame(base.runner, destroyed, ended, false)
		if destroyed.escape.screen.prompt_visible():
			return ""
	return "the escape screen of %d pilots never offered its press" % pilots


static func _look(base: AcceptanceDrawnBase, pilots: int, shot_name: String) -> String:
	var end: EscapeEndWiring = (base.runner.main.get("destroyed") as DestroyedWiring).escape
	var screen: EscapeScreen = end.screen
	var rows: EndScreenIconRows = screen.list_rows()
	var problem: String = AcceptanceRowsOnBoard.problem(rows, screen.scene())
	base.measured["rows_flown_on" if shot_name == FLOWN_ON else "rows_%d_pilots" % pilots] = rows.row_count()
	if rows.row_count() != pilots + 2:
		problem = "%d rows, not the team's, one for each pilot and what was kept" % rows.row_count()
	elif rows.heading_text(pilots + 1) != end.lists.look["since_launch_heading" if shot_name == FLOWN_ON else "kept_heading"]:
		problem = "what was kept is headed \"%s\"" % rows.heading_text(pilots + 1)
	if problem != "":
		return "the escape of %d pilots: %s" % [pilots, problem]
	base.summary = "the rows of two and of four pilots stand on the board"
	return SCENE_CHECK._shoot(base, shot_name, screen)


static func _second_level() -> CoopRun:
	var team: CoopRun = CoopRun.new(RUN_SEED, true)
	team.choose(team.escape_for_choice(KEPT.duplicate())[0])
	team.begin_level()
	return team


static func _flown_on() -> CoopRun:
	var team: CoopRun = CoopRun.new(RUN_SEED, true)
	for haul: Dictionary in [{}, KEPT] as Array[Dictionary]:
		team.launched_at = team.state.level_index
		team.choose(team.escape_for_choice(haul.duplicate())[0])
		team.begin_level()
	return team


## A level that all `pilots` ships have escaped, each with its haul.
static func _escaped(pilots: int) -> LocalSession:
	var session: LocalSession = LocalSession.new()
	var others: Array[ShipInputSource] = []
	for other: int in pilots - 1:
		others.append(ShipInputSource.new())
	session.fly_ships(Replay.new(1, pilots), others)
	session.sim.rescue = MinerRescue.new()
	for ship: int in pilots:
		session.sim.ships[ship].escaped = true
		session.sim.ships[ship].taken.merge(TAKEN[ship])
		session.sim.rescue.carried.append(MINERS[ship])
		for kind: String in TAKEN[ship]:
			session.sim.collected[kind] = int(session.sim.collected.get(kind, 0)) + int(TAKEN[ship][kind])
	return session
