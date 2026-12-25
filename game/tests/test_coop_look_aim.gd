extends RefCounted

## In co-op look-aim follows the module on the pilot's own ship (#2994, CMB-8,
## ARC-3): a host and a joiner start every level through `LevelStart`, as the
## scene does, and on presets 3 and 4 only the one with the module aims with the
## head, on the first level, on the next one and after a rejoin.

const RUN_SEED: int = 2994
const TRIES: int = 6000

var _stations: Array[CoopStation] = []
var _starts: Array[LevelStart] = []
var _sessions: Array[LocalSession] = [null, null]
var _world: Node3D = null


func test_look_aim_follows_the_hosts_own_module() -> String:
	return _whole_run(0)


func test_look_aim_follows_the_joiners_own_module() -> String:
	return _whole_run(1)


func _whole_run(fitted: int) -> String:
	_world = Node3D.new()
	var problem: String = _launch(fitted)
	if problem == "":
		problem = _aims(fitted, "on level 1")
	if problem == "":
		problem = _next_level()
	if problem == "":
		problem = _aims(fitted, "on level 2")
	if problem == "":
		problem = _rejoin()
	if problem == "":
		problem = _aims(fitted, "after the rejoin")
	for start: LevelStart in _starts:
		if start.coop_flown != null:
			start.coop_flown.stop()
	for station: CoopStation in _stations:
		station.stop()
	_world.free()
	_stations.clear()
	_starts.clear()
	_sessions = [null, null]
	return problem


## Player `fitted` has the module; both fly level 1 once this returns "".
func _launch(fitted: int) -> String:
	for player: int in 2:
		var modules: Array[String] = []
		if player == fitted:
			modules.append(ShipLoadout.LOOK_AIM_MODULE)
		_stations.append(AcceptanceCoopRunPair._station(modules))
		_starts.append(LevelStart.new(ComfortWiring.new(LatestInputSource.new(), ThumbstickMapping.new())))
	if _stations[0].press(CoopStationRows.HOST) != "":
		return "the host could not open its lobby"
	_stations[1].press("%s127.0.0.1:%d" % [CoopStationRows.JOIN_LAN, _stations[0].lobby_host.port])
	if not _until(func() -> bool: return _stations[1].screen() == CoopStationRows.LOBBY):
		return "the joiner never got into the lobby"
	for station: CoopStation in _stations:
		station.press(CoopStationRows.READY)
	if not _until(func() -> bool: return _stations[0].lobby.launch_problem() == ""):
		return "the team was never ready"
	_stations[0].press(CoopStationRows.LAUNCH)
	var hosting: CoopFlight = _stations[0].take_flight()
	hosting.start_run(RUN_SEED)
	_fly(0, hosting)
	if not _until(func() -> bool: return _stations[1].flight != null):
		return "the launch never reached the joiner"
	_fly(1, _stations[1].take_flight())
	return "" if _until(_both_fly) else "level 1 never started"


func _next_level() -> String:
	for start: LevelStart in _starts:
		start.coop_flown.coop_run.escape_for_choice({})
	var run: CoopRun = _starts[0].coop_flown.coop_run
	if not run.choose(run.state.offer()[0]):
		return "the host's pick was refused"
	_fly(0, null)
	var old: CoopFlight = _starts[1].coop_flown
	if not _until(func() -> bool:
			CoopNextLevel.follow(old)
			return CoopNextLevel.of(old) != null):
		return "the joiner never heard of level 2"
	_fly(1, null)
	return "" if _until(_both_fly) else "level 2 never started"


func _rejoin() -> String:
	var dropped: CoopFlight = _starts[1].coop_flown
	dropped.end_reason = "the host went quiet"
	var offer: CoopRejoin = CoopRejoin.after(dropped, 0.0)
	if offer == null:
		return "the dropped joiner was offered no way back"
	dropped.stop()
	_starts[1].coop_flown = null
	_sessions[1] = null
	var host: NetHost = _starts[0].coop_flown.coop.host
	if not _until(func() -> bool: return host.door.away_ships().has(1)):
		return "the host never saw the joiner go"
	_fly(1, offer.flight())
	if _starts[1].coop_flown == null:
		return "the rejoin did not fly"
	var back: NetClient = _starts[1].coop_flown.coop.client
	return "" if _until(func() -> bool: return back.rejoined_at >= 0) else "the joiner never came back"


## Starts `player`'s next session through its level start; `flight` null flies
## the run's next level.
func _fly(player: int, flight: CoopFlight) -> void:
	if flight != null:
		_starts[player].coop = flight
	_sessions[player] = _starts[player].fresh_session(_world, ShipInputSource.new())


func _aims(fitted: int, when: String) -> String:
	for player: int in 2:
		var comfort: ComfortWiring = _starts[player].comfort
		for number: int in [3, 4]:
			comfort.set_preset(number)
			if comfort.look_aim.enabled != (player == fitted):
				return "%s, with the module on ship %d, look-aim on ship %d at preset %d is %s" % [when, fitted,
					player, number, comfort.look_aim.enabled]
	return ""


func _both_fly() -> bool:
	return _starts.all(func(start: LevelStart) -> bool:
		return start.coop_flown != null and not start.coop_flown.coop.waiting())


func _until(done: Callable) -> bool:
	for tries: int in TRIES:
		if done.call():
			return true
		for player: int in 2:
			if _sessions[player] != null:
				_sessions[player].advance(ShipState.TICK_DT)
			else:
				_stations[player].poll(0.016)
		OS.delay_usec(300)
	return false
