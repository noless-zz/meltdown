extends RefCounted

## The menu's "Mute Pilot N" rows in a co-op game (#3111, MP-9, MP-1, MP-2): one for
## each other pilot who is there, in a level, on its end screens and at the shaft
## choice; what a press does, and that the choice lasts for the run and a rejoin. The
## flows run two pilots from their bases over 127.0.0.1 (`CoopShaftPilots`): the host
## talks, the joiner mutes them, and the joiner's own `VoiceWiring` says what is heard.

const Fly: GDScript = preload("res://tests/test_coop_menu_fly_again.gd")
const TEAM_SEED: int = 3111
const OWN: int = 1
## Frames the host speaks before the test looks at what the joiner heard.
const SPOKEN: int = 20

var _team: CoopShaftPilots = null
## The joiner's voice in the scene, and their menu's Mute rows.
var _voice: VoiceWiring = null
var _rows: DevMenuMute = null


func test_a_row_for_each_other_pilot_who_is_there() -> String:
	var level_start: LevelStart = LevelStart.new()
	level_start.coop_flown = _four()
	level_start.coop_flown.muted_ships = [2] as Array[int]  # Muted in the lobby.
	for place: String in DevMenuPlaces.ALL:
		var expected: Array[String] = ["Mute Pilot 1", "Unmute Pilot 3", "Mute Pilot 4"]
		if place == DevMenuPlaces.BASE:
			expected = []
		var shown: Array[String] = _shown(level_start, place)
		if shown != expected:
			return "at %s the menu shows %s, expected %s" % [place, shown, expected]
	_drop(level_start.coop_flown, 3)
	if _shown(level_start, DevMenuPlaces.MINE) != ["Mute Pilot 1", "Unmute Pilot 3"]:
		return "with pilot 4 gone the menu shows %s" % [_shown(level_start, DevMenuPlaces.MINE)]
	level_start.coop_flown.end_reason = "the host left the game"
	if not _shown(level_start, DevMenuPlaces.MINE).is_empty():
		return "a game that is over still has rows"
	level_start.coop_flown = null
	return "" if _shown(level_start, DevMenuPlaces.MINE).is_empty() else "solo has rows"


func test_three_rows_fit_the_menu() -> String:
	var level_start: LevelStart = LevelStart.new()
	level_start.coop_flown = _four()
	level_start.coop_flown.muted_ships = [0, 2, 3] as Array[int]
	var model: DevMenuModel = _model(level_start, DevMenuPlaces.MINE)
	if not DevMenuWalk.select(model, "mute_4"):
		return "the stick never reached pilot 4's row"
	if model.rows.rows().size() > model.spec.max_rows_visible or model.rows.first != 0:
		return "the section scrolls: %d rows" % model.rows.rows().size()
	for row: int in model.rows.rows():
		if DevMenu.row_text(model, row, true).length() > model.spec.max_row_chars:
			return "\"%s\" is too long" % DevMenu.row_text(model, row, true)
	return ""


## Through the menu as the pilot works it: the stick and A.
func test_a_press_mutes_at_once_and_the_menu_stays_open() -> String:
	var level_start: LevelStart = LevelStart.new()
	var flight: CoopFlight = _four()
	level_start.coop_flown = flight
	var wiring: DevMenuWiring = Fly._wired(level_start, Callable())
	Fly._tap(wiring, 1.0)
	var at: float = DevMenuWalk.select_wired(wiring, "mute_3", 2.0)
	at = DevMenuWalk.press_wired(wiring, DevMenuModel.CONFIRM, at)
	var muted: Array[int] = flight.muted_ships.duplicate()
	var reads: Array[String] = wiring.menu.texts()
	var problem: String = ""
	if muted != [2] or not wiring.is_open():
		problem = "the press muted %s, the menu open: %s" % [muted, wiring.is_open()]
	elif not reads.has("> Unmute Pilot 3"):
		problem = "after the press the menu reads %s" % [reads]
	at = DevMenuWalk.press_wired(wiring, DevMenuModel.CONFIRM, at)
	if problem == "" and (not flight.muted_ships.is_empty() or not wiring.menu.texts().has("> Mute Pilot 3")):
		problem = "the second press left %s muted: %s" % [flight.muted_ships, wiring.menu.texts()]
	_drop(flight, 2)
	wiring.read(ControllerSampler.idle_values(), at)
	if problem == "" and (wiring.menu.model.kind() == "mute_3" or wiring.menu.texts().any(func(line: String) -> bool:
			return line.contains("Pilot 3"))):
		problem = "a pilot who left with the menu open is still listed: %s" % [wiring.menu.texts()]
	wiring.menu.free()
	return problem


## A mute after the next level's flight was made still reaches that level.
func test_a_mute_reaches_a_next_level_already_made() -> String:
	var level_start: LevelStart = LevelStart.new()
	level_start.coop_flown = _four()
	level_start.coop_flown.chosen_next = CoopFlight.new()
	var entry: DevMenuMute = DevMenuMute.new()
	entry.level_start = level_start
	entry.choose("mute:3")
	var next: Array[int] = level_start.coop_flown.chosen_next.muted_ships
	entry.choose("mute:%d" % OWN)
	if level_start.coop_flown.muted_ships != [3]:
		return "the flight has %s muted" % [level_start.coop_flown.muted_ships]
	return "" if next == [3] else "the next level has %s muted" % [next]


func test_a_mute_in_level_one_holds_in_level_two_until_it_is_undone() -> String:
	var problem: String = _launch()
	if problem == "":
		problem = _hears(true, "before the mute")
	if problem == "":
		_rows.choose("mute:0")
		problem = _hears(false, "in level 1")
	if problem == "":
		_team._escape()
		for player: int in 2:
			if problem == "":
				problem = _team.press_on(player)
	if problem == "":
		problem = _team.pick(0)
	if problem == "" and not _until(func() -> bool: return _team.flies(0, 1) and _team.flies(1, 1)):
		problem = "the team did not fly level 2"
	if problem == "":
		problem = _hears(false, "in level 2")
	if problem == "" and DevMenuMute.pilots(_team.pilots[1].flight()) != ({0: true} as Dictionary[int, bool]):
		problem = "level 2's rows are %s" % DevMenuMute.pilots(_team.pilots[1].flight())
	if problem == "":
		_rows.choose("mute:0")
		problem = _hears(true, "after the unmute")
	_stop()
	return problem


func test_a_mute_at_the_shaft_choice_holds_after_a_rejoin() -> String:
	var problem: String = _launch()
	if problem == "":
		_team._escape()
		for player: int in 2:
			if problem == "":
				problem = _team.press_on(player)
	if problem == "" and _shown(_team.pilots[1].level_start, DevMenuPlaces.SHAFT) != ["Mute Pilot 1"]:
		problem = "the shaft choice shows %s" % [_shown(_team.pilots[1].level_start, DevMenuPlaces.SHAFT)]
	if problem == "":
		_rows.choose("mute:0")
		problem = _hears(false, "at the shaft choice")
	if problem == "":
		problem = _team.leave(1, RunAbandon.LEFT_REASON)
	if problem == "":
		problem = _team.pick(0)
	if problem == "" and not _team.until(func() -> bool: return _team.flies(0, 1)):
		problem = "the host never flew level 2"
	if problem == "":
		problem = _team.rejoin(1)
	if problem == "" and not _until(func() -> bool: return _team.flies(1, 1)):
		problem = "the joiner did not come back on level 2"
	if problem == "":
		problem = _hears(false, "after the rejoin")
	_stop()
	return problem


func _launch() -> String:
	_team = CoopShaftPilots.new(TEAM_SEED)
	_voice = VoiceWiring.new()
	_voice.attach(_team.pilots[1].world)
	_rows = DevMenuMute.new()
	_rows.level_start = _team.pilots[1].level_start
	_rows.voice = _voice
	var problem: String = CoopBasePilot.launch_together(_team.pilots[0], _team.pilots[1])
	if problem == "" and not _until(func() -> bool: return _team.flies(0, 0) and _team.flies(1, 0)):
		problem = "the team did not fly level 1"
	return problem


func _stop() -> void:
	_team.stop()
	_team = null
	_voice = null
	_rows = null


## The host talks until `SPOKEN` frames have reached the joiner's inbox; "" when the
## joiner heard them, or none of them, as `expected`.
func _hears(expected: bool, when: String) -> String:
	var inbox: VoiceInbox = _team.pilots[1].flight().coop.client.voice.inbox
	var arrived: int = inbox.taken + inbox.dropped
	_voice.update(_team.pilots[1].session)
	var heard: int = _voice.heard.get(0, 0)
	var tick: Array[int] = [0]
	var came: bool = _until(func() -> bool:
		tick[0] += 1
		if tick[0] % 2 == 0:  # Under a real talker's 50 frames a second.
			_team.pilots[0].flight().coop.client.speak(PackedByteArray([1, 2, 3]))
		return inbox.taken + inbox.dropped >= arrived + SPOKEN)
	if not came:
		return "the host's voice never arrived %s" % when
	_voice.update(_team.pilots[1].session)
	heard = _voice.heard.get(0, 0) - heard
	return "" if (heard >= SPOKEN if expected else heard == 0) else "%s the joiner heard %d of %d frames" % [when, heard, SPOKEN]


## `CoopShaftPilots.until` with the joiner's voice updated every frame, as the scene does.
func _until(done: Callable) -> bool:
	return _team.until(func() -> bool:
		if _team.pilots[1].session != null:
			_voice.update(_team.pilots[1].session)
		return done.call())


## A co-op level of four with this pilot in ship `OWN`, nothing on the network.
static func _four() -> CoopFlight:
	var flight: CoopFlight = CoopFlight.hosting(null, [])
	flight.coop = HostedCoop.new()
	flight.coop.client = NetClient.new(Sim.new(TEAM_SEED, 4))
	flight.coop.others.take(flight.coop.client.sim, OWN, flight.coop.client.heads)
	return flight


## `ship`'s pilot stopped sending heads long ago, which is how every view reads a drop.
static func _drop(flight: CoopFlight, ship: int) -> void:
	flight.coop.client.heads.take(ship, -NetHeads.SILENT_TICKS * 2, Vector3.FORWARD)
	flight.coop.others.take(flight.coop.client.sim, OWN, flight.coop.client.heads)


## The words of every Mute row a menu opened at `place` has, top to bottom.
static func _shown(level_start: LevelStart, place: String) -> Array[String]:
	var model: DevMenuModel = _model(level_start, place)
	var texts: Array[String] = []
	for index: int in model.spec.entries.size():
		if model.is_shown(index) and DevMenuSpecTeam.ship_of(str(model.spec.entries[index]["kind"])) >= 0:
			texts.append(DevMenu.row_text(model, index, false))
	return texts


static func _model(level_start: LevelStart, place: String) -> DevMenuModel:
	var model: DevMenuModel = DevMenuModel.new(DevMenuSpec.load_file(), [])
	model.place = place
	var entry: DevMenuMute = DevMenuMute.new()
	entry.level_start = level_start
	entry.show_on(model)
	model.open("")
	return model
