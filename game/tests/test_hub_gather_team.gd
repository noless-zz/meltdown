extends RefCounted

## Three headsets' bases launch together over 127.0.0.1 (#3295; COOP-7, MP-1, MP-8,
## CMF-8): the host stands in the third pilot's base, the second in the host's and the
## third at home. All are in the host's base before anyone's launch begins, the game
## is reached in the lobby's order with everyone's own ship, and after it each is at home.

const Pilot: GDScript = preload("res://tests/hub_dock_checks.gd")
const TRIES: int = 6000

## Each a main scene with its base open, the host's first.
var _pilots: Array[RefCounted] = []
## Who began the launch, and who came to the level, in order.
var _began: Array[int] = []
var _flew: Array[int] = []


func test_three_pilots_leave_from_the_hosts_base_and_come_home_to_their_own() -> String:
	var problem: String = _meet()
	var ships: Array[String] = []
	if problem == "":
		problem = _spread_out()
	if problem == "":
		for player: CoopLobbyPlayer in _hub(0).coop.lobby.players:
			ships.append(player.ship)
		problem = _hub(0).coop.press(CoopStationRows.LAUNCH)
	if problem == "":
		problem = _come_together()
	if problem == "" and not _until(func() -> bool: return _flew.size() == 3 and not _waiting()):
		problem = "the team never flew: began %s, flew %s, %s" % [_began, _flew, _ends()]
	if problem == "" and (_began != [0, 1, 2] or _flew != [0, 1, 2]):
		problem = "the launch began for %s and they flew in order %s" % [_began, _flew]
	if problem == "":
		problem = _in_their_ships(ships)
	if problem == "":
		problem = _come_home()
	return _done(problem)


## Three bases in one lobby, everyone's card with everyone.
func _meet() -> String:
	for index: int in 3:
		var pilot: RefCounted = Pilot.new()
		_pilots.append(pilot)
		var problem: String = pilot._open(1)
		if problem != "":
			return problem
	_hub(0).coop.press(CoopStationRows.HOST)
	for index: int in [1, 2]:
		_hub(index).coop.press("%s127.0.0.1:%d" % [CoopStationRows.JOIN_LAN, _hub(0).coop.lobby_host.port])
		if not _until(func() -> bool: return _hub(index).coop.lobby != null):
			return "pilot %d never got in" % (index + 1)
	var all: bool = _until(func() -> bool:
		return [0, 1, 2].all(func(index: int) -> bool:
			return [1, 2, 3].all(func(id: int) -> bool: return _hub(index).coop.lobby.cards.state(id) == CoopLobbyCards.THERE)))
	return "" if all else "the cards never went round"


func _spread_out() -> String:
	_hub(0).dock.press(HubDock.VISIT + "3")
	_hub(1).dock.press(HubDock.VISIT + "1")
	for index: int in 3:
		_hub(index).coop.press(CoopStationRows.READY)
	var ready: bool = _until(func() -> bool:
		return _hub(0).visit.card != null and _hub(1).visit.card != null and not _hub(0).visit.changing() \
			and not _hub(1).visit.changing() and _hub(0).coop.lobby.launch_problem() == "")
	return "" if ready else "the pilots never were in each other's bases, ready"


## Frames until the host's launch begins; "" when all are in his base by then, in time.
func _come_together() -> String:
	var frames: int = 0
	while not _hub(0).launching.is_launching():
		_step()
		frames += 1
		if _hub(1).visit.changing() or _hub(1).dock.host_id != 1:
			return "the pilot who was in the host's base is taken elsewhere"
		if not _began.is_empty() and _began[0] != 0:
			return "pilot %d's launch began before the host's" % (_began[0] + 1)
		if frames * AcceptanceAimProbe.FRAME > HubDock.GATHER_MAX + 0.1:
			return "the launch had not begun after %d frames" % frames
	if _hub(0).visit.card != null or _hub(0).dock.host_id != 0:
		return "the host's launch began in another base than his own"
	for index: int in [1, 2]:
		if _hub(index).dock.host_id != 1 or _hub(index).visit.card == null or _hub(index).visit.changing():
			return "pilot %d is not in the host's base as the launch begins" % (index + 1)
	# Well before the limit, or the answers were never heard.
	return "" if frames * AcceptanceAimProbe.FRAME < HubDock.GATHER_MAX - 0.1 else "the host waited to the end: %d frames" % frames


func _in_their_ships(ships: Array[String]) -> String:
	for index: int in 3:
		var flight: CoopFlight = _flight(index)
		if flight.coop.client.own_ship != index:
			return "pilot %d flies ship %d" % [index + 1, flight.coop.client.own_ship]
		if flight.ships != ships:
			return "pilot %d has other ships than the lobby had" % (index + 1)
		if flight.end_reason != "":
			return "pilot %d's game ended: %s" % [index + 1, flight.end_reason]
	return ""


func _come_home() -> String:
	for index: int in 3:
		var level_start: LevelStart = _pilots[index]._main.get("level_start")
		_flight(index).agreed_sim().ships[0].escaped = true
		if not _hub(index).open_after(level_start, _pilots[index]._main.get("session")):
			return "pilot %d's base stayed shut" % (index + 1)
		_hub(index).room.crowd.settle()
		var problem: String = Pilot.ROOM_CHECK.wait_for_arrival(_pilots[index]._main, _hub(index))
		if problem == "" and (_hub(index).visit.card != null or _hub(index).dock.host_id != 0):
			problem = "he is in player %d's base" % _hub(index).dock.host_id
		if problem == "":
			problem = Pilot.Check.shown_problem(_hub(index), _hub(index).base_card())
		if problem != "":
			return "after the run, pilot %d: %s" % [index + 1, problem]
	return ""


func _step() -> void:
	for index: int in 3:
		_pilots[index]._frame()
		if _hub(index).launching.is_launching() and not _began.has(index):
			_began.append(index)
		if _flight(index) != null and not _flew.has(index):
			_flew.append(index)


func _until(done: Callable) -> bool:
	for tries: int in TRIES:
		if done.call():
			return true
		if _pilots.size() < 3:
			return false
		_step()
		OS.delay_usec(200)
	return false


func _waiting() -> bool:
	return [0, 1, 2].any(func(index: int) -> bool: return _flight(index).coop == null or _flight(index).coop.waiting())


func _ends() -> Array:
	return [0, 1, 2].map(func(index: int) -> String:
		return _flight(index).end_reason if _flight(index) != null else str(_hub(index).coop.join_problem))


func _hub(index: int) -> HubWiring:
	return _pilots[index]._hub


func _flight(index: int) -> CoopFlight:
	return (_pilots[index]._main.get("level_start") as LevelStart).coop_flown


func _done(problem: String) -> String:
	for pilot: RefCounted in _pilots:
		var level_start: LevelStart = pilot._main.get("level_start")
		for flight: CoopFlight in [level_start.coop, level_start.coop_flown]:
			if flight != null:
				flight.stop()
		pilot._done("")
	_pilots.clear()
	return problem
