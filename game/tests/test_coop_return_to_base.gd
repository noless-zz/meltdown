extends RefCounted

## The menu's "Return to base" in a co-op level (#3001, RUN-7, MP-1, MP-8, COOP-4,
## CMF-8): shown to the host and to a joiner, also on the lost screen while the team
## flies on; the armed row says what the press does; the pilot comes home as from a
## co-op level's end and the solo run waiting at the base is never touched. The
## network tests launch two pilots from their bases over 127.0.0.1.

const RUN_SEED: int = 12345
const JOINER_SEED: int = 2413
const TEAM_SEED: int = 3001
const FLOWN_TICKS: int = 120
const TRIES: int = 6000
## Banked on earlier levels; stays.
const BANKED: Dictionary = {"scrap_alloy": 4}


func test_the_row_shows_in_co_op_and_asks_what_it_does() -> String:
	var problems: Array[String] = []
	var asks: Dictionary[String, String] = {}
	for side: String in ["host", "joiner"]:
		for place: String in [DevMenuPlaces.MINE, DevMenuPlaces.END]:
			var model: DevMenuModel = _model(_in_coop(_host() if side == "host" else _joiner()), place)
			if not DevMenuWalk.select(model, DevMenuSpec.KIND_RETURN):
				problems.append("the %s has no row at %s" % [side, place])
				continue
			if DevMenuWalk.tap(model, DevMenuModel.CONFIRM) != "":
				problems.append("one press took the %s out" % side)
			asks[side] = model.return_text("Return to base")
			if DevMenuWalk.tap(model, DevMenuModel.CONFIRM) != DevMenuModel.RETURN:
				problems.append("the %s's second press did nothing" % side)
	if asks != {"host": "Confirm: end game for all", "joiner": "Confirm: leave the team"}:
		problems.append("the armed rows ask %s" % asks)
	return "\n".join(problems)


## The end screens of a solo run have no such row, and the words go back to solo's.
func test_solo_keeps_its_row_and_words() -> String:
	var level_start: LevelStart = LevelStart.new()
	level_start.run = RunWiring.new(RUN_SEED)
	level_start.source = level_start.run.level_source()
	if DevMenuWalk.select(_model(level_start, DevMenuPlaces.END), DevMenuSpec.KIND_RETURN):
		return "a solo run's end screen offers the row"
	var entry: DevMenuReturn = DevMenuReturn.new()
	var model: DevMenuModel = _model(_in_coop(_host()), DevMenuPlaces.MINE)
	entry.level_start = level_start
	entry.show_on(model)
	model.return_armed = true
	var asked: String = model.return_text("")
	return "" if model.run_shown and asked == "Confirm: abandon run" else "solo's row asks \"%s\"" % asked


## The level's end screen leads on once the level is over, and what it banked counts.
func test_an_ended_level_is_not_left() -> String:
	var flight: CoopFlight = _joiner()
	var level_start: LevelStart = _in_coop(flight)
	var entry: DevMenuReturn = DevMenuReturn.new()
	entry.level_start = level_start
	entry.choose(DevMenuModel.RETURN)
	if not entry.pending():
		return "the return did not start"
	entry.advance(1.0)
	flight.coop = HostedCoop.new()
	flight.coop.client = NetClient.new(LocalSession.for_level(LevelSwitch.load_level(flight.level_path())).sim)
	for ship: ShipState in flight.agreed_sim().ships:
		ship.escaped = true
	entry.advance(2.0)
	if flight.end_reason != "" or entry.pending() or entry.alpha != 0.0:
		return "a level escaped during the fade was left: \"%s\"" % flight.end_reason
	var model: DevMenuModel = _model(level_start, DevMenuPlaces.END)
	return "" if not model.run_shown else "the row shows after the level's end"


## The fade outlives a co-op level that ends by itself: the solo run it leaves
## behind has the same source, and must not be abandoned in its place.
func test_a_co_op_level_gone_during_the_fade_abandons_nothing() -> String:
	var level_start: LevelStart = _in_coop(_joiner())
	var entry: DevMenuReturn = DevMenuReturn.new()
	entry.level_start = level_start
	entry.choose(DevMenuModel.RETURN)
	entry.advance(1.0)
	level_start.coop_flown = null
	if not RunAbandon.flying_run(level_start):
		return "the co-op level's source is not the solo run's"
	entry.advance(2.0)
	return "" if level_start.run.ended == null and level_start.run.profile.stats.runs_lost == 0 \
		else "the solo run was abandoned"


func test_the_solo_run_with_the_same_source_stays_as_it_was() -> String:
	var level_start: LevelStart = _in_coop(_host())
	var run: RunWiring = level_start.run
	run.profile.bank({"scrap_alloy": 4})
	if level_start.source != run.level_source():
		return "the co-op level flies %s, the solo run %s" % [level_start.source, run.level_source()]
	if RunAbandon.flying_run(level_start) or RunAbandon.abandon(level_start, null, null, Callable()):
		return "the co-op level counts as the solo run's"
	var before: String = _solo(run)
	var hub: HubWiring = HubWiring.new()
	var session: LocalSession = LocalSession.for_level(LevelSwitch.load_level(level_start.source))
	session.sim.collected = {"scrap_alloy": 9}
	var opened: bool = _go_home(level_start, hub, session)
	var station: String = str(hub.coop.rows()[0]["text"]) if hub.coop != null else ""
	if hub.coop != null:
		hub.coop.stop()
	if hub.panel != null:
		hub.panel.free()
	if not opened:
		return "the base did not open"
	if _solo(run) != before or run.ended != null:
		return "the solo run was %s and is %s" % [before, _solo(run)]
	return "" if station.contains("you ended the game for everyone") else "the station reads \"%s\"" % station


## A lost pilot's menu opens on the dark lost screen, which goes with the level.
func test_a_lost_pilot_goes_home_from_the_lost_screen() -> String:
	var level_start: LevelStart = _in_coop(_joiner())
	var hub: HubWiring = HubWiring.new()
	var destroyed: DestroyedWiring = DestroyedWiring.new()
	destroyed.sequence.update(0.0, 0.0, false, true)
	destroyed.sequence.update(0.0, destroyed.sequence.fade_seconds + destroyed.sequence.hold_seconds + 1.0, false, true)
	var where: DevMenuWhere = DevMenuWhere.new()
	where.attach(null, null, destroyed, hub.is_open)
	var problem: String = ""
	if where.blocked() or where.place() != DevMenuPlaces.END or not _model(level_start, where.place()).run_shown:
		problem = "the menu at \"%s\", blocked %s, offers no way home" % [where.place(), where.blocked()]
	elif not _go_home(level_start, hub, LocalSession.for_level(LevelSwitch.load_level(level_start.source)), destroyed):
		problem = "the base did not open"
	elif destroyed.end_screen_up() or destroyed.fade_alpha() > 0.0:
		problem = "the lost screen stayed up over the base"
	if hub.coop != null:
		hub.coop.stop()
	if hub.panel != null:
		hub.panel.free()
	return problem


func test_a_joiner_leaves_and_comes_back_while_the_host_flies_on() -> String:
	var host: CoopBasePilot = CoopBasePilot.new(RUN_SEED, [TEAM_SEED])
	var joiner: CoopBasePilot = CoopBasePilot.new(JOINER_SEED)
	joiner.level_start.run.profile.bank(BANKED.duplicate())
	var before: String = _solo(joiner.level_start.run, 1)
	var problem: String = _launch(host, joiner)
	if problem == "":
		problem = _leave_and_rejoin(host, joiner, before)
	host.stop()
	joiner.stop()
	return problem


func test_a_host_who_leaves_ends_the_game_and_the_joiner_reads_it() -> String:
	var host: CoopBasePilot = CoopBasePilot.new(RUN_SEED, [TEAM_SEED])
	var joiner: CoopBasePilot = CoopBasePilot.new(JOINER_SEED)
	var before: Array[String] = [_solo(host.level_start.run, 1), _solo(joiner.level_start.run, 1)]
	var problem: String = _launch(host, joiner)
	if problem == "" and not _go_home(host.level_start, host.hub, host.session):
		problem = "the host's base did not open"
	if problem == "" and host.hub.coop.rejoin != null:
		problem = "the host was offered Rejoin"
	if problem == "":
		var destroyed: DestroyedWiring = DestroyedWiring.new()
		_until([joiner], func() -> bool:
			_due(joiner.level_start, joiner.hub, joiner.session, destroyed)
			return joiner.hub.is_open())
		var read: String = str(joiner.hub.coop.rows()[0]["text"])
		if not joiner.hub.is_open() or not read.contains("the host left the game"):
			problem = "the joiner reads \"%s\"" % read
	if problem == "" and before != [_solo(host.level_start.run), _solo(joiner.level_start.run)]:
		problem = "a solo run changed: %s" % [before]
	host.stop()
	joiner.stop()
	return problem


func _leave_and_rejoin(host: CoopBasePilot, joiner: CoopBasePilot, before: String) -> String:
	if not _go_home(joiner.level_start, joiner.hub, joiner.session):
		return "the joiner's base did not open"
	if _solo(joiner.level_start.run) != before:
		return "the joiner's run and profile were %s and are %s" % [before, _solo(joiner.level_start.run)]
	var game: HostedCoop = host.flight().coop
	var tick: int = game.host.sim.tick
	if not _until([host], func() -> bool: return game.others.dropped() == [true] and game.host.sim.tick > tick + FLOWN_TICKS):
		return "the host did not fly on with the joiner marked as gone"
	if joiner.hub.coop.rejoin == null or joiner.hub.coop.rejoin.ship != 1:
		return "the joiner is offered %s" % joiner.hub.coop.rejoin
	joiner.hub.coop.press(CoopStationRows.REJOIN)
	var back: bool = _until([host, joiner], func() -> bool:
		if joiner.flight() == null:
			return false
		joiner.flight().coop.client.heads.source = _ahead
		return joiner.flight().coop.client.hash_checks >= 2 and game.others.dropped() == [false])
	if not back or joiner.flight().coop.client.own_ship != 1 or not joiner.flight().coop.client.desyncs.is_empty():
		return "the joiner did not come back on ship 1"
	return ""


## Both launch from their bases and fly until each has heard the other's head.
func _launch(host: CoopBasePilot, joiner: CoopBasePilot) -> String:
	var both: Array[CoopBasePilot] = [host, joiner]
	if host.hub.coop.press(CoopStationRows.HOST) != "":
		return "the lobby did not open"
	joiner.hub.coop.press("%s127.0.0.1:%d" % [CoopStationRows.JOIN_LAN, host.hub.coop.lobby_host.port])
	if not _until(both, func() -> bool: return joiner.hub.coop.screen() == CoopStationRows.LOBBY):
		return "the joiner never got in"
	for pilot: CoopBasePilot in both:
		pilot.hub.coop.press(CoopStationRows.READY)
	if not _until(both, func() -> bool: return host.hub.coop.lobby.launch_problem() == ""):
		return "the team was never ready"
	host.hub.coop.press(CoopStationRows.LAUNCH)
	var flown: bool = _until(both, func() -> bool:
		for pilot: CoopBasePilot in both:
			if pilot.flight() == null:
				return false
			pilot.flight().coop.client.heads.source = _ahead
			if pilot.flight().agreed_sim().tick < FLOWN_TICKS:
				return false
			pilot.flight().ended_early(Time.get_ticks_msec())  # The scene asks each frame, which starts the host watch.
		return host.flight().coop.client.heads.directions.has(1) and host.flight().coop.others.dropped() == [false])
	return "" if flown else "the team never flew"


## Chooses the row, waits for the black frame and runs that frame's level change,
## as the scene does. Whether the base opened.
static func _go_home(level_start: LevelStart, hub: HubWiring, session: LocalSession,
		destroyed: DestroyedWiring = DestroyedWiring.new()) -> bool:
	var entry: DevMenuReturn = DevMenuReturn.new()
	entry.wire(level_start, Callable(), destroyed, hub.is_open)
	entry.choose(DevMenuModel.RETURN)
	entry.advance(1.0)
	_due(level_start, hub, session, destroyed)
	if hub.is_open():
		return false  # Before the view was black.
	entry.advance(1.0 + DevMenuReturn.FADE_SECONDS)
	_due(level_start, hub, session, destroyed)
	return hub.is_open() and hub.alpha() == 1.0 and level_start.coop_flown == null


static func _due(level_start: LevelStart, hub: HubWiring, session: LocalSession, destroyed: DestroyedWiring) -> void:
	LevelChange.due(hub, destroyed, level_start, session, HeadRecentre.new(), 0.0, false)


## The solo run and its profile, with `starts` more runs started: the team's own
## run counts as one, and leaving it as no loss (#2997).
static func _solo(run: RunWiring, starts: int = 0) -> String:
	var stats: Dictionary = run.profile.stats.to_dict()
	stats[ProfileStats.KEY_RUNS_STARTED] += starts
	return "%s, run %d level %d, banked %s, crew %d, stats %s" % [run.level_source(), run.state.plan.run_seed,
		run.state.level_index, run.profile.banked, run.profile.crew.size(), stats]


static func _host() -> CoopFlight:
	var flight: CoopFlight = CoopFlight.hosting(null, [])
	flight.start_run(RUN_SEED)
	return flight


static func _joiner() -> CoopFlight:
	return CoopFlight.joining(CoopLaunch.new(RUN_SEED, RunWiring.new(RUN_SEED).state.current_level_seed(), [], 3),
		"127.0.0.1", [])


## `flight`'s level flown over a solo run of the same seed, so with the same source.
static func _in_coop(flight: CoopFlight) -> LevelStart:
	var level_start: LevelStart = LevelStart.new()
	level_start.run = RunWiring.new(RUN_SEED)
	level_start.coop_flown = flight
	level_start.source = flight.level_path()
	return level_start


## The shipped menu as it opens at `place` over `level_start`.
static func _model(level_start: LevelStart, place: String) -> DevMenuModel:
	var model: DevMenuModel = DevMenuModel.new(DevMenuSpec.load_file(), [])
	model.place = place
	var entry: DevMenuReturn = DevMenuReturn.new()
	entry.level_start = level_start
	entry.show_on(model)
	model.open("")
	return model


static func _ahead() -> Vector3:
	return Vector3.FORWARD


static func _until(pilots: Array[CoopBasePilot], done: Callable) -> bool:
	for tries: int in TRIES:
		if done.call():
			return true
		for pilot: CoopBasePilot in pilots:
			pilot.step()
		OS.delay_msec(1)
	return false
