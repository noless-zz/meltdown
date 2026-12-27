extends RefCounted

## The menu's "Return to base" while a co-op team chooses its next shaft (#3110,
## MP-8, RUN-1, RUN-7, COOP-5, CMF-8): shown to the host and to a joiner, never in
## solo; the escape before is banked once and the run is neither won nor lost. The
## flows run two pilots from their bases over 127.0.0.1, with the scene's own end
## screens and shaft panels (`CoopShaftPilots`), and leave as the menu does.

const RUN_SEED: int = 12345
const TEAM_SEED: int = 3110
const LEFT: String = "you left the team"
const HOST_LEFT: String = "the host left the game"
const ENDED: String = "you ended the game for everyone"


func test_the_row_shows_until_a_shaft_is_taken() -> String:
	var asks: Dictionary[bool, String] = {true: "Confirm: end game for all", false: "Confirm: leave the team"}
	for hosts: bool in asks:
		var flight: CoopFlight = CoopFlight.hosting(null, []) if hosts else CoopFlight.joining(
			CoopLaunch.new(RUN_SEED, RunWiring.new(RUN_SEED).state.current_level_seed(), [], 3), "127.0.0.1", [])
		if hosts:
			flight.start_run(RUN_SEED)
		var level_start: LevelStart = LevelStart.new()
		level_start.run = RunWiring.new(RUN_SEED)
		level_start.coop_flown = flight
		level_start.source = flight.level_path()
		flight.coop = HostedCoop.new()
		flight.coop.client = NetClient.new(Sim.new(RUN_SEED, 2))
		flight.agreed_sim().ships[0].escaped = true
		flight.agreed_sim().ships[1].escaped = true
		if _model(level_start, DevMenuPlaces.END).run_shown:
			return "the row shows on the escape screen, before the choice (host %s)" % hosts
		var offer: Array[String] = flight.coop_run.escape_for_choice({})
		var model: DevMenuModel = _model(level_start, DevMenuPlaces.SHAFT)
		if not DevMenuWalk.select(model, DevMenuSpec.KIND_RETURN):
			return "no row at the shaft choice (host %s)" % hosts
		if DevMenuWalk.tap(model, DevMenuModel.CONFIRM) != "" or model.return_text("") != asks[hosts]:
			return "the first press asks \"%s\"" % model.return_text("")
		if DevMenuWalk.tap(model, DevMenuModel.CONFIRM) != DevMenuModel.RETURN:
			return "the second press did nothing (host %s)" % hosts
		if hosts:
			flight.coop_run.choose(offer[0])
		else:
			flight.coop_run.take_host_choice(1, offer[0], 0)
		if _model(level_start, DevMenuPlaces.SHAFT).run_shown:
			return "the row shows for a level already left behind (host %s)" % hosts
	return ""


## Also where the run's next level has the very source flown before.
func test_the_solo_shaft_choice_has_no_such_row() -> String:
	var level_start: LevelStart = LevelStart.new()
	level_start.run = RunWiring.new(RUN_SEED)
	level_start.run.escape_for_choice({})
	level_start.source = level_start.run.level_source()
	var model: DevMenuModel = _model(level_start, DevMenuPlaces.SHAFT)
	if model.run_shown or DevMenuWalk.select(model, DevMenuSpec.KIND_RETURN):
		return "the solo shaft choice offers the row"
	return ""


func test_a_joiner_leaves_the_team_flies_on_and_they_rejoin_on_level_two() -> String:
	var team: CoopShaftPilots = CoopShaftPilots.new(TEAM_SEED)
	var problem: String = team.fly_to_choice(0)
	if problem == "":
		problem = team.leave(1, LEFT)
	if problem == "":
		problem = team.counted_once(1, 1)
	if problem == "":
		problem = team.pick(0)
	var handoff: CoopHandoff = team.pilots[0].flight().coop.handoff if problem == "" else null
	if problem == "" and handoff == null:
		problem = "the pick did not open level 2"
	if problem == "" and not team.until(func() -> bool: return team.flies(0, 1)):
		problem = "the host never flew level 2 without the joiner"
	if problem == "" and (not handoff.told.is_empty() or handoff.missed != [1]):
		problem = "the next level waited for the joiner who left"
	if problem == "":
		problem = team.rejoin(1)
	if problem == "" and not team.until(func() -> bool: return team.flies(1, 1)):
		problem = "the joiner did not come back on level 2"
	if problem == "" and team.pilots[1].flight().coop.client.own_ship != 1:
		problem = "the joiner came back on ship %d" % team.pilots[1].flight().coop.client.own_ship
	if problem == "":
		problem = team.counted_once(1, 1)
	team.stop()
	return problem


## The choice into the run's last level: back in the level just escaped, its escape
## leads to the shafts again and not to a won run.
func test_a_joiner_back_before_the_pick_chooses_with_the_team() -> String:
	var team: CoopShaftPilots = CoopShaftPilots.new(TEAM_SEED)
	var problem: String = team.fly_to_choice(1)
	var offer: Array[String] = []
	if problem == "":
		offer = team.pilots[1].flight().coop_run.state.offer()
		problem = team.leave(1, LEFT)
	if problem == "":
		problem = team.rejoin(1)
	var end: EscapeEndWiring = team.ends[1].escape
	if problem == "" and not team.until(func() -> bool: return end.sequence.prompt_shown()):
		problem = "the joiner back never saw the escape again"
	if problem == "" and (end.run_won() or end.to_base):
		problem = "the joiner back reads that the run is won, or that the press leads home"
	if problem == "" and end.next_prompt(false) != end.lists.shaft_prompt(false):
		problem = "the joiner back reads \"%s\"" % end.next_prompt(false)
	if problem == "" and EscapeEndWiring.escaped_index(end.flown()) != 1:
		problem = "the escape shown counts as level index %d's" % EscapeEndWiring.escaped_index(end.flown())
	if problem == "" and end.lists_shown.contains(end.lists.kept_text({"scrap_alloy": 4})):
		problem = "this level's haul is listed as kept from before: %s" % end.lists_shown
	if problem == "":
		problem = team.press_on(1)
	if problem == "" and team.pilots[1].flight().coop_run.state.offer() != offer:
		problem = "the joiner back is offered %s, was %s" % [team.pilots[1].flight().coop_run.state.offer(), offer]
	if problem == "":
		problem = team.pick(1)
	if problem == "" and not team.until(func() -> bool: return team.flies(0, 2) and team.flies(1, 2)):
		problem = "the team did not fly the last level together"
	if problem == "":
		problem = team.counted_once(1, 2)
	team.stop()
	return problem


## A joiner's pick that reaches the host on the very frame does not undo the press.
func test_a_host_who_leaves_brings_the_joiner_home_with_the_reason() -> String:
	var team: CoopShaftPilots = CoopShaftPilots.new(TEAM_SEED)
	var problem: String = team.fly_to_choice(0)
	if problem == "":
		var run: CoopRun = team.pilots[0].flight().coop_run
		team.pilots[0].flight().coop.host.shaft_picks.append({"ship": 1, "level_index": run.state.level_index,
			"kind": run.state.offer()[0]})
		problem = team.leave(0, ENDED)
	if problem == "" and team.pilots[0].hub.coop.rejoin != null:
		problem = "the host is offered Rejoin to a game that has ended"
	if problem == "" and not team.until(func() -> bool: return team.pilots[1].hub.is_open()):
		problem = "the joiner was left at the shaft choice"
	if problem == "" and team.ends[1].escape.choice.is_open():
		problem = "the joiner's shaft panel stayed open over the base"
	if problem == "" and not team.station_text(1).contains(HOST_LEFT):
		problem = "the joiner reads \"%s\"" % team.station_text(1)
	for player: int in 2:
		if problem == "":
			problem = team.counted_once(player, 1)
	team.stop()
	return problem


## The shipped menu as it opens at `place` over `level_start`.
static func _model(level_start: LevelStart, place: String) -> DevMenuModel:
	var model: DevMenuModel = DevMenuModel.new(DevMenuSpec.load_file(), [])
	model.place = place
	var entry: DevMenuReturn = DevMenuReturn.new()
	entry.level_start = level_start
	entry.show_on(model)
	model.open("")
	return model
