extends RefCounted

## The `coop_leave_shaft` check (#3110, RUN-1, RUN-7, MP-8, COOP-5, decision record
## 0005): the menu's "Return to base" takes a joiner out while the team chooses its
## next shaft. In `suites/m5.json`:
##
##     {"id": "coop_leave_shaft", "run": 12345, "replay": "res://...craft_and_fit_idle.replay",
##      "checks": ["no_script_errors", "coop_leave_shaft"]}
##
## After the replay a host and a joiner (`AcceptanceCoopRunPair`) fly the team's run
## in-process, the scene takes the joiner's seat and both ships escape level 1. A on
## the scene's escape screen, once the host has pressed too (#3152), opens the shaft panel, and after the dig the menu button,
## the stick and A choose the row (`coop_leave`'s own presses). The armed row must say
## that this leaves the team (one screenshot, over the shaft panel, of which nothing
## may show over the menu, #3302); the second press
## must open the base at once, the panel closed, with the reason, that the
## haul is kept (#3208) and Rejoin on the Co-op station, and the escape banked and counted once with no win and no loss. The
## host's choice must stay open. Only scratch profiles are written. Screenshots are
## skipped on a headless display.

const CHECK: String = "coop_leave_shaft"
const LEAVE_CHECK: GDScript = preload("res://acceptance/checks/coop_leave_check.gd")
const MENU_CHECK: GDScript = preload("res://acceptance/checks/menu_at_base_check.gd")
const STATION_CHECK: GDScript = preload("res://acceptance/checks/coop_station_check.gd")
const SHIP_CHECK: GDScript = preload("res://acceptance/checks/fitting_ship_check.gd")
## The escape screen's hold and the dig are a few seconds each; 30 s of frames is ample.
const WAIT_FRAMES: int = 1800
## What the team carries out of level 1.
const HAUL: Dictionary = {"scrap_alloy": 3}


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func frame_work() -> Dictionary[String, Callable]:
	return {CHECK: _start}


## In steps with drawn frames between, so the picture has its words (#3232).
static func _start(step: AcceptanceStep, runner: AcceptanceRunner, frames: AcceptanceFrameHook) -> void:
	var seat: AcceptanceCoopSeat = AcceptanceCoopSeat.take(CHECK, runner, frames, STATION_CHECK.PROFILE_FILE,
		STATION_CHECK.FITTING_FILE)
	var steps: Array[Callable] = AcceptancePicture.show_and_take(seat.base, SHIP_CHECK.SHOT_FOLDER,
		"%s_coop_leave_shaft.png" % step.id, "screenshot_asked", seat.in_game(_ask.bind(seat, step.run_seed)))
	steps.append(seat.in_game(_go_home.bind(seat)))
	seat.base.run(frames, steps)


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	return AcceptanceDrawnBase.judge(CHECK, runner, measurements)


## Ends level 1 for both and opens the scene's shaft panel.
static func _to_the_choice(seat: AcceptanceCoopSeat) -> String:
	var main: Node = seat.main
	var pair: AcceptanceCoopRunPair = seat.pair
	var destroyed: DestroyedWiring = main.get("destroyed") as DestroyedWiring
	CoopRunStats.follow(seat.level_start)  # The team's run counts as started (#2997) before `_ask` reads the counts.
	for sim: Sim in [pair.host.coop.host.sim, pair.host.agreed_sim(), pair.bot.agreed_sim()]:
		sim.collected.assign(HAUL)
		for ship: ShipState in sim.ships:
			ship.escaped = true
	if not _frames_until(main, pair, func() -> bool: return destroyed.escape.sequence.prompt_shown()):
		return "the joiner's escape screen never offered its press"
	MENU_CHECK.frame(main, {})
	MENU_CHECK.frame(main, {"buttons": {MENU_CHECK.A: true}})
	pair.host.escape_ready.goes_on(true)  # The host presses.
	if not _frames_until(main, pair, destroyed.escape.choice.is_open):
		return "A on the escape screen opened no shaft panel"
	pair.host.coop_run.escape_for_choice(HAUL)
	if not _frames_until(main, pair, func() -> bool: return destroyed.escape.choice.choosing()):
		return "the shaft panel never showed after the dig"
	return ""


## The first press on the row, over the shaft panel.
static func _ask(seat: AcceptanceCoopSeat, run_seed: int) -> String:
	var problem: String = seat.sit(run_seed)
	if problem == "":
		problem = _to_the_choice(seat)
	if problem != "":
		return problem
	var main: Node = seat.main
	var menu: DevMenuWiring = main.get("dev_menu") as DevMenuWiring
	var own: RunWiring = seat.level_start.run
	var want: Dictionary = own.profile.stats.to_dict()
	want["levels_escaped"] += 1
	want["deepest_level"] = maxi(want["deepest_level"], 1)
	want["components_banked"] += int(HAUL["scrap_alloy"])
	seat.kept["stats"] = want
	seat.kept["source"] = own.level_source()
	MENU_CHECK.tap(main)
	if not menu.is_open() or menu.menu.model.place != DevMenuPlaces.SHAFT or not LEAVE_CHECK._to_row(main, menu.menu.model):
		return "the menu shows no Return to base at the shaft choice"
	LEAVE_CHECK._press(main, {"buttons": {MENU_CHECK.A: true}})
	seat.base.measured["asked"] = menu.menu.model.return_text("")
	return ""


## Judges what the row asks; the second press must bring the pilot home at once.
static func _go_home(seat: AcceptanceCoopSeat) -> String:
	var main: Node = seat.main
	var pair: AcceptanceCoopRunPair = seat.pair
	var hub: HubWiring = seat.base.hub
	var own: RunWiring = seat.level_start.run
	var choice: ShaftChoiceWiring = (main.get("destroyed") as DestroyedWiring).escape.choice
	var problem: String = AcceptanceMenuCovers.problem((main.get("dev_menu") as DevMenuWiring).menu)
	if problem == "":
		problem = LEAVE_CHECK.asked_problem(seat)
	if problem != "":
		return problem
	MENU_CHECK.frame(main, {"buttons": {MENU_CHECK.A: true}})
	if not hub.is_open() or choice.is_open():
		return "the second press left the base %s and the shaft panel %s" % ["open" if hub.is_open() else "shut",
			"open" if choice.is_open() else "closed"]
	pair.bot = null  # The base closed its game.
	MENU_CHECK.frame(main, {})
	var rows: Array[Dictionary] = hub.coop.rows()
	var station: Array = rows.map(func(row: Dictionary) -> String: return str(row["text"]))
	seat.base.measured["station"] = station
	if not str(rows[0]["text"]).contains(RunAbandon.LEFT_REASON) or rows[1].get("action", "") != CoopStationRows.REJOIN:
		return "the Co-op station shows %s" % [station]
	if str(rows[0]["text"]) != LEAVE_CHECK.says(hub, CoopStationRows.ENDED_KEPT):
		return "the level was banked, and the station says \"%s\"" % rows[0]["text"]
	var stats: Dictionary = own.profile.stats.to_dict()
	seat.base.measured["stats"] = stats
	if stats != seat.kept["stats"] or own.level_source() != seat.kept["source"]:
		return "the pilot's statistics are %s, expected %s; their run is %s, was %s" % [stats, seat.kept["stats"],
			own.level_source(), seat.kept["source"]]
	if not pair._until(func() -> bool: return pair.host.coop.others.dropped() == [true]):
		return "the host does not see the joiner as gone"
	seat.base.summary = "the joiner left at the shaft choice, keeps the escape and is offered Rejoin"
	return "" if pair.host.coop_run.awaits_choice() else "the host's own choice closed"


static func _frames_until(main: Node, pair: AcceptanceCoopRunPair, done: Callable) -> bool:
	for waited: int in WAIT_FRAMES:
		if done.call():
			return true
		MENU_CHECK.frame(main, {})
		CoopEscapeTogether.follow(pair.host, 0)
		pair.tick()
	return done.call()
