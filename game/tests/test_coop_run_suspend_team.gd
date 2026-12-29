extends RefCounted

## The host suspends the run of a team of three (#3209, RUN-8, MP-4, MP-8): everyone
## comes home, by address and by room code; a headset that has frozen holds the host up
## for a moment only; and a pilot who was away reads why when they ask to come back.

const TEAM_SEED: int = 3210
const PATH: String = "user://t3209_team_coop_run.json"
const SECOND: int = 60


func test_three_pilots_come_home_with_the_haul() -> String:
	var store: CoopRunSaveStore = _store()
	var team: CoopEscapeTeam = CoopEscapeTeam.new()
	var problem: String = _to_the_shafts(team)
	if problem == "":
		problem = CoopRunSuspend.suspend(team.flights[0], store)
	if problem == "":
		team.run_frames(SECOND)
		for player: int in 3:
			var hub: HubWiring = team.pilots[player].hub
			var reason: String = CoopRunSuspend.HOST_REASON if player == 0 else CoopRunSuspend.KEPT_REASON
			if not hub.is_open():
				problem = "player %d is not home after a second" % player
			elif not str(hub.coop.rows()[0]["text"]).contains(reason) or hub.coop.rejoin != null:
				problem = "player %d reads \"%s\"" % [player, hub.coop.rows()[0]["text"]]
			else:
				problem = team.banked_once(player)
			if problem != "":
				break
	team.stop()
	store.discard()
	return problem


## Pilot 2 is away and asks the run's door; pilot 3's headset has frozen, so the host waits.
func test_a_frozen_headset_does_not_keep_the_host_and_the_door_says_why() -> String:
	var store: CoopRunSaveStore = _store()
	var team: CoopEscapeTeam = CoopEscapeTeam.new()
	var ask: CoopRunAsk = CoopRunAsk.new()
	var problem: String = _to_the_shafts(team)
	if problem == "":
		var client: NetClient = team.flights[1].coop.client
		var token: int = client.rejoin_token
		var port: int = team.flights[1].lobby_port
		problem = team.drop(1)
		team.idle.append(2)
		if problem == "":
			problem = CoopRunSuspend.suspend(team.flights[0], store)
		if problem == "":
			problem = ask.start("127.0.0.1", port, 1, token)
	if problem == "":
		var frames: int = 0
		while not team.pilots[0].hub.is_open() and frames < 4 * SECOND:
			ask.poll(float(frames) / SECOND)
			team.run_frames(1)
			frames += 1
		if ask.problem != CoopRunSuspend.KEPT_REASON:
			problem = "the pilot who was away reads \"%s\"" % ask.problem
		elif absi(frames - CoopRunSuspend.LEAVE_MSEC * SECOND / 1000) > 5:
			problem = "the host was home after %d frames" % frames
	ask.stop()
	team.stop()
	store.discard()
	return problem


## Pilot 3 comes in through the relay, which passes the word on only while it is polled.
func test_a_pilot_by_room_code_hears_it_too() -> String:
	var store: CoopRunSaveStore = _store()
	var team: CoopCodeTeam = CoopCodeTeam.new()
	team.by_code = [2]
	var problem: String = team.start(3, TEAM_SEED)
	if problem == "":
		for flight: CoopFlight in team.flights:
			flight.coop_run.escape_for_choice({})
		problem = CoopRunSuspend.suspend(team.flights[0], store)
	if problem == "":
		var home: Callable = func() -> bool:
			for player: int in 3:
				if team.idle.has(player):
					continue
				CoopNextLevel.follow(team.flights[player])
				if team.flights[player].ended_early(Time.get_ticks_msec()):
					team.go_home(player)
			return team.idle.size() == 3
		if not team._until(home):
			problem = "only %s came home" % [team.idle]
	if problem == "":
		var read: Array = team.flights.map(func(flight: CoopFlight) -> String: return flight.end_reason)
		if read != [CoopRunSuspend.HOST_REASON, CoopRunSuspend.KEPT_REASON, CoopRunSuspend.KEPT_REASON] \
				or team.idle[2] != 0:
			problem = "they read %s, home in the order %s" % [read, team.idle]
	team.stop()
	store.discard()
	return problem


static func _store() -> CoopRunSaveStore:
	var store: CoopRunSaveStore = CoopRunSaveStore.new(PATH)
	store.discard()
	return store


## Three pilots escape level 1 and press on together, to the shaft choice.
static func _to_the_shafts(team: CoopEscapeTeam) -> String:
	var problem: String = team.end_level(3, TEAM_SEED, false)
	if problem == "" and not team.all_prompted():
		problem = "the escape screens never showed"
	if problem != "":
		return problem
	for player: int in 3:
		team.press(player)
	return team.leave_together(false)
