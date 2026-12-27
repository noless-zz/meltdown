extends RefCounted

## The way home from a co-op game that cannot be opened (#3100), or whose level cannot
## be built (#3102), frame by frame in the main scene (CMF-8, MP-8): from the frame the
## launch, or the shaft confirm, is dark until the base is open, no frame shows the
## level the pilot would fly alone.

const FRAME: float = 1.0 / 60.0
const RUN_SEED: int = 3100
## The glow, the iris and the fade of a launch, and the dig before the shaft panel,
## each play a few seconds.
const WAIT_FRAMES: int = 1800
## The base may take this many frames after the level was built.
const HOME_FRAMES: int = 3
const PORT_TAKEN: String = "could not open a port"
const NOT_BUILT: String = "could not be built"
## A source no level is built from.
const NO_LEVEL: String = "seed:1:robots=0"

var _main: Node = null
var _fade: FadeOverlay = null


func test_a_first_level_that_cannot_open_stays_dark_until_the_base() -> String:
	return _run(func(taken: int) -> String:
		var hub: HubWiring = _main.get("hub")
		hub.coop.flight.listen_port = taken
		return "" if _frames(func() -> bool: return _level_start().coop_flown != null) else "the launch never flew")


func test_a_second_level_that_cannot_open_stays_dark_until_the_base() -> String:
	return _run(func(taken: int) -> String:
		return _fail_level_two(func(next: CoopFlight) -> void: next.listen_port = taken))


## The level itself cannot be built (#3102).
func test_a_first_level_that_cannot_be_built_stays_dark_until_the_base() -> String:
	return _run(func(_taken: int) -> String:
		if not _frames(func() -> bool: return _level_start().coop != null):
			return "the launch never began"
		_level_start().coop.level_terms().source = NO_LEVEL
		return "" if _frames(func() -> bool: return _level_start().coop_flown != null) else "the launch never flew", NOT_BUILT)


func test_a_second_level_that_cannot_be_built_stays_dark_until_the_base() -> String:
	return _run(func(_taken: int) -> String:
		return _fail_level_two(func(next: CoopFlight) -> void: next.level_terms().source = NO_LEVEL), NOT_BUILT)


## Flies level 1, escapes, picks a shaft and has `spoil` go to the flight it leads to
## before the frame that tries it.
func _fail_level_two(spoil: Callable) -> String:
	if not _frames(func() -> bool: return _level_start().coop_flown != null and _fade.get_alpha() == 0.0):
		return "level 1 never flew"
	var flight: CoopFlight = _level_start().coop_flown
	var escape: EscapeEndWiring = (_main.get("destroyed") as DestroyedWiring).escape
	for sim: Sim in [flight.coop.host.sim, flight.agreed_sim()]:
		sim.ships[0].escaped = true
	if not _frames(func() -> bool: return escape.sequence.prompt_shown()):
		return "the escape screen never asked"
	_press()
	if not _frames(func() -> bool: return escape.choice.choosing()):
		return "the shaft panel never opened"
	_press()
	var next: CoopFlight = CoopNextLevel.of(flight)
	if next == null or not bool(_main.get("level_build_held")) or _fade.get_alpha() != 1.0:
		return "the confirm did not hold the build in the dark"
	spoil.call(next)
	_frame(false)
	return "" if _level_start().coop_flown == next else "level 2 was not tried"


## Launches a co-op run hosted alone from the base in the main scene, has `fail` go to
## the frame its level cannot fly, handing it a port in use, then watches the view until
## the base says `reason`.
func _run(fail: Callable, reason: String = PORT_TAKEN) -> String:
	_main = (load("res://main.tscn") as PackedScene).instantiate()
	_main.get_node("XRRig").call("build")
	_main.call("_ready")
	_fade = _main.get("fade_overlay")
	var hub: HubWiring = _main.get("hub")
	hub.coop = CoopStation.new(hub.coop_ship)
	hub.coop.beacon_address = "127.0.0.1"
	hub.coop.beacon_port = 9
	_level_start().run = RunWiring.new(RUN_SEED, null, func() -> int: return RUN_SEED)  # In memory: no profile is written.
	var taken: ENetConnection = ENetConnection.new()
	taken.create_host_bound("*", 0, 1)
	var problem: String = "" if StartChoice.open_hub(hub, _level_start(), _main.get("destroyed")) else "no base"
	if problem == "" and not _frames(func() -> bool: return not hub.launching.holding()):
		problem = "the base never came up"
	if problem == "":
		for row: String in [CoopStationRows.HOST, CoopStationRows.READY, CoopStationRows.LAUNCH]:
			hub.coop.press(row)
		problem = "the launch left no flight" if hub.coop.flight == null else str(fail.call(taken.get_local_port()))
	if problem == "":
		problem = _dark_until_home(hub, reason)
	if _level_start().coop_flown != null:
		_level_start().coop_flown.stop()
	hub.coop.stop()
	taken.destroy()
	_main.free()
	return problem


## From the frame the level was built on: "" when every frame is fully dark until the
## base is open, and the base then says `reason`.
func _dark_until_home(hub: HubWiring, reason: String) -> String:
	for frame: int in HOME_FRAMES:
		if _fade.get_alpha() < 1.0:
			return "frame %d after the build shows the level through a fade of %.2f" % [frame, _fade.get_alpha()]
		if hub.is_open():
			var text: String = str(hub.coop.rows()[0]["text"])
			return "" if text.contains(reason) and _level_start().coop_flown == null \
				else "the station reads \"%s\"" % text
		_frame(false)
	return "the base did not open"


func _level_start() -> LevelStart:
	return _main.get("level_start")


## Runs frames with no button held until `done`; false when it never is.
func _frames(done: Callable) -> bool:
	for frame: int in WAIT_FRAMES:
		if done.call():
			return true
		_frame(false)
	return false


## A fresh press: a frame with the button up, then one with it down.
func _press() -> void:
	_frame(false)
	_frame(true)


func _frame(confirm: bool) -> void:
	var values: Dictionary = ControllerSampler.idle_values()
	values["buttons"] = {DestroyedWiring.RESTART_BUTTON: true} if confirm else {}
	_main.call("apply_controls", values)
	_main.call("advance_frame", FRAME)
