class_name CoopEscapeTeam
extends CoopTeamFlights

## A co-op team of two to four on the escape screen as the scene runs it (#3152):
## `CoopTeamFlights`' game over 127.0.0.1, with each player's own base, profile and
## end screens stepped through `LevelChange.due` every frame. The end is set on every
## copy of the game's sim. For the run's last level the runs move on by themselves
## and the first level's game stands in for it.

const FRAME: float = 1.0 / 60.0
const CARRIED: Dictionary = {"scrap_alloy": 2}

## Each player's base, with the flight they fly as its level.
var pilots: Array[CoopBasePilot] = []
var ends: Array[DestroyedWiring] = []
## The frame on which each player left the escape screen, for the shafts or for home; -1 before.
var left: Array[int] = []
var frames: int = 0
## Players who hold A now.
var holding: Array[int] = []

var _sessions: Dictionary[int, LocalSession] = {}


## `players` fly level 1, or the run's last level when `last`, until all ships but
## `lost` (a ship's index, -1 for none) escape it.
func end_level(players: int, run_seed: int, last: bool, lost: int = -1) -> String:
	var problem: String = start(players, run_seed)
	if problem != "":
		return problem
	for player: int in players:
		if last:
			_go_to_the_last(flights[player])
		var pilot: CoopBasePilot = CoopBasePilot.new(player + 1)
		pilot.hub.close()
		pilot.level_start.coop_flown = flights[player]
		pilot.session = _sessions[player]
		pilots.append(pilot)
		ends.append(DestroyedWiring.new())
		left.append(-1)
	var sims: Array[Sim] = [flights[0].coop.host.sim]
	for flight: CoopFlight in flights:
		sims.append(flight.agreed_sim())
	for sim: Sim in sims:
		sim.collected.assign(CARRIED)
		for ship: int in sim.ships.size():
			sim.ships[ship].escaped = ship != lost
			if ship == lost:
				sim.ships[ship].hull = 0.0
	return ""


## Everyone but the players in `slow` sees the prompt.
func all_prompted(slow: Array[int] = []) -> bool:
	return _until(func() -> bool:
		return range(ends.size()).all(func(player: int) -> bool:
			return slow.has(player) or idle.has(player) or ends[player].escape.sequence.prompt_shown()))


## `player` lets go of A, presses it and lets go again.
func press(player: int) -> void:
	tick()
	holding.append(player)
	tick()
	holding.erase(player)


func run_frames(count: int) -> void:
	for frame: int in count:
		tick()
		OS.delay_usec(300)


## Flies on until everyone there has left the screen. "" when the last did at most
## half a second after the first, and each to the right place.
func leave_together(home: bool) -> String:
	var there: Array[int] = []
	there.assign(range(left.size()).filter(func(player: int) -> bool: return not idle.has(player)))
	if not _until(func() -> bool: return there.all(func(player: int) -> bool: return left[player] >= 0)):
		return "someone never left the escape screen: %s" % [left]
	var at: Array = there.map(func(player: int) -> int: return left[player])
	if at.max() - at.min() > 30:
		return "the players left the escape screen on the frames %s" % [left]
	for player: int in there:
		if pilots[player].hub.is_open() != home or ends[player].escape.choice.is_open() == home:
			return "player %d went %s" % [player, "home" if pilots[player].hub.is_open() else "to the shafts"]
	return ""


## Nobody has left the screen, and every screen is up and fully dark now. `fade_dropped`
## alone misses a screen that goes away: it is only set while one is up.
func still_there() -> String:
	for player: int in left.size():
		if left[player] >= 0 or ends[player].fade_dropped:
			return "player %d left the escape screen (%d), or it let light in" % [player, left[player]]
		if not ends[player].escape.sequence.line_shown() or ends[player].fade_alpha() < 1.0:
			return "player %d's escape screen went away while the team waits" % player
	return ""


## "" when `player`'s own profile holds what the team carried, once.
func banked_once(player: int) -> String:
	var kept: int = pilots[player].level_start.run.profile.count_of("scrap_alloy")
	return "" if kept == CARRIED["scrap_alloy"] else "player %d banked %d" % [player, kept]


func tick() -> void:
	super()
	frames += 1
	for player: int in pilots.size():
		var pilot: CoopBasePilot = pilots[player]
		if idle.has(player) or pilot.flight() == null:
			continue
		ends[player].read_buttons({DestroyedWiring.RESTART_BUTTON: holding.has(player)})
		LevelChange.due(pilot.hub, ends[player], pilot.level_start, pilot.session, HeadRecentre.new(), FRAME, false)
		if left[player] < 0 and (pilot.hub.is_open() or ends[player].escape.choice.is_open()):
			left[player] = frames


func stop() -> void:
	super()
	for pilot: CoopBasePilot in pilots:
		pilot.stop()


func _fly(player: int, flight: CoopFlight) -> String:
	_sessions[player] = AcceptanceCoopRunPair._session(flight)
	return flight.fly(_sessions[player], _pilot(player))


static func _go_to_the_last(flight: CoopFlight) -> void:
	var run: CoopRun = flight.coop_run
	while not run.on_last_level():
		run.escape_for_choice({})
		run.state.choose(run.state.offer()[0])
		run.begin_level()
	flight.level_index = run.state.level_index
