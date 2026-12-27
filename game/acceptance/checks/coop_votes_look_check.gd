extends RefCounted

## The `coop_votes_look` check (#3155, RUN-1, MP-1, CMF-8, decision records 0005
## and 0024), a part of the m5 step `coop_run`: the scene's shaft panel on the
## headset of a host in a team of three. The host votes through the panel and
## pilot 3 for another shaft, three seconds pass, and the cards must read "P1" and
## "P3" with the seconds left; then the time runs out on the equal votes, and the
## panel must say that they were drawn by lot. Each is photographed once it has
## been drawn (`AcceptanceDrawnBase`), as `<step>_votes_open.png` and
## `<step>_votes_taken.png`, and no word on a card may be one flat colour there.
## Headless there is no picture and the step says "not judged".
##
## The team's run is one of its own, kept in memory, with no game behind it: the
## votes over the network are `coop_run`'s. Whether both headsets read it at a
## glance stays a headset check.

const CHECK: String = "coop_votes_look"
const RUN_CHECK: GDScript = preload("res://acceptance/checks/coop_run_check.gd")
const BOARD_CHECK: GDScript = preload("res://acceptance/checks/coop_escape_board_check.gd")
const SCENE_CHECK: GDScript = preload("res://acceptance/checks/end_summary_scene_check.gd")
const RUN_SEED: int = 12345
const TEAM: Array[int] = [0, 1, 2]
## When the two different votes are looked at, after the first.
const LOOKED_MSEC: int = 3000


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func frame_work() -> Dictionary[String, Callable]:
	return {CHECK: _start}


static func _start(_step: AcceptanceStep, runner: AcceptanceRunner, frames: AcceptanceFrameHook) -> void:
	var base: AcceptanceDrawnBase = AcceptanceDrawnBase.begin(CHECK, runner, frames)
	var team: CoopRun = CoopRun.new(RUN_SEED, true)
	var destroyed: DestroyedWiring = runner.main.get("destroyed") as DestroyedWiring
	frames.on_end(func() -> void: _put_back(destroyed))
	_when_free(frames, base, [_vote.bind(base, team), _look.bind(base, "votes_open"), _run_out.bind(base, team),
		_look.bind(base, "votes_taken")] as Array[Callable])


## Starts `steps` once `coop_escape_board` is through: a step's frame work runs side
## by side, and both checks show something on the scene's one set of end screens.
static func _when_free(frames: AcceptanceFrameHook, base: AcceptanceDrawnBase, steps: Array[Callable]) -> void:
	var other: AcceptanceDrawnBase = frames.results.get(BOARD_CHECK.CHECK)
	if other == null or other.done or other.problem != "":
		base.run(frames, steps)
	else:
		frames.next_drawn_frame(func(_drawn: bool, _usec: int) -> void: _when_free(frames, base, steps))


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	# The checks after this one find the scene's end screens as they were.
	_put_back(runner.main.get("destroyed") as DestroyedWiring)
	return AcceptanceDrawnBase.judge(CHECK, runner, measurements)


static func _put_back(destroyed: DestroyedWiring) -> void:
	if destroyed == null:
		return
	destroyed.reset()  # Closes the panel too.
	destroyed.escape.in_coop = false
	destroyed.escape.coop_run = null


static func _choice(base: AcceptanceDrawnBase) -> ShaftChoiceWiring:
	return (base.runner.main.get("destroyed") as DestroyedWiring).escape.choice


## Opens the scene's panel on `team`'s offer and casts the two votes.
static func _vote(base: AcceptanceDrawnBase, team: CoopRun) -> String:
	var destroyed: DestroyedWiring = base.runner.main.get("destroyed") as DestroyedWiring
	destroyed.reset()
	destroyed.escape.in_coop = true
	destroyed.escape.coop_run = team
	var choice: ShaftChoiceWiring = _choice(base)
	if not choice.open(team, {}):
		return "the team's escape opened no shaft panel"
	var waited: int = 0
	while not choice.choosing() and waited < RUN_CHECK.WAIT_FRAMES:
		_frame(base, team)
		waited += 1
	_frame(base, team)
	var kinds: Array[String] = choice.model.kinds
	team.count_votes(TEAM, 0)
	if _frame(base, team, true) or not team.take_vote(2, team.state.level_index, kinds[1]):
		return "the votes were not held for the team"
	team.count_votes(TEAM, 0)
	team.count_votes(TEAM, LOOKED_MSEC)
	_frame(base, team)
	var seconds: String = str(ceili((team.vote.wait.wait_msec - LOOKED_MSEC) / 1000.0))
	return _problem(base, "votes_open", choice.look["picks"]["own_text"],
		str(choice.look["picks"]["seconds_text"]).replace(ShaftPanelPicks.SECONDS, seconds))


## The third pilot never votes: the time runs out on one vote each.
static func _run_out(base: AcceptanceDrawnBase, team: CoopRun) -> String:
	team.count_votes(TEAM, team.vote.wait.wait_msec)
	if not _frame(base, team):
		return "the panel did not take the shaft drawn"
	base.summary = "the panel shows two different votes, the seconds left and the draw"
	return _problem(base, "votes_taken", _choice(base).look["picks"]["lot_text"], "")


## What the panel reads, kept as `what`, or how it differs from the strip `said` and the time `seconds`.
static func _problem(base: AcceptanceDrawnBase, what: String, said: String, seconds: String) -> String:
	var panel: ShaftPanel = _choice(base).panel
	var read: Array = [panel.votes().texts_on(0), panel.votes().texts_on(1), panel.pick_text(), panel.votes().seconds_text()]
	base.measured[what] = str(read)
	var want: Array = [PackedStringArray(["P1"]), PackedStringArray(["P3"]), said, seconds]
	return "" if read == want else "the panel reads %s, not %s" % [read, want]


static func _look(base: AcceptanceDrawnBase, shot_name: String) -> String:
	return SCENE_CHECK._shoot(base, shot_name, _choice(base).panel.votes())


## One frame of the scene's panel over the dark it has behind it in a run, with
## A `pressed` or not; true when it took a shaft.
static func _frame(base: AcceptanceDrawnBase, team: CoopRun, pressed: bool = false) -> bool:
	var main: Node = base.runner.main
	var values: Dictionary = ControllerSampler.idle_values()
	values["buttons"] = {DestroyedWiring.RESTART_BUTTON: pressed}
	(main.get("fade_overlay") as FadeOverlay).set_alpha(1.0)
	_choice(base).read(values)
	return _choice(base).update(team, false, RigViews.head_point(main.get("head_recentre") as HeadRecentre), false, ShipState.TICK_DT)
