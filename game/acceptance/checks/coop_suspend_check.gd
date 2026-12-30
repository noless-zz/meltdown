extends RefCounted

## The `coop_suspend` check (#3210, RUN-8, MP-1, COOP-5, decision records 0005 and 0027):
## the host suspends the team's run from the shaft panel, and both pilots are at their
## bases. In `suites/m5.json`:
##
##     {"id": "coop_suspend", "run": 12345, "replay": "res://...craft_and_fit_idle.replay",
##      "checks": ["no_script_errors", "coop_suspend"]}
##
## After the replay a host and a joiner (`AcceptanceCoopRunPair`) fly the team's run
## in-process, with the scene in the host's seat and the joiner at a base of their own that
## is not drawn. Both escape level 1 and press on to the shaft panel. The stick goes down
## to the host's last row and A is pressed: the row must ask, with nothing saved (one
## screenshot), while the joiner's panel has no row but the line. The second press must
## save the run before level 2 and bring both home, each reading that the run is kept, with
## the haul banked once. Scratch files hold the profile, the fitting and the kept run.
## Screenshots are skipped on a headless display.

const CHECK: String = "coop_suspend"
const MENU_CHECK: GDScript = preload("res://acceptance/checks/menu_at_base_check.gd")
const SHIP_CHECK: GDScript = preload("res://acceptance/checks/fitting_ship_check.gd")
const PROFILE_FILE: String = "user://meltdown_acceptance_coop_suspend_profile.json"
const FITTING_FILE: String = "user://meltdown_acceptance_coop_suspend_fitting.json"
const KEPT_FILE: String = "user://meltdown_acceptance_coop_suspend_run.json"
## The escape screen's hold and the dig are a few seconds each; 30 s of frames is ample.
const WAIT_FRAMES: int = 1800
## What the team carries out of level 1.
const HAUL: Dictionary = {"scrap_alloy": 3}


## The joiner's side of the scene: a base, end screens and a level start, never drawn.
class JoinerBase:
	extends RefCounted

	var hub: HubWiring = HubWiring.new()
	var level_start: LevelStart = LevelStart.new()
	var ends: DestroyedWiring = DestroyedWiring.new()

	func _init(flight: CoopFlight) -> void:
		level_start.run = RunWiring.new(1)
		level_start.coop_flown = flight
		hub.level_start = level_start
		hub.coop = CoopStation.new(hub.coop_ship)

	func step(session: LocalSession, pressed: bool) -> void:
		if hub.is_open():
			return
		var values: Dictionary = ControllerSampler.idle_values()
		values["buttons"] = {MENU_CHECK.A: pressed}
		ends.read_buttons(ends.escape.read(values)["buttons"])
		LevelChange.due(hub, ends, level_start, session, HeadRecentre.new(), MENU_CHECK.FRAME, false)

	func stop() -> void:
		hub.coop.stop()
		if hub.panel != null:
			hub.panel.free()


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func frame_work() -> Dictionary[String, Callable]:
	return {CHECK: _start}


static func _start(step: AcceptanceStep, runner: AcceptanceRunner, frames: AcceptanceFrameHook) -> void:
	var seat: AcceptanceCoopSeat = AcceptanceCoopSeat.take(CHECK, runner, frames, PROFILE_FILE, FITTING_FILE)
	if seat.base.problem != "":
		return
	var row: CoopSuspendRow = _choice(seat).team_row
	var own: CoopRunSaveStore = row.store
	row.store = CoopRunSaveStore.new(KEPT_FILE)
	row.store.discard()
	frames.on_end(func() -> void:
		row.store.discard()
		row.store = own
		if seat.kept.has("joiner"):
			(seat.kept["joiner"] as JoinerBase).stop())
	var steps: Array[Callable] = AcceptancePicture.show_and_take(seat.base, SHIP_CHECK.SHOT_FOLDER,
		"%s_coop_suspend.png" % step.id, "screenshot_asked", seat.in_game(_ask.bind(seat, step.run_seed)))
	steps.append(seat.in_game(_go_home.bind(seat)))
	seat.base.run(frames, steps)


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	return AcceptanceDrawnBase.judge(CHECK, runner, measurements)


static func _choice(seat: AcceptanceCoopSeat) -> ShaftChoiceWiring:
	return (seat.main.get("destroyed") as DestroyedWiring).escape.choice


## Launches the team's run with the scene as its host, and ends level 1 for both, up to
## the open shaft panels. "" or what went wrong.
static func _to_the_choice(seat: AcceptanceCoopSeat, run_seed: int) -> String:
	var problem: String = seat.sit(run_seed)
	if problem != "":
		return problem
	var pair: AcceptanceCoopRunPair = seat.pair
	seat.level_start.coop_flown = pair.host
	seat.level_start.source = pair.host.level_path()
	seat.main.set("session", pair.host_session)
	var joiner: JoinerBase = JoinerBase.new(pair.bot)
	seat.kept["joiner"] = joiner
	for sim: Sim in [pair.host.coop.host.sim, pair.host.agreed_sim(), pair.bot.agreed_sim()]:
		sim.collected.assign(HAUL)
		for ship: ShipState in sim.ships:
			ship.escaped = true
	var destroyed: DestroyedWiring = seat.main.get("destroyed") as DestroyedWiring
	if not _frames_until(seat, func() -> bool:
			return destroyed.escape.sequence.prompt_shown() and joiner.ends.escape.sequence.prompt_shown()):
		return "the escape screens never offered their press"
	_frame(seat, {})
	_frame(seat, {"buttons": {MENU_CHECK.A: true}}, true)
	if not _frames_until(seat, func() -> bool:
			return _choice(seat).choosing() and joiner.ends.escape.choice.choosing()):
		return "the shaft panels never opened for both"
	return ""


## The first press on the row.
static func _ask(seat: AcceptanceCoopSeat, run_seed: int) -> String:
	var problem: String = _to_the_choice(seat, run_seed)
	if problem != "":
		return problem
	var choice: ShaftChoiceWiring = _choice(seat)
	var joiners: ShaftPanelModel = (seat.kept["joiner"] as JoinerBase).ends.escape.choice.model
	seat.base.measured["joiner_reads"] = joiners.aside
	if joiners.kinds.has(RunSuspend.ROW_KIND) or joiners.aside != choice.team_row.words["joiner_text"]:
		return "the joiner's panel lists %s and says \"%s\"" % [joiners.kinds, joiners.aside]
	for step: int in choice.model.kinds.size():
		_frame(seat, {"right_stick": Vector2(0.0, -1.0)})
		_frame(seat, {})
	if choice.model.selected() != RunSuspend.ROW_KIND:
		return "the stick went down to %s, not to the row" % choice.model.selected()
	_frame(seat, {"buttons": {MENU_CHECK.A: true}})
	_frame(seat, {})
	var asked: PackedStringArray = choice.panel.shaft_texts()
	seat.base.measured["asked"] = " / ".join(asked + choice.panel.detail_texts())
	if asked.size() != 1 or not asked[0].ends_with(choice.team_row.words["ask_text"]):
		return "after the first press the row reads %s" % [asked]
	if choice.team_row.store.has_save() or not seat.pair.host.coop_run.vote.votes.is_empty():
		return "the first press saved the run or counted as a vote"
	return ""


## The second press, and both pilots at their bases.
static func _go_home(seat: AcceptanceCoopSeat) -> String:
	var pair: AcceptanceCoopRunPair = seat.pair
	var joiner: JoinerBase = seat.kept["joiner"]
	var store: CoopRunSaveStore = _choice(seat).team_row.store
	var team: CoopRun = pair.host.coop_run
	var before: Array[int] = [_banked(seat.level_start), _banked(joiner.level_start)]
	_frame(seat, {"buttons": {MENU_CHECK.A: true}})
	var saved: CoopRunSave = store.read()
	if saved == null or saved.run_seed != team.state.plan.run_seed or saved.next_level != 2:
		return "the second press kept %s" % (saved.to_json() if saved != null else "no run: %s" % store.message)
	if not _frames_until(seat, func() -> bool: return seat.base.hub.is_open() and joiner.hub.is_open()):
		return "the base is %s for the host and %s for the joiner" % [_open_word(seat.base.hub), _open_word(joiner.hub)]
	if _choice(seat).is_open():
		return "the shaft panel is still open at the base"
	var hubs: Array[HubWiring] = [seat.base.hub, joiner.hub]
	var starts: Array[LevelStart] = [seat.level_start, joiner.level_start]
	var reasons: Array[String] = [CoopRunSuspend.HOST_REASON, CoopRunSuspend.KEPT_REASON]
	for pilot: int in hubs.size():
		var read: String = str(hubs[pilot].coop.rows()[0]["text"])
		seat.base.measured["station_%s" % ["host", "joiner"][pilot]] = read
		if read != str(hubs[pilot].coop.rows_maker.labels[CoopStationRows.ENDED_KEPT]).replace("{reason}", reasons[pilot]):
			return "pilot %d reads \"%s\"" % [pilot + 1, read]
		if _banked(starts[pilot]) != before[pilot] + int(HAUL["scrap_alloy"]):
			return "pilot %d has %d banked, had %d before" % [pilot + 1, _banked(starts[pilot]), before[pilot]]
	seat.base.summary = "the host was asked, suspended the run before level 2, and both are at the base with the haul"
	return ""


static func _banked(level_start: LevelStart) -> int:
	return level_start.run.profile.count_of("scrap_alloy")


static func _open_word(hub: HubWiring) -> String:
	return "open" if hub.is_open() else "shut"


static func _frames_until(seat: AcceptanceCoopSeat, done: Callable) -> bool:
	for waited: int in WAIT_FRAMES:
		if done.call():
			return true
		_frame(seat, {})
	return done.call()


## One frame of the scene with `changes` on the host's controllers, and of the joiner with A `joiner_presses` or not.
static func _frame(seat: AcceptanceCoopSeat, changes: Dictionary, joiner_presses: bool = false) -> void:
	MENU_CHECK.frame(seat.main, changes)
	(seat.kept["joiner"] as JoinerBase).step(seat.pair.bot_session, joiner_presses)
	seat.pair.tick()
