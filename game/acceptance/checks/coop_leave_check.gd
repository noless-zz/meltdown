extends RefCounted

## The `coop_leave` check (#3001, RUN-7, MP-8, COOP-4, decision record 0005): the
## menu's "Return to base" takes a joiner out of a co-op level. In
## `suites/m5.json`:
##
##     {"id": "coop_leave", "run": 12345, "replay": "res://...craft_and_fit_idle.replay",
##      "checks": ["no_script_errors", "coop_leave"]}
##
## After the replay a host and a joiner (`AcceptanceCoopRunPair`) fly the team's
## run in-process and the scene takes the joiner's seat. A test checklist step that
## flies a level must leave its page open and say why (#3113). The menu button, the
## stick and A choose the row, which no row that flies alone may stand beside
## (#3002: Level, Restart level, Flight test); the armed row must say that this leaves the team
## (one screenshot), and the second press must open the base with the reason, that
## nothing was banked (#3208) and Rejoin on the Co-op station, the solo run as it was, no loss recorded, and the
## host flying on with the pilot marked as dropped. No profile or fitting is
## written over the player's. Screenshots are skipped on a headless display.

const CHECK: String = "coop_leave"
const MENU_CHECK: GDScript = preload("res://acceptance/checks/menu_at_base_check.gd")
const STATION_CHECK: GDScript = preload("res://acceptance/checks/coop_station_check.gd")
const SHIP_CHECK: GDScript = preload("res://acceptance/checks/fitting_ship_check.gd")
const DOWN: Vector2 = Vector2(0.0, -1.0)
## More presses than the menu has rows.
const MOST_PRESSES: int = 64
## The fade to the base takes a quarter of a second; real time, as the menu's clock is.
const HOME_MSEC: int = 5000


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func frame_work() -> Dictionary[String, Callable]:
	return {CHECK: _start}


## In steps with drawn frames between, so the picture has its words (#3232).
static func _start(step: AcceptanceStep, runner: AcceptanceRunner, frames: AcceptanceFrameHook) -> void:
	var seat: AcceptanceCoopSeat = AcceptanceCoopSeat.take(CHECK, runner, frames, STATION_CHECK.PROFILE_FILE,
		STATION_CHECK.FITTING_FILE)
	var steps: Array[Callable] = AcceptancePicture.show_and_take(seat.base, SHIP_CHECK.SHOT_FOLDER, "%s_coop_leave.png" % step.id,
		"screenshot_asked", seat.in_game(_ask.bind(seat, step.run_seed)))
	steps.append(seat.in_game(_go_home.bind(seat)))
	seat.base.run(frames, steps)


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	return AcceptanceDrawnBase.judge(CHECK, runner, measurements)


## The first press on the row, in the level.
static func _ask(seat: AcceptanceCoopSeat, run_seed: int) -> String:
	var problem: String = seat.sit(run_seed)
	if problem != "":
		return problem
	var main: Node = seat.main
	var pair: AcceptanceCoopRunPair = seat.pair
	var menu: DevMenuWiring = main.get("dev_menu") as DevMenuWiring
	for flight: CoopFlight in [pair.host, pair.bot]:
		flight.coop.client.heads.source = func() -> Vector3: return Vector3.FORWARD
	if not pair._until(func() -> bool: return pair.host.coop.others.dropped() == [false] \
			and pair.host.coop.client.heads.directions.has(1)):
		return "the host never heard the joiner's head"
	CoopRunStats.follow(seat.level_start)  # The team's run counts as started (#2997); leaving it must count no loss.
	seat.kept["solo"] = _solo(seat.level_start.run)
	var refused: String = _checklist_refuses(main, seat.base.measured)
	if refused != "":
		return refused
	MENU_CHECK.tap(main)
	if not menu.is_open() or not _to_row(main, menu.menu.model):
		return "the menu shows no Return to base in the co-op level"
	var listed: Array = menu.menu.model.rows.rows().map(func(row: int) -> String:
		return "back" if row < 0 else str(menu.menu.model.spec.entries[row]["kind"]))
	seat.base.measured["mine_rows"] = listed
	if listed != ["back", DevMenuSpec.KIND_RETURN]:
		return "the Mine section lists %s in the co-op level" % [listed]
	_press(main, {"buttons": {MENU_CHECK.A: true}})
	seat.base.measured["asked"] = menu.menu.model.return_text("")
	return ""


## Judges what the row asks; the second press must bring the pilot home.
static func _go_home(seat: AcceptanceCoopSeat) -> String:
	var main: Node = seat.main
	var pair: AcceptanceCoopRunPair = seat.pair
	var hub: HubWiring = seat.base.hub
	var run: RunWiring = seat.level_start.run
	var problem: String = asked_problem(seat)
	if problem != "":
		return problem
	_press(main, {"buttons": {MENU_CHECK.A: true}})
	var until: int = Time.get_ticks_msec() + HOME_MSEC
	while not hub.is_open() and Time.get_ticks_msec() < until:
		MENU_CHECK.frame(main, {})
		pair.tick()
		OS.delay_msec(1)
	pair.bot = null  # The base closed its game.
	if not hub.is_open() or seat.level_start.coop_flown != null:
		return "the second press did not bring the pilot home"
	var rows: Array[Dictionary] = hub.coop.rows()
	var station: Array = rows.map(func(row: Dictionary) -> String: return str(row["text"]))
	seat.base.measured["station"] = station
	if not str(rows[0]["text"]).contains(RunAbandon.LEFT_REASON) or rows[1].get("action", "") != CoopStationRows.REJOIN:
		return "the Co-op station shows %s" % [station]
	if str(rows[0]["text"]) != says(hub, CoopStationRows.ENDED_EARLY):
		return "the level was not banked, and the station says \"%s\"" % rows[0]["text"]
	if _solo(run) != seat.kept["solo"]:
		return "the solo run was %s and is %s" % [seat.kept["solo"], _solo(run)]
	var tick: int = pair.host.coop.host.sim.tick
	if not pair._until(func() -> bool: return pair.host.coop.others.dropped() == [true] \
			and pair.host.coop.host.sim.tick > tick + 60):
		return "the host did not fly on with the pilot marked as gone"
	seat.base.summary = "the joiner left from the menu, is offered Rejoin and the solo run is as it was"
	return ""


## What is wrong with the open menu's armed row, which must say that this leaves the team, or "".
static func asked_problem(seat: AcceptanceCoopSeat) -> String:
	var menu: DevMenuWiring = seat.main.get("dev_menu") as DevMenuWiring
	var asked: String = seat.base.measured["asked"]
	if menu.is_open() and asked == menu.menu.model.spec.confirm_leave_team_text:
		return ""
	return "the first press asked \"%s\"" % asked


## Presses A on the shipped checklist's first step that flies a level: the page must
## stay open with the reason and nothing else fly. A release build has no checklist.
static func _checklist_refuses(main: Node, measurements: Dictionary) -> String:
	var checklist: ChecklistWiring = main.get("checklist") as ChecklistWiring
	if checklist == null or checklist.page == null:
		return ""
	var steps: Array[ChecklistStep] = checklist.checklist.steps
	var index: int = steps.find_custom(func(each: ChecklistStep) -> bool:
		return ChecklistWiring.menu_choice(each).begins_with(DevMenuModel.LEVEL_PREFIX))
	if index < 0:
		return "the shipped checklist has no step that flies a level"
	checklist.open()
	MENU_CHECK.frame(main, {})  # The press that opened it is let go.
	checklist.model.show_step(index)
	checklist.model.choice = checklist.model.choices().find(ChecklistPageModel.DO)
	_press(main, {"buttons": {MENU_CHECK.A: true}})
	var shown: String = checklist.page.text()
	var stayed: bool = checklist.is_open()
	checklist.close()
	MENU_CHECK.frame(main, {})  # Lets go of the page's pause.
	measurements["checklist_step"] = steps[index].id
	var reason: String = "Only when flying alone: %s" % steps[index].action_text()
	if stayed and shown.contains(reason):
		return ""
	return "checklist step %s left the page %s, without \"%s\"" % [steps[index].id, "open" if stayed else "pinned", reason]


## The Co-op station's words of the key `words` for a pilot who left the team (#3208).
static func says(hub: HubWiring, words: String) -> String:
	return str(hub.coop.rows_maker.labels[words]).replace("{reason}", RunAbandon.LEFT_REASON)


## What must not change in the solo run waiting at the base.
static func _solo(run: RunWiring) -> String:
	return "%s, level %d, banked %s, stats %s" % [run.level_source(), run.state.level_index, run.profile.banked,
		run.profile.stats.to_dict()]


## Steps the open menu to the Return to base row, through its section.
static func _to_row(main: Node, model: DevMenuModel) -> bool:
	for press: int in MOST_PRESSES:
		if model.kind() == DevMenuSpec.KIND_RETURN:
			return true
		var section: int = DevMenuRows.section_of(model.selected)
		if section != -1 and (model.spec.sections[section]["kinds"] as Array).has(DevMenuSpec.KIND_RETURN):
			_press(main, {"buttons": {MENU_CHECK.A: true}})
		else:
			_press(main, {"right_stick": DOWN})
	return false


static func _press(main: Node, changes: Dictionary) -> void:
	MENU_CHECK.frame(main, changes)
	MENU_CHECK.frame(main, {})
