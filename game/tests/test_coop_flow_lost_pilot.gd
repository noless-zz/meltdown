extends RefCounted

## The co-op flow for #2998 (COOP-3, COOP-4, COOP-5, MP-1, CMF-8): a pilot whose
## ship is lost twice on a level, with the restart button pressed all the while,
## stays in the game, in the dark, reading what they wait for. The teammate flies
## on and escapes; then both see the same escape screen and shaft choice, bank the
## same and fly the next level in whole ships, with no state hash differing. Once
## with the host lost, once with the joiner (`CoopLostPilotFlight`).

const MOST_FRAMES: int = 6000
## Frames from the escape until both have pressed on to the shafts.
const PANEL_FRAMES: int = 600
const NEXT_LEVEL_TICKS: int = 120


func test_the_joiner_flies_on_when_the_host_is_lost_for_good() -> String:
	return _fly(0)


func test_the_host_flies_on_when_the_joiner_is_lost_for_good() -> String:
	return _fly(1)


func _fly(lost: int) -> String:
	var flight: CoopLostPilotFlight = CoopLostPilotFlight.new()
	var problem: String = flight.start(lost)
	if problem == "":
		problem = _until_the_team_escapes(flight)
	if problem == "":
		problem = _to_the_shafts(flight)
	if problem == "":
		problem = _banked_the_same(flight)
	if problem == "":
		problem = _next_level(flight)
	flight.stop()
	return problem


## The lost pilot's words in order while the level runs, with no way out of it.
static func _until_the_team_escapes(flight: CoopLostPilotFlight) -> String:
	var wiring: DestroyedWiring = flight.screens[flight.lost]
	var words: Array[String] = []
	for frame: int in MOST_FRAMES:
		var asked: Array[int] = flight.frame()
		if not asked.is_empty():
			return "ships %s were taken out of a level that still runs" % [asked]
		if wiring.escape.sequence.line_shown():
			break
		if wiring.sequence.prompt_shown():
			return "the lost pilot was offered the restart while the teammate flies"
		if wiring.sequence.line_shown() and wiring.screen.prompt_visible() \
				and (words.is_empty() or words.back() != wiring.screen.prompt_text()):
			words.append(wiring.screen.prompt_text())
		OS.delay_usec(300)
	if words != [DestroyedScreen.WAIT_TEXT, DestroyedScreen.TEAM_TEXT]:
		return "the lost pilot read %s" % [words]
	if flight.agreed(flight.lost).outcome() != ExitRule.Outcome.ESCAPED:
		return "the escape screen came before the agreed game had the team out"
	if wiring.screen.line_visible() or wiring.fade_alpha() < 1.0:
		return "the escape screen came with the lost screen up or the view at %.2f dark" % wiring.fade_alpha()
	return ""


## Both see the escape screen, and the press leads both to the shaft panel.
static func _to_the_shafts(flight: CoopLostPilotFlight) -> String:
	var lost: DestroyedWiring = flight.screens[flight.lost]
	var seen: Array[bool] = [false, false]
	for frame: int in PANEL_FRAMES:
		if flight.screens.all(func(wiring: DestroyedWiring) -> bool: return wiring.escape.choice.is_open()):
			break
		var asked: Array[int] = flight.frame()
		if not asked.is_empty():
			return "ships %s left the level without a shaft" % [asked]
		if lost.fade_alpha() < 1.0:
			return "the lost pilot's view cleared to %.2f before the next level" % lost.fade_alpha()
		for ship: int in seen.size():
			seen[ship] = seen[ship] or flight.screens[ship].escape.screen.visible
		OS.delay_usec(300)
	if seen != [true, true]:
		return "the escape screen showed on %s" % [seen]
	var offers: Array = flight.screens.map(func(wiring: DestroyedWiring) -> Array:
		var model: ShaftPanelModel = wiring.escape.choice.model
		return model.kinds.slice(0, model.shaft_count) if model != null else [])
	return "" if not offers[0].is_empty() and offers[0] == offers[1] else "the shaft panels offer %s" % [offers]


static func _banked_the_same(flight: CoopLostPilotFlight) -> String:
	var roles: CrewRoles = CrewRoles.parse_json(FileAccess.get_file_as_string(CrewRoles.ROLES_FILE))
	var profiles: Array[Profile] = [Profile.new(), Profile.new()]
	for ship: int in profiles.size():
		var problem: String = flight.flights[ship].bank(profiles[ship], roles, flight.agreed(ship))
		if problem != "":
			return problem
	if profiles[0].banked.is_empty() or profiles[0].banked != profiles[1].banked:
		return "the host banked %s, the joiner %s" % [profiles[0].banked, profiles[1].banked]
	for ship: int in profiles.size():
		var client: NetClient = flight.flights[ship].coop.client
		if client.hash_checks == 0 or not client.desyncs.is_empty():
			return "ship %d matched %d hashes, desyncs %s" % [ship, client.hash_checks, client.desyncs]
	return ""


static func _next_level(flight: CoopLostPilotFlight) -> String:
	var run: CoopRun = flight.pair.host.coop_run
	if not run.choose(run.state.offer()[0]):
		return "the host's shaft was refused"
	var problem: String = flight.pair.move_on()
	if problem != "":
		return problem
	var clients: Array[NetClient] = [flight.pair.host.coop.client, flight.pair.bot.coop.client]
	for ship: int in clients.size():
		for each: ShipState in clients[ship].sim.ships:
			if each.is_destroyed() or each.hull < each.max_hull:
				return "level 2 starts with a hull at %.1f of %.1f" % [each.hull, each.max_hull]
		if clients[ship].own_ship != ship:
			return "ship %d's pilot flies ship %d on level 2" % [ship, clients[ship].own_ship]
	for frame: int in MOST_FRAMES:
		if clients.all(func(client: NetClient) -> bool: return client.sim.tick >= NEXT_LEVEL_TICKS):
			break
		flight.pair.tick()
		OS.delay_msec(1)
	for client: NetClient in clients:
		if client.sim.tick < NEXT_LEVEL_TICKS or client.hash_checks == 0 or not client.desyncs.is_empty():
			return "ship %d flew %d ticks of level 2, %d hashes matched, desyncs %s" % [client.own_ship,
				client.sim.tick, client.hash_checks, client.desyncs]
	return ""
