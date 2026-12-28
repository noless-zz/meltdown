extends RefCounted

## When the team run kept on the host's headset goes (#3206 criterion 4, RUN-8,
## RUN-7): once its first level's game has started with everyone in, not while the
## host waits for them nor when the launch fails. The scene's own frames over
## 127.0.0.1 (`CoopShaftPilots`), and a rebuilt run flown by its host.

const TEAM_SEED: int = 3206
const PATH: String = "user://t3206_flight_coop_run.json"
const WAITING_FRAMES: int = 40


## A store that keeps a run of another evening.
func _kept_store() -> CoopRunSaveStore:
	var store: CoopRunSaveStore = CoopRunSaveStore.new(PATH)
	store.discard()
	var run: CoopRun = CoopRun.new(TEAM_SEED, true, 3)
	run.escape_for_choice({})
	CoopRunKeep.save(run, store)
	return store


## The run is launched afresh and given the store: a launch of a later level is #3207.
func test_the_save_goes_when_the_game_starts_and_not_before() -> String:
	var store: CoopRunSaveStore = _kept_store()
	var team: CoopShaftPilots = CoopShaftPilots.new(TEAM_SEED)
	var problem: String = CoopBasePilot.launch_together(team.pilots[0], team.pilots[1])
	if problem == "":
		team._frame(0, false)
		var run: CoopRun = team.pilots[0].flight().coop_run
		run.kept = store
		for frame: int in WAITING_FRAMES:
			team._frame(0, false)
		if not team.pilots[0].flight().coop.waiting() or not store.has_save():
			problem = "the save went while the host waited for its joiner"
		elif not team.until(func() -> bool: return team.flies(0, 0) and team.flies(1, 0)):
			problem = "the team did not fly"
		elif store.has_save() or run.kept != null:
			problem = "the save stayed once the team flew"
	team.stop()
	store.discard()
	return problem


func test_a_launch_that_fails_keeps_the_save() -> String:
	var store: CoopRunSaveStore = _kept_store()
	var team: CoopShaftPilots = CoopShaftPilots.new(TEAM_SEED)
	var taken: ENetConnection = ENetConnection.new()
	taken.create_host_bound("*", 0, 1)
	var problem: String = CoopBasePilot.launch_together(team.pilots[0], team.pilots[1])
	if problem == "":
		var flight: CoopFlight = team.pilots[0].hub.coop.flight
		flight.listen_port = taken.get_local_port()
		flight.coop_run = CoopRunKeep.rebuild(store)
		for frame: int in WAITING_FRAMES:
			team._frame(0, false)
		if team.pilots[0].flight() != null or not team.pilots[0].hub.is_open():
			problem = "the launch did not fail"
		elif not store.has_save():
			problem = "a launch that failed cost the team its run"
	team.stop()
	taken.destroy()
	store.discard()
	return problem


## Another run's start is not the kept run's: a team may fly something else first.
func test_a_new_run_leaves_the_kept_one() -> String:
	var store: CoopRunSaveStore = _kept_store()
	var team: CoopTeamFlights = CoopTeamFlights.new()
	var problem: String = team.start(2, TEAM_SEED + 1)
	if problem == "":
		CoopRunKeep.follow(team.flights[0])
		problem = "" if store.has_save() else "a new run's start deleted the kept run"
	team.stop()
	store.discard()
	return problem


## The rebuilt run itself, flown on level 2 by its host alone; once lost, it is gone.
func test_a_rebuilt_run_under_way_cannot_be_brought_back() -> String:
	var store: CoopRunSaveStore = _kept_store()
	var run: CoopRun = CoopRunKeep.rebuild(store)
	run.choose(run.state.offer()[0])
	var station: CoopStation = AcceptanceCoopRunPair._station()
	station.press(CoopStationRows.HOST)
	station.press(CoopStationRows.READY)
	station.press(CoopStationRows.LAUNCH)
	var flight: CoopFlight = station.take_flight()
	var problem: String = "" if flight != null else "a host alone could not launch"
	if problem == "":
		flight.run_seed = run.state.plan.run_seed
		flight.level_seed = run.state.current_level_seed()
		flight.level_index = run.state.level_index
		flight.coop_run = run
		CoopRunKeep.follow(flight)
		if not store.has_save():
			problem = "the save went before the game was open"
	if problem == "":
		problem = flight.fly(AcceptanceCoopRunPair._session(flight), ShipInputSource.new())
	for tries: int in CoopTeamFlights.TRIES:
		if problem != "" or not flight.coop.waiting():
			break
		flight.coop.tick()
		OS.delay_usec(300)
	if problem == "":
		CoopRunKeep.follow(flight)
		run.state.lose()
		if store.has_save() or CoopRunKeep.rebuild(store) != null:
			problem = "a run under way can be brought back"
	if flight != null:
		flight.stop()
	station.stop()
	store.discard()
	return problem


## A newer build's file stands in for one that cannot be deleted: it is tried once a level.
func test_a_save_that_cannot_go_is_tried_again_on_the_next_level() -> String:
	var store: CoopRunSaveStore = _kept_store()
	var text: String = FileAccess.get_file_as_string(PATH)
	var file: FileAccess = FileAccess.open(PATH, FileAccess.WRITE)
	file.store_string("{\"version\": %d}" % (CoopRunSave.VERSION + 1))
	file.close()
	var flight: CoopFlight = CoopFlight.new()
	flight.coop_run = CoopRun.new(TEAM_SEED, true, 3)
	flight.coop_run.kept = store
	flight.coop = HostedCoop.new()
	flight.coop.client = NetClient.new(Sim.new(TEAM_SEED, 1))
	flight.coop.client.sim.tick = 1  # Its game has started.
	CoopRunKeep.follow(flight)
	var refused: bool = store.has_save() and flight.coop_run.kept == store
	file = FileAccess.open(PATH, FileAccess.WRITE)
	file.store_string(text)
	file.close()
	CoopRunKeep.follow(flight)
	var once: bool = store.has_save()
	flight.level_index = 1
	CoopRunKeep.follow(flight)
	var gone: bool = not store.has_save() and flight.coop_run.kept == null
	store.discard()
	return "" if refused and once and gone else "refused %s, once a level %s, gone on the next %s" % [refused, once, gone]
