extends RefCounted

## What the Co-op station tells a pilot whose game ended early (#3208, COOP-5, MP-8,
## CRF-2): that what the team brought out is kept once the last level they were in was
## banked, today's words when it was not, and neither when the game never started. Two
## pilots at their bases over 127.0.0.1 (`CoopShaftPilots`); each case also asks their
## profile, so the words and what was banked agree.

const TEAM_SEED: int = 3208
const LEFT: String = "you left the team"
const ENDED: String = "you ended the game for everyone"
const HOST_LEFT: String = "the host left the game"
const LOST: String = "the host went quiet"
## Where the team is when the game ends for the pilot.
const IN_LEVEL: String = "in the level"
const ESCAPE_SCREEN: String = "on the escape screen"
const SHAFTS: String = "at the shaft choice"
const NOT_BANKED: String = "The co-op level ended early: %s. Nothing from it was banked."
const KEPT: String = "The co-op game ended early: %s. What the team brought out is kept."
const NEVER: String = "The co-op game did not start: %s."
const TRIES: int = 6000


func test_a_pilot_who_leaves_reads_what_became_of_the_haul() -> String:
	var problems: Array[String] = []
	for player: int in 2:  # The menu's row is not offered on the escape screen.
		for place: String in [IN_LEVEL, SHAFTS]:
			problems.append(_ends(place, player, func(team: CoopShaftPilots) -> String:
				return _leave(team, player), ENDED if player == 0 else LEFT))
	return _joined(problems)


func test_a_joiner_whose_host_leaves_reads_what_became_of_the_haul() -> String:
	var problems: Array[String] = []
	for place: String in [IN_LEVEL, ESCAPE_SCREEN, SHAFTS]:
		problems.append(_ends(place, 1, func(team: CoopShaftPilots) -> String:
			team.pilots[0].flight().coop.stop()
			return _home_alone(team), HOST_LEFT))
	return _joined(problems)


func test_a_joiner_who_loses_the_connection_reads_what_became_of_the_haul() -> String:
	var problems: Array[String] = []
	for place: String in [IN_LEVEL, ESCAPE_SCREEN, SHAFTS]:
		problems.append(_ends(place, 1, func(team: CoopShaftPilots) -> String:
			team.pilots[1].flight().end_reason = LOST  # As the joiner's host watch says on a drop.
			return _home_alone(team), LOST))
	return _joined(problems)


## Level 1 was banked and level 2 was not: the words are about level 2.
func test_a_later_level_left_early_was_not_banked() -> String:
	var team: CoopShaftPilots = CoopShaftPilots.new(TEAM_SEED)
	var problem: String = team.fly_to_choice(0)
	if problem == "":
		problem = team.pick(0)
	if problem == "" and not team.until(func() -> bool: return team.flies(0, 1) and team.flies(1, 1)):
		problem = "the team did not fly level 2"
	if problem == "":
		problem = _leave(team, 1)
	if problem == "":
		problem = _reads(team, 1, NOT_BANKED % LEFT, 1)
	team.stop()
	return problem


## The escape was banked when the pilot first left, so coming back banks nothing more
## and the haul is still theirs when the host then goes.
func test_a_pilot_back_in_a_banked_level_still_keeps_it() -> String:
	var team: CoopShaftPilots = CoopShaftPilots.new(TEAM_SEED)
	var problem: String = team.fly_to_choice(0)
	if problem == "":
		problem = _leave(team, 1)
	if problem == "":
		problem = team.rejoin(1)
	if problem == "":
		team.pilots[1].flight().end_reason = LOST
		problem = _home_alone(team)
	if problem == "":
		problem = _reads(team, 1, KEPT % LOST, 1)
	team.stop()
	return problem


## A Rejoin that never gets back in is about the level the pilot dropped from.
func test_a_failed_rejoin_tells_of_the_level_dropped_from() -> String:
	var problems: Array[String] = []
	for banked: bool in [false, true]:
		var words: CoopHomeWords = CoopHomeWords.new()
		var flight: CoopFlight = _flight(0, true)
		flight.banked = banked
		words.follow(flight)
		var back: CoopFlight = _flight(0, false)
		back.coop_run = flight.coop_run
		back.rejoin = CoopRejoin.new()
		words.follow(back)
		var later: CoopFlight = _flight(1, false)  # The team has flown on (`CoopRejoinWay`).
		later.coop_run = flight.coop_run
		var first: String = words.key()
		words.follow(later)
		var want: String = CoopStationRows.ENDED_KEPT if banked else CoopStationRows.ENDED_EARLY
		if first != want or words.key() != want:
			problems.append("banked %s: \"%s\", then \"%s\"" % [banked, first, words.key()])
	var words: CoopHomeWords = CoopHomeWords.new()
	for started: bool in [true, false]:
		var flight: CoopFlight = _flight(0, started)
		flight.coop_run = null  # A launch of one level outside a run.
		flight.rejoin = null if started else CoopRejoin.new()
		words.follow(flight)
	if words.key() != CoopStationRows.ENDED_EARLY:
		problems.append("back into one level outside a run: \"%s\"" % words.key())
	return _joined(problems)


func test_a_game_that_never_started_says_neither() -> String:
	var words: CoopHomeWords = CoopHomeWords.new()
	var kept: CoopFlight = _flight(0, true)
	kept.banked = true
	words.follow(kept)
	words.follow(_flight(3, false))  # Another team's game, after one that was banked.
	if words.key() != CoopStationRows.NOT_STARTED:
		return "a new game that never started reads \"%s\"" % words.key()
	var waiting: CoopFlight = _flight(0, true)
	waiting.coop.client.sim.tick = 0  # The game is open and waits for its players.
	words.follow(waiting)
	if words.key() != CoopStationRows.NOT_STARTED:
		return "a game left while it waited for its players reads \"%s\"" % words.key()
	var alone: CoopFlight = CoopFlight.new()
	words.follow(kept)
	words.follow(alone)
	if words.key() != CoopStationRows.NOT_STARTED:
		return "a launch of one level that never opened reads \"%s\"" % words.key()
	var station: CoopStation = CoopStation.new(func() -> String: return "")
	station.show_ended(LOST, words.key())
	var shown: String = str(station.rows()[0]["text"])
	station.stop()
	return "" if shown == NEVER % LOST else "the station reads \"%s\"" % shown


## Every ship was lost: the level has ended, and nothing of it was banked.
func test_a_lost_level_keeps_todays_words() -> String:
	var team: CoopShaftPilots = CoopShaftPilots.new(TEAM_SEED)
	var problem: String = _to(team, IN_LEVEL)
	if problem == "":
		for ship: ShipState in team.pilots[1].flight().agreed_sim().ships:
			ship.hull = 0.0
		team.pilots[1].flight().end_reason = LOST
		if team.pilots[1].flight().agreed_sim().outcome() != ExitRule.Outcome.LOST:
			problem = "the level was not lost"
	if problem == "":
		problem = _home_alone(team)
	if problem == "" and (team.station_text(1) != NOT_BANKED % LOST \
			or team.pilots[1].level_start.run.profile.count_of("scrap_alloy") != 0):
		problem = "the station reads \"%s\"" % team.station_text(1)
	team.stop()
	return problem


## The words wrap on the station's screen and leave Rejoin and Host in sight.
func test_the_words_fit_the_stations_screen() -> String:
	var problem: String = ""
	var screen: HubStationScreen = HubStationScreen.new(HubPanelLook.load_file(), 1)
	for words: String in [CoopStationRows.ENDED_EARLY, CoopStationRows.ENDED_KEPT, CoopStationRows.NOT_STARTED]:
		for reason: String in [LEFT, ENDED, HOST_LEFT, LOST, "the host closed the game before it started",
				CoopRunSuspend.KEPT_REASON, CoopRunSuspend.HOST_REASON]:
			var station: CoopStation = CoopStation.new(func() -> String: return "")
			station.show_ended(reason, words)
			var offer: CoopRejoin = CoopRejoin.new()
			station.offer_rejoin(offer)
			var rows: Array[String] = []
			for row: Dictionary in station.rows().slice(0, 3):
				rows.append(str(row["text"]))
			screen.show_rows(station.title(), rows, 1, "", "")
			if problem == "" and screen.shown_rows().size() != rows.size():
				problem = "with \"%s\" the screen shows %d of %d rows" % [rows[0], screen.shown_rows().size(), rows.size()]
			for label: Label3D in HubListMeasure.rows(screen):
				var reach: Vector2 = HubListMeasure._reach(label, screen)
				if problem == "" and (reach.x < screen.row_span().x - HubListMeasure.EDGE_M \
						or reach.y > screen.row_span().y + HubListMeasure.EDGE_M):
					problem = "\"%s\" reaches %s of %s" % [label.text, reach, screen.row_span()]
			station.stop()
	screen.free()
	return problem


## Brings a team to `place`, ends the game for `player` with `end` and asks what they
## read and keep, for the reason `why`. "" or what is wrong, with the place.
static func _ends(place: String, player: int, end: Callable, why: String) -> String:
	var team: CoopShaftPilots = CoopShaftPilots.new(TEAM_SEED)
	var problem: String = _to(team, place)
	if problem == "":
		problem = end.call(team)
	if problem == "":
		var escaped: bool = place != IN_LEVEL
		problem = _reads(team, player, (KEPT if escaped else NOT_BANKED) % why, 1 if escaped else 0)
	team.stop()
	return "" if problem == "" else "%s, player %d: %s" % [place, player, problem]


static func _to(team: CoopShaftPilots, place: String) -> String:
	if place == SHAFTS:
		return team.fly_to_choice(0)
	var problem: String = CoopBasePilot.launch_together(team.pilots[0], team.pilots[1])
	if problem == "" and not team.until(func() -> bool: return team.flies(0, 0) and team.flies(1, 0)):
		problem = "the team did not fly"
	for player: int in 2:
		if team.pilots[player].flight() != null:
			team.pilots[player].flight().ended_early(Time.get_ticks_msec())  # Starts the joiner's watch on the host.
	if problem == "" and place == ESCAPE_SCREEN:
		team.escape()
		if not team.until(func() -> bool: return team.prompted(0) and team.prompted(1)):
			problem = "the escape screens never showed"
	return problem


## What the menu's "Return to base" does once its fade is dark.
static func _leave(team: CoopShaftPilots, player: int) -> String:
	var pilot: CoopBasePilot = team.pilots[player]
	if not RunAbandon.leave_coop(pilot.level_start, pilot.flight()):
		return "the level could not be left"
	team._frame(player, false)
	return "" if pilot.hub.is_open() else "the base did not open"


## Steps the joiner alone until their base opens.
static func _home_alone(team: CoopShaftPilots) -> String:
	for tries: int in TRIES:
		if team.pilots[1].hub.is_open():
			return ""
		team._frame(1, false)
		OS.delay_usec(300)
	return "the joiner's base did not open"


## "" when `player`'s station reads `text` and their profile kept `escapes` hauls.
static func _reads(team: CoopShaftPilots, player: int, text: String, escapes: int) -> String:
	var shown: String = team.station_text(player)
	return team.counted_once(player, escapes) if shown == text else "the station reads \"%s\", not \"%s\"" % [shown, text]


## A run's flight of level `index`, its game under way or not.
static func _flight(index: int, started: bool) -> CoopFlight:
	var flight: CoopFlight = CoopFlight.new()
	flight.coop_run = CoopRun.new(TEAM_SEED, false)
	flight.level_index = index
	if started:
		flight.coop = HostedCoop.new()
		flight.coop.client = NetClient.new(Sim.new(TEAM_SEED, 2))
		flight.coop.client.sim.tick = 1
	return flight


static func _joined(problems: Array[String]) -> String:
	return "\n".join(problems.filter(func(problem: String) -> bool: return problem != ""))
