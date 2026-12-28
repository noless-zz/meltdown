class_name CoopShaftPilots
extends RefCounted

## A host and a joiner for tests of the co-op shaft choice as the scene runs it
## (#3110): each at their own base (`CoopBasePilot`) with their own end screens and
## shaft panel, stepped through `LevelChange.due` every frame. The escape is set on
## every copy of the game's sim; the panels are pressed and the menu's row chosen.
## Without a rig no dig is played, so a panel takes a press on the frame it opens.

const FRAME: float = 1.0 / 60.0
const TRIES: int = 6000
const FLOWN_TICKS: int = 30
## What the team carries out of each level.
const CARRIED: Dictionary = {"scrap_alloy": 2}

var pilots: Array[CoopBasePilot] = []
var ends: Array[DestroyedWiring] = [DestroyedWiring.new(), DestroyedWiring.new()]
## Each pilot's statistics before the launch.
var _before: Array[Dictionary] = []


func _init(team_seed: int) -> void:
	pilots = [CoopBasePilot.new(1, [team_seed]), CoopBasePilot.new(2)]
	for pilot: CoopBasePilot in pilots:
		_before.append(pilot.level_start.run.profile.stats.to_dict())


## Launches the run and plays it until both sit at the choice after level `index`,
## from 0; the host picks every shaft before. "" or what went wrong.
func fly_to_choice(index: int) -> String:
	var problem: String = CoopBasePilot.launch_together(pilots[0], pilots[1])
	for level: int in index + 1:
		if problem == "" and level > 0:
			problem = pick(0)
		if problem == "" and not until(func() -> bool: return flies(0, level) and flies(1, level)):
			problem = "the team did not fly level %d" % (level + 1)
		if problem == "":
			escape()
			problem = press_together()
	return problem


## Whether `player` flies level `index` of the run, a few agreed ticks in.
func flies(player: int, index: int) -> bool:
	var flight: CoopFlight = pilots[player].flight()
	return flight != null and flight.level_index == index and flight.agreed_sim() != null \
		and not flight.coop.waiting() and flight.agreed_sim().tick >= FLOWN_TICKS


## Everyone presses on from the escape screen (#3152), which opens every shaft panel.
func press_together() -> String:
	for player: int in pilots.size():
		if not until(prompted.bind(player)):
			return "player %d never saw the escape screen" % player
	for player: int in pilots.size():
		press(player)
	return "" if until(func() -> bool: return ends.all(func(end: DestroyedWiring) -> bool:
		return end.escape.choice.is_open())) else "the team's presses did not open every shaft panel"


## Whether `player`'s escape screen shows its prompt.
func prompted(player: int) -> bool:
	return ends[player].escape.sequence.prompt_shown()


## `player` lets go of A and presses it.
func press(player: int) -> void:
	_frame(player, false)
	_frame(player, true)


## `player`, back once the team has gone on, presses on alone, which opens their
## shaft panel on that frame.
func press_on(player: int) -> String:
	var end: EscapeEndWiring = ends[player].escape
	if not until(prompted.bind(player)):
		return "player %d never saw the escape screen" % player
	press(player)
	return "" if end.choice.is_open() else "player %d's press opened no shaft panel" % player


## `player` confirms the first shaft on their panel; the level it leads to flies later.
func pick(player: int) -> String:
	var run: CoopRun = pilots[player].flight().coop_run
	var choice: ShaftChoiceWiring = ends[player].escape.choice
	var kind: String = run.state.offer()[0]
	choice.model.highlight = choice.model.kinds.find(kind)
	_frame(player, false)
	_frame(player, true)
	return "" if run.state.current_shaft() == kind or run.requested == kind else "player %d's pick was refused" % player


## `player` chooses Return to base at the shaft choice: home on that same frame, with
## `reason` on the Co-op station and the panel gone.
func leave(player: int, reason: String) -> String:
	var pilot: CoopBasePilot = pilots[player]
	var entry: DevMenuReturn = DevMenuReturn.new()
	entry.wire(pilot.level_start, Callable(), ends[player], pilot.hub.is_open)
	entry.choose(DevMenuModel.RETURN)
	_frame(player, false)
	if not pilot.hub.is_open() or pilot.flight() != null or entry.pending():
		return "player %d is not home" % player
	if pilot.hub.alpha() != 1.0 or ends[player].escape.choice.is_open():
		return "player %d's base opened in view, or behind the shaft panel" % player
	return "" if station_text(player).contains(reason) else "player %d reads \"%s\"" % [player, station_text(player)]


## `player` presses Rejoin at the base and is back in the game. "" or what went wrong.
func rejoin(player: int) -> String:
	var station: CoopStation = pilots[player].hub.coop
	if station.rejoin == null:
		return "player %d is offered no Rejoin" % player
	station.press(CoopStationRows.REJOIN)
	var back: bool = until(func() -> bool:
		return station.rejoin_gone != "" or (pilots[player].flight() != null and not pilots[player].flight().coop.waiting()))
	return "" if back and station.rejoin_gone == "" else "player %d did not get back: \"%s\"" % [player, station.rejoin_gone]


## "" when `player`'s own profile counts one run started and `escapes` escapes with
## what they carried, each once, and no win or loss.
func counted_once(player: int, escapes: int) -> String:
	var want: Dictionary = _before[player].duplicate()
	want["runs_started"] += 1
	want["levels_escaped"] += escapes
	want["deepest_level"] = maxi(want["deepest_level"], escapes)
	want["components_banked"] += escapes * int(CARRIED["scrap_alloy"])
	var profile: Profile = pilots[player].level_start.run.profile
	if profile.stats.to_dict() != want:
		return "player %d's statistics are %s, expected %s" % [player, profile.stats.to_dict(), want]
	var kept: int = profile.count_of("scrap_alloy")
	return "" if kept == escapes * int(CARRIED["scrap_alloy"]) else "player %d banked %d" % [player, kept]


func station_text(player: int) -> String:
	return str(pilots[player].hub.coop.rows()[0]["text"])


func until(done: Callable) -> bool:
	for tries: int in TRIES:
		if done.call():
			return true
		for player: int in pilots.size():
			_frame(player, false)
		OS.delay_usec(300)
	return false


func stop() -> void:
	for pilot: CoopBasePilot in pilots:
		pilot.stop()


## One frame of `player`'s scene, with A `pressed` or not.
func _frame(player: int, pressed: bool) -> void:
	var pilot: CoopBasePilot = pilots[player]
	pilot.step()
	if pilot.flight() == null:
		return
	var values: Dictionary = ControllerSampler.idle_values()
	values["buttons"] = {DestroyedWiring.RESTART_BUTTON: pressed}
	ends[player].read_buttons(ends[player].escape.read(values)["buttons"])
	if LevelChange.due(pilot.hub, ends[player], pilot.level_start, pilot.session, HeadRecentre.new(), FRAME,
			false) != LevelChange.NONE:
		pilot.session = pilot.level_start.fresh_session(pilot.world, ShipInputSource.new(), pilot.session)


func escape() -> void:
	var sims: Array[Sim] = [pilots[0].flight().coop.host.sim]
	for pilot: CoopBasePilot in pilots:
		sims.append(pilot.flight().agreed_sim())
	for sim: Sim in sims:
		sim.collected.assign(CARRIED)
		for ship: ShipState in sim.ships:
			ship.escaped = true
