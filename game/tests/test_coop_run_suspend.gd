extends RefCounted

## The host suspends the team's run at the shaft choice (#3209, RUN-8, MP-8, COOP-5):
## the run is saved, everyone comes home and reads that it is kept, and what the
## escape gave is banked once. Two pilots at their bases over 127.0.0.1, each frame as
## the scene runs it (`CoopShaftPilots`). Teams of three: `test_coop_run_suspend_team`.

const TEAM_SEED: int = 3209
const PATH: String = "user://t3209_coop_run.json"
const KEPT: String = "The co-op game ended early: %s. What the team brought out is kept."
## A second of the scene's frames.
const SECOND: int = 60


func test_everyone_comes_home_and_reads_that_the_run_is_kept() -> String:
	var store: CoopRunSaveStore = _store()
	var team: CoopShaftPilots = CoopShaftPilots.new(TEAM_SEED)
	var problem: String = team.fly_to_choice(1)
	if problem == "":
		var run: CoopRun = team.pilots[0].flight().coop_run
		var shaft: String = run.state.chosen_so_far()[-1]
		problem = CoopRunSuspend.suspend(team.pilots[0].flight(), store)
		var saved: CoopRunSave = store.read()
		if problem == "" and (saved == null or saved.run_seed != run.state.plan.run_seed or saved.next_level != 3 \
				or saved.chosen[-1] != shaft):
			problem = "the save is %s" % (saved.to_json() if saved != null else store.message)
	if problem == "":
		problem = _both_home(team, 2)
	return _done(team, store, problem)


## 150 ms each way and 2% loss: the word is still on its way when the host would have
## closed the game, so it must wait for the joiner.
func test_the_word_reaches_a_joiner_on_a_slow_link() -> String:
	var store: CoopRunSaveStore = _store()
	var team: CoopShaftPilots = CoopShaftPilots.new(TEAM_SEED)
	var problem: String = team.fly_to_choice(0)
	if problem == "":
		var coop: HostedCoop = team.pilots[1].flight().coop
		coop.client.link = NetLink.new(TEAM_SEED, 150, 0.02, 20)
		coop.links = [coop.client.link]
		problem = CoopRunSuspend.suspend(team.pilots[0].flight(), store)
	if problem == "":
		problem = _both_home(team, 1)
	return _done(team, store, problem)


## The joiner dropped in the level, so nothing was banked for them, and came back once
## the host was at the shafts: they are on the escape screen.
func test_a_joiner_still_on_the_escape_screen_keeps_the_haul() -> String:
	var store: CoopRunSaveStore = _store()
	var team: CoopShaftPilots = CoopShaftPilots.new(TEAM_SEED)
	var problem: String = CoopBasePilot.launch_together(team.pilots[0], team.pilots[1])
	if problem == "" and not team.until(func() -> bool: return team.flies(0, 0) and team.flies(1, 0)):
		problem = "the team did not fly"
	if problem == "":
		team.pilots[1].flight().end_reason = "the host went quiet"
		if not team.until(func() -> bool: return team.pilots[0].flight().coop.host.present_ships() == [0]):
			problem = "the host never saw the joiner go"
	if problem == "":
		for sim: Sim in [team.pilots[0].flight().coop.host.sim, team.pilots[0].flight().agreed_sim()]:
			sim.collected.assign(CoopShaftPilots.CARRIED)
			for ship: ShipState in sim.ships:
				ship.escaped = true
		problem = team.press_on(0)
	if problem == "":
		problem = team.rejoin(1)
	if problem == "" and team.pilots[1].flight().coop_run.escape_taken:
		problem = "the joiner has pressed on already"
	if problem == "":
		problem = CoopRunSuspend.suspend(team.pilots[0].flight(), store)
	if problem == "":
		problem = _both_home(team, 1)
	return _done(team, store, problem)


## A newer build's file is never written over: the save is refused and the evening goes on.
func test_a_refused_save_changes_nothing() -> String:
	var store: CoopRunSaveStore = _store()
	var file: FileAccess = FileAccess.open(PATH, FileAccess.WRITE)
	file.store_string("{\"version\": %d}" % (CoopRunSave.VERSION + 1))
	file.close()
	var team: CoopShaftPilots = CoopShaftPilots.new(TEAM_SEED)
	var problem: String = team.fly_to_choice(0)
	if problem == "":
		problem = team.pick(1)
	if problem == "":
		var run: CoopRun = team.pilots[0].flight().coop_run
		if not team.until(func() -> bool: return run.vote.votes.has(1)):
			problem = "the joiner's vote never came"
		elif not CoopRunSuspend.suspend(team.pilots[0].flight(), store).contains("newer build"):
			problem = "the reason did not come back"
		elif not run.awaits_choice() or not run.vote.votes.has(1):
			problem = "the choice or the vote is gone"
	if problem == "":
		problem = team.pick(0)  # The vote goes on, and takes the team to level 2.
	if problem == "" and not team.until(func() -> bool: return team.flies(0, 1) and team.flies(1, 1)):
		problem = "the team did not fly level 2"
	DirAccess.remove_absolute(PATH)
	return _done(team, store, problem)


## Both votes are in, but the host has not counted them yet when the call comes.
func test_a_decided_vote_wins() -> String:
	var store: CoopRunSaveStore = _store()
	var team: CoopShaftPilots = CoopShaftPilots.new(TEAM_SEED)
	var problem: String = team.fly_to_choice(0)
	if problem == "":
		var flight: CoopFlight = team.pilots[0].flight()
		var run: CoopRun = flight.coop_run
		var kind: String = run.state.offer()[0]
		team._frame(0, false)  # The host counts who is in the game.
		if run.choose(kind):
			problem = "the host's own vote decided it"
		flight.coop.host.shaft_picks.append({"ship": 1, "level_index": run.state.level_index, "kind": kind})
		if problem != "":
			pass
		elif CoopRunSuspend.suspend(flight, store) == "" or store.has_save() or run.suspended or run.chose != kind:
			problem = "the call won over a decided vote"
		elif CoopRunSuspend.suspend(flight, store) == "" or store.has_save():
			problem = "the call was taken after the choice"
	if problem == "" and not team.until(func() -> bool: return team.flies(0, 1) and team.flies(1, 1)):
		problem = "the team did not fly level 2"
	return _done(team, store, problem)


func test_an_open_vote_is_dropped() -> String:
	var store: CoopRunSaveStore = _store()
	var team: CoopShaftPilots = CoopShaftPilots.new(TEAM_SEED)
	var problem: String = team.fly_to_choice(0)
	if problem == "":
		problem = team.pick(1)
	if problem == "":
		var flight: CoopFlight = team.pilots[0].flight()
		var run: CoopRun = flight.coop_run
		if not team.until(func() -> bool: return run.vote.votes.has(1)):
			problem = "the joiner's vote never came"
		else:
			problem = CoopRunSuspend.suspend(flight, store)
		if problem == "" and (not run.vote.votes.is_empty() or run.chose != "" or run.awaits_choice()):
			problem = "the vote is still open"
		if problem == "" and CoopRunSuspend.suspend(flight, store) == "":
			problem = "the run was suspended twice"
	if problem == "":
		var back: CoopRun = CoopRunKeep.rebuild(store)
		if back == null or not back.awaits_choice() or not back.vote.votes.is_empty():
			problem = "the kept run does not stand at an open choice"
	if problem == "":
		problem = _both_home(team, 1)
	return _done(team, store, problem)


## The joiner left at the shafts and presses Rejoin once the host has gone home.
func test_a_joiner_who_was_away_finds_the_game_closed() -> String:
	var store: CoopRunSaveStore = _store()
	var team: CoopShaftPilots = CoopShaftPilots.new(TEAM_SEED)
	var problem: String = team.fly_to_choice(0)
	if problem == "":
		problem = team.leave(1, RunAbandon.LEFT_REASON)
	if problem == "" and not team.until(func() -> bool:
			return team.pilots[0].flight().coop.host.present_ships() == [0]):
		problem = "the host never saw the joiner go"
	if problem == "":
		problem = CoopRunSuspend.suspend(team.pilots[0].flight(), store)
	if problem == "":
		team._frame(0, false)
		if not team.pilots[0].hub.is_open():
			problem = "a host with nobody else there was kept waiting"
	if problem == "":
		var station: CoopStation = team.pilots[1].hub.coop
		station.press(CoopStationRows.REJOIN)
		if not team.until(func() -> bool: return station.rejoin_gone != "") or station.rejoin_gone != CoopRunAsk.CLOSED:
			problem = "the joiner reads \"%s\"" % station.rejoin_gone
	return _done(team, store, problem)


func test_only_a_host_at_the_choice_can_suspend() -> String:
	var store: CoopRunSaveStore = _store()
	var team: CoopShaftPilots = CoopShaftPilots.new(TEAM_SEED)
	var problem: String = CoopBasePilot.launch_together(team.pilots[0], team.pilots[1])
	if problem == "" and not team.until(func() -> bool: return team.flies(0, 0) and team.flies(1, 0)):
		problem = "the team did not fly"
	if problem == "":
		var in_level: String = CoopRunSuspend.suspend(team.pilots[0].flight(), store)
		team.escape()
		problem = team.press_together()
		var joiner: String = CoopRunSuspend.suspend(team.pilots[1].flight(), store)
		if in_level == "" or joiner != CoopRunSuspend.NOT_HOSTING or store.has_save() \
				or CoopRunSuspend.suspend(null, store) == "":
			problem = "in the level \"%s\", from a joiner \"%s\"" % [in_level, joiner]
	return _done(team, store, problem)


static func _store() -> CoopRunSaveStore:
	var store: CoopRunSaveStore = CoopRunSaveStore.new(PATH)
	store.discard()
	return store


## Steps both until the joiner is home, within a second, and then the host. "" when both
## read that the run is kept, are offered no Rejoin and kept `escapes` hauls, each once.
static func _both_home(team: CoopShaftPilots, escapes: int) -> String:
	for player: int in [1, 0]:
		var frames: int = 0
		while not team.pilots[player].hub.is_open() and frames < SECOND:
			for each: int in 2:
				team._frame(each, false)
			frames += 1
			OS.delay_usec(300)
		if not team.pilots[player].hub.is_open():
			return "player %d was not home within a second" % player
	for player: int in 2:
		var want: String = KEPT % (CoopRunSuspend.HOST_REASON if player == 0 else CoopRunSuspend.KEPT_REASON)
		if team.station_text(player) != want:
			return "player %d reads \"%s\"" % [player, team.station_text(player)]
		if team.pilots[player].hub.coop.rejoin != null:
			return "player %d is offered a Rejoin" % player
		var counted: String = team.counted_once(player, escapes)
		if counted != "":
			return counted
	return ""


static func _done(team: CoopShaftPilots, store: CoopRunSaveStore, problem: String) -> String:
	team.stop()
	store.discard()
	return problem
