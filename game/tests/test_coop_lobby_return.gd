extends RefCounted

## A co-op launch that leads to no game leaves everyone who is still connected in the
## host's lobby (#3331, MP-1, MP-8, COOP-7): three bases over 127.0.0.1 (`CoopReturnTeam`),
## on one network and by room code, when the host's game cannot be opened and when its
## first level does not start. The lobby is as before, and its next launch flies.

const TEAM_SEED: int = 3331
const PORT_TAKEN: String = "the host could not open a port"
const NOT_BUILT: String = "the co-op level could not be built"
const PILOT_3: String = "Pilot 3 did not reach the game"
## A source no level is built from.
const NO_LEVEL: String = "seed:1:robots=0"
const KEPT_PATH: String = "user://t3331_coop_run.json"


func test_a_game_that_cannot_open_leaves_the_lobby_open() -> String:
	return _both(func(team: CoopReturnTeam) -> String:
		var problem: String = _cannot_open(team)
		if problem == "":
			problem = team.launch()
		return problem if problem != "" else team.all_fly())


## Pilot 3's headset cannot build the level. Pilot 2 is in the game by then. The run goes on
## to its second level, whose game is the seat's next one.
func test_a_first_level_that_never_starts_leaves_the_lobby_open() -> String:
	return _both(func(team: CoopReturnTeam) -> String:
		var problem: String = _cannot_build(team)
		if problem == "":
			problem = team.launch()
		if problem == "":
			problem = team.all_fly()
		if problem == "":
			team.escape()
			problem = team.press_together()
		if problem == "":
			problem = team.pick(0)
		return problem if problem != "" else team.all_fly(1))


## The two ways one after the other, and then a pilot who is lost.
func test_launches_that_fail_in_a_row_leave_the_lobby_open() -> String:
	return _both(func(team: CoopReturnTeam) -> String:
		var problem: String = _cannot_build(team)
		if problem == "":
			problem = _cannot_open(team)
		if problem == "":
			problem = _cannot_build(team)
		if problem == "":
			problem = team.launch()
		return problem if problem != "" else team.all_fly())


func test_a_lost_pilot_is_gone_and_the_others_fly_without_them() -> String:
	return _both(func(team: CoopReturnTeam) -> String:
		var problem: String = team.launch()
		if problem == "" and team.on_the_way(2) == null:
			problem = "pilot 3 never had their launch"
		if problem == "":
			team.lose(2)
			problem = team.back([0, 1], [PILOT_3, PILOT_3])
		if problem == "":
			problem = team.launch()
		return problem if problem != "" else team.all_fly())


## Pilot 2 is in the game. They are home, and in no lobby.
func test_a_lost_host_leaves_a_joiner_at_home_with_the_reason() -> String:
	return _both(func(team: CoopReturnTeam) -> String:
		var problem: String = team.launch()
		if problem == "" and team.on_the_way(2) == null:
			problem = "pilot 3 never had their launch"
		if problem == "":
			team.lose(0)
			team.lose(2)
			if not team.soon(func() -> bool: return team.pilots[1].hub.is_open() and team.station(1).ended != ""):
				problem = "pilot 2 is not home"
		if problem == "" and (team.station(1).lobby != null or team.station(1).screen() != CoopStationRows.MENU \
				or not team.station_text(1).begins_with(CoopReturnTeam.NEVER)):
			problem = "pilot 2 is at %s and reads \"%s\"" % [team.station(1).screen(), team.station_text(1)]
		return problem)


## The host's game drops pilot 2 before the start. By room code their seat stays theirs.
func test_a_pilot_dropped_by_the_game_is_back_in_the_lobby() -> String:
	return _both(func(team: CoopReturnTeam) -> String:
		var problem: String = team.launch()
		if problem == "" and team.on_the_way(2) == null:
			problem = "pilot 3 never had their launch"
		if problem == "":
			(team.pilots[0].flight().coop.host.door.clients[1] as ENetPacketPeer).peer_disconnect()
			var left: String = "Pilot 2 left before the level started"
			problem = team.back([0, 1, 2], ["Pilot 2", "", left])
		return problem)


## The launch is off while it still plays at pilot 3's base: no level is built for it.
func test_a_pilot_whose_launch_still_plays_hears_that_it_is_off() -> String:
	return _both(func(team: CoopReturnTeam) -> String:
		var problem: String = team.launch()
		var flight: CoopFlight = team.on_the_way(2) if problem == "" else null
		if problem == "" and flight == null:
			problem = "pilot 3 never had their launch"
		if problem == "":
			team.pilots[0].flight().end_reason = RunAbandon.ENDED_REASON  # As the host's menu does.
			team.gone = [2]
			if not team.soon(func() -> bool:
					CoopLobbyReturn.keep_up(flight)
					return CoopLobbyReturn.called_off(flight) != ""):
				problem = "pilot 3 never heard of it"
			team.gone = []
		if problem == "":
			problem = team.back([0, 1, 2], [RunAbandon.ENDED_REASON, CoopLobbyReturn.HOST_CLOSED, CoopLobbyReturn.HOST_CLOSED])
		return problem)


## One who chose to leave is not put back.
func test_a_pilot_who_leaves_the_team_is_out_of_the_lobby() -> String:
	return _both(func(team: CoopReturnTeam) -> String:
		var problem: String = team.launch()
		if problem == "" and team.on_the_way(2) == null:
			problem = "pilot 3 never had their launch"
		if problem == "":
			team.pilots[1].flight().end_reason = RunAbandon.LEFT_REASON
			problem = team.back([0, 2], ["Pilot 2 left before the level started", "Pilot 2 left before the level started"])
		if problem == "" and (team.station(1).lobby != null or team.station(1).screen() != CoopStationRows.MENU):
			problem = "pilot 2 is at %s" % team.station(1).screen()
		return problem)


func test_the_kept_run_is_still_the_hosts_choice() -> String:
	var run: CoopRun = CoopRun.new(TEAM_SEED, true, 3)
	run.escape_for_choice({})
	var store: CoopRunSaveStore = CoopRunSaveStore.new(KEPT_PATH)
	var problem: String = _both(func(team: CoopReturnTeam) -> String:
		CoopRunKeep.save(run, store)
		team.station(0).kept.store = store
		team.station(0).kept.look()
		team.station(0).press(CoopStationRows.KEPT_RUN)
		var why: String = _cannot_open(team)
		if why == "" and (team.station(1).lobby.kept_level != 2 or not store.has_save()):
			why = "the lobby says level %d of the kept run, kept %s" % [team.station(1).lobby.kept_level, store.has_save()]
		if why == "":
			why = team.launch()
		return why if why != "" else team.all_fly(1))
	store.discard()
	return problem


## The lobby closes after all: the first screen says so, in the place of the first reason.
func test_a_lobby_that_closes_behind_a_failed_launch_is_told_of() -> String:
	return _both(func(team: CoopReturnTeam) -> String:
		var problem: String = _cannot_open(team)
		if problem == "":
			team.station(0).press(CoopStationRows.LEAVE)
			if not team.soon(func() -> bool: return team.station(1).lobby == null and team.station(2).lobby == null):
				problem = "the joiners are still in it"
		if problem == "" and team.station_text(1) != CoopReturnTeam.NEVER + CoopLobbyGuest.HOST_CLOSED + ".":
			problem = "pilot 2 reads \"%s\"" % team.station_text(1)
		return problem)


## The words have the whole screen until the next press, with Ready under them.
func test_the_reason_fits_the_lobbys_screen_over_ready() -> String:
	var screen: HubStationScreen = HubStationScreen.new(HubPanelLook.load_file(), 1)
	var station: CoopStation = CoopStation.new(func() -> String: return "")
	station.lobby = CoopLobby.new()
	station.lobby.my_id = 1
	for id: int in range(1, 5):
		station.lobby.players.append(CoopLobbyPlayer.new(id, "Pilot %d" % id))
	station.show_screen(CoopStationRows.LOBBY)
	var problem: String = ""
	for reason: String in [PILOT_3, NOT_BUILT, CoopLobbyReturn.HOST_CLOSED, PORT_TAKEN + ": could not open port 51234 (Can't create)"]:
		station.show_ended(reason, CoopStationRows.NOT_STARTED)
		var rows: Array[String] = []
		rows.assign(station.rows().slice(0, 2).map(func(row: Dictionary) -> String: return row["text"]))
		screen.text_floor_m = float(station.drawing().get("text_floor_m", -INF))
		screen.show_rows(station.title(), rows, 1, "", "")
		if screen.shown_rows().size() != 2 or station.rows()[1]["action"] != CoopStationRows.READY:
			problem = "with \"%s\" the screen shows %s" % [reason, screen.texts()]
	station.press(CoopStationRows.READY)
	if problem == "" and (station.drawing().is_empty() or station.rows().size() != 9):
		problem = "after a press the lobby shows %d rows, tiles: %s" % [station.rows().size(), not station.drawing().is_empty()]
	screen.free()
	station.stop()
	return problem


## The host's port is in use. Everyone is in the lobby all along.
static func _cannot_open(team: CoopReturnTeam) -> String:
	var problem: String = team.launch()
	if problem != "":
		return problem
	var flight: CoopFlight = team.launched()
	if flight == null:
		return "the host never left the lobby"
	flight.listen_port = team.taken.get_local_port()
	return team.back([0, 1, 2], [PORT_TAKEN, PORT_TAKEN, PORT_TAKEN])


static func _cannot_build(team: CoopReturnTeam) -> String:
	var problem: String = team.launch()
	var flight: CoopFlight = team.on_the_way(2) if problem == "" else null
	if problem != "" or flight == null:
		return problem if problem != "" else "pilot 3 never had their launch"
	flight.level_terms().source = NO_LEVEL
	return team.back([0, 1, 2], [PILOT_3, PILOT_3, NOT_BUILT])


## Runs `play` for a team that has met, on one network and then by room code.
static func _both(play: Callable) -> String:
	for by_code: bool in [false, true]:
		var team: CoopReturnTeam = CoopReturnTeam.new(TEAM_SEED, by_code)
		var problem: String = team.meet()
		if problem == "":
			problem = play.call(team)
		team.stop()
		if problem != "":
			return "by code %s: %s" % [by_code, problem]
	return ""
