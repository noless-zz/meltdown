extends RefCounted

## The menu's Level, Restart level and Flight test in a co-op level (#3002, MP-1,
## MP-2, MP-8, CMF-4): each would build a session for this headset alone, so they are
## hidden there, and a restart that waits or already fades is dropped. They are as
## before in solo, and every other row is as before in co-op. The network test flies
## two pilots over 127.0.0.1.

const FLY_AGAIN: Dictionary[String, String] = {
	DevMenuSpec.KIND_LEVEL: DevMenuModel.LEVEL_PREFIX + "seed:31",
	DevMenuSpec.KIND_RESTART: DevMenuModel.RESTART,
	DevMenuSpec.KIND_FLIGHT_TEST: DevMenuModel.FLIGHT_TEST,
}
const RUN_SEED: int = 12345
const JOINER_SEED: int = 2413
const TEAM_SEED: int = 3002
const FLOWN_TICKS: int = 120
const TRIES: int = 6000
const FRAME: float = 1.0 / 72.0
const FLIGHT_TEST_FILE: String = "user://test_coop_menu_fly_again.json"


func test_co_op_hides_these_three_rows_and_no_other() -> String:
	var level_start: LevelStart = LevelStart.new()
	var wiring: DevMenuWiring = _wired(level_start, Callable())
	var solo: Array[String] = _shown(wiring, 1.0)
	level_start.coop_flown = _host()
	var coop: Array[String] = _shown(wiring, 2.0)
	level_start.coop_flown = null
	var after: Array[String] = _shown(wiring, 3.0)
	wiring.menu.free()
	for kind: String in FLY_AGAIN:
		if not solo.has(kind):
			return "%s does not show in solo" % kind
		if coop.has(kind):
			return "%s shows in co-op" % kind
	var others: Array[String] = solo.filter(func(kind: String) -> bool: return not FLY_AGAIN.has(kind))
	others.append(DevMenuSpec.KIND_RETURN)  # Leaves the team; this solo level belongs to no run.
	others.sort()
	coop.sort()
	if coop != others:
		return "co-op shows %s, expected %s" % [coop, others]
	return "" if after == solo else "after the co-op level the menu shows %s, before it %s" % [after, solo]


## The model alone: the highlight cannot stay on a row that has just been hidden.
func test_the_highlight_leaves_a_hidden_row() -> String:
	var model: DevMenuModel = DevMenuModel.new(DevMenuSpec.load_file(), [])
	model.open("")
	if not DevMenuWalk.select(model, DevMenuSpec.KIND_RESTART):
		return "the row cannot be highlighted in solo"
	model.set_fly_again(false)
	var result: String = DevMenuWalk.tap(model, DevMenuModel.CONFIRM)
	return "" if not FLY_AGAIN.values().has(result) and model.kind() != DevMenuSpec.KIND_RESTART \
		else "the highlight stayed on %s, which gave \"%s\"" % [model.kind(), result]


func test_a_restart_fading_when_a_co_op_level_starts_is_dropped() -> String:
	for kind: String in FLY_AGAIN:
		var restarts: Array[String] = []
		var level_start: LevelStart = LevelStart.new()
		var wiring: DevMenuWiring = _wired(level_start, func() -> void: restarts.append(level_start.source))
		wiring.apply(FLY_AGAIN[kind])
		wiring.read(ControllerSampler.idle_values(), 1.0)
		wiring.read(ControllerSampler.idle_values(), 1.0 + DevMenuWiring.FADE_SECONDS * 0.5)
		var faded: float = wiring.alpha
		level_start.coop_flown = _host()
		level_start.source = "the team's"
		wiring.read(ControllerSampler.idle_values(), 1.0 + DevMenuWiring.FADE_SECONDS)
		var alpha: float = wiring.alpha
		_idle(wiring, 2.0)
		level_start.coop_flown = null
		_idle(wiring, 3.0)
		var tested: bool = wiring.where.flight_test.running()
		wiring.menu.free()
		if faded <= 0.0:
			return "%s did not start its fade in solo (test setup)" % kind
		if not restarts.is_empty() or tested or level_start.source != "the team's":
			return "%s flew over the co-op level: %s, flight test %s" % [kind, restarts, tested]
		if alpha != 0.0:
			return "%s left the view at %.2f dark over the co-op level" % [kind, alpha]
	return ""


func test_each_row_leaves_a_hosted_game_as_it_was() -> String:
	var host: CoopBasePilot = CoopBasePilot.new(RUN_SEED, [TEAM_SEED])
	var joiner: CoopBasePilot = CoopBasePilot.new(JOINER_SEED)
	var both: Array[CoopBasePilot] = [host, joiner]
	var problem: String = _launch(host, joiner)
	for pilot: CoopBasePilot in both:
		for kind: String in FLY_AGAIN:
			if problem == "":
				problem = _press(pilot, both, kind)
				if problem != "":
					problem = "%s, %s: %s" % ["host" if pilot == host else "joiner", kind, problem]
	host.stop()
	joiner.stop()
	return problem


## Opens `pilot`'s menu, tries to reach `kind`'s row with the stick and A, then
## hands its choice over as the test checklist does, and flies past the fade.
## What of the game changed, or "".
static func _press(pilot: CoopBasePilot, both: Array[CoopBasePilot], kind: String) -> String:
	var flight: CoopFlight = pilot.flight()
	var session: LocalSession = pilot.session
	var source: String = pilot.level_start.source
	var checks: Array[int] = []
	for each: CoopBasePilot in both:
		checks.append(each.flight().coop.client.hash_checks)
	var wiring: DevMenuWiring = _wired(pilot.level_start, func() -> void:
		pilot.session = pilot.level_start.fresh_session(pilot.world, ShipInputSource.new(), pilot.session))
	_tap(wiring, 1.0)
	var opened: bool = wiring.is_open()
	var at: float = DevMenuWalk.select_wired(wiring, kind, 1.5)
	var reached: bool = wiring.menu.model.kind() == kind
	if reached:
		at = DevMenuWalk.press_wired(wiring, DevMenuModel.CONFIRM, at)
	wiring.apply(FLY_AGAIN[kind])
	_idle(wiring, at)
	var tested: bool = wiring.where.flight_test.running()
	wiring.menu.free()
	if not opened or reached or tested:
		return "menu open %s, row reached %s, flight test %s" % [opened, reached, tested]
	if pilot.flight() != flight or pilot.session != session or pilot.level_start.source != source:
		return "the pilot no longer flies the team's level"
	var on: bool = _until(both, func() -> bool:
		for index: int in both.size():
			if both[index].flight().coop.client.hash_checks < checks[index] + 2:
				return false
		return true)
	for each: CoopBasePilot in both:
		if each.flight().ended_early(Time.get_ticks_msec()) or not each.flight().coop.client.desyncs.is_empty():
			return "a pilot's game ended or went out of step: \"%s\"" % each.flight().end_reason
	return "" if on and both[0].flight().coop.others.dropped() == [false] else "the team did not fly on together"


## Both launch from their bases and fly until the host has heard the joiner's head.
static func _launch(host: CoopBasePilot, joiner: CoopBasePilot) -> String:
	var both: Array[CoopBasePilot] = [host, joiner]
	if host.hub.coop.press(CoopStationRows.HOST) != "":
		return "the lobby did not open"
	joiner.hub.coop.press("%s127.0.0.1:%d" % [CoopStationRows.JOIN_LAN, host.hub.coop.lobby_host.port])
	if not _until(both, func() -> bool: return joiner.hub.coop.screen() == CoopStationRows.LOBBY):
		return "the joiner never got in"
	for pilot: CoopBasePilot in both:
		pilot.hub.coop.press(CoopStationRows.READY)
	if not _until(both, func() -> bool: return host.hub.coop.lobby.launch_problem() == ""):
		return "the team was never ready"
	host.hub.coop.press(CoopStationRows.LAUNCH)
	var flown: bool = _until(both, func() -> bool:
		for pilot: CoopBasePilot in both:
			if pilot.flight() == null:
				return false
			pilot.flight().coop.client.heads.source = _ahead
			if pilot.flight().agreed_sim().tick < FLOWN_TICKS:
				return false
			pilot.flight().ended_early(Time.get_ticks_msec())  # The scene asks each frame, which starts the host watch.
		return host.flight().coop.others.dropped() == [false])
	return "" if flown else "the team never flew"


static func _until(pilots: Array[CoopBasePilot], done: Callable) -> bool:
	for tries: int in TRIES:
		if done.call():
			return true
		for pilot: CoopBasePilot in pilots:
			pilot.step()
		OS.delay_msec(1)
	return false


static func _ahead() -> Vector3:
	return Vector3.FORWARD


static func _host() -> CoopFlight:
	var flight: CoopFlight = CoopFlight.hosting(null, [])
	flight.start_run(RUN_SEED)
	return flight


## The shipped menu over `level_start`, with a first-launch flight test already done.
static func _wired(level_start: LevelStart, restart: Callable) -> DevMenuWiring:
	var file: FileAccess = FileAccess.open(FLIGHT_TEST_FILE, FileAccess.WRITE)
	file.store_string("{\"preset\": 3, \"flight_test_done\": true}")
	file.close()
	var comfort: ComfortWiring = ComfortWiring.new(LatestInputSource.new(), ThumbstickMapping.new())
	var flight_test: FlightTestWiring = FlightTestWiring.new()
	flight_test.choice_path = FLIGHT_TEST_FILE
	flight_test.begin(FlightTestWiring.Start.TUNNEL, comfort, comfort.set_preset)
	DirAccess.remove_absolute(FLIGHT_TEST_FILE)
	var wiring: DevMenuWiring = DevMenuWiring.new(null, ThumbstickMapping.new(), comfort)
	wiring.attach(null, null, level_start, restart, flight_test, null, DevMenu.new(DevMenuSpec.load_file(), []))
	return wiring


## The kinds a menu opened at `at` offers; closes it again.
static func _shown(wiring: DevMenuWiring, at: float) -> Array[String]:
	_tap(wiring, at)
	var model: DevMenuModel = wiring.menu.model
	var kinds: Array[String] = []
	for index: int in model.spec.entries.size():
		if wiring.is_open() and model.is_shown(index):
			kinds.append(str(model.spec.entries[index]["kind"]))
	_tap(wiring, at + 0.5)
	return kinds


static func _tap(wiring: DevMenuWiring, at: float) -> void:
	var values: Dictionary = ControllerSampler.idle_values()
	values["buttons"] = {ControllerSampler.MENU_BUTTON: true}
	wiring.read(values, at)
	wiring.read(ControllerSampler.idle_values(), at + 0.2)


## Idle frames from `from` until any fade is long over.
static func _idle(wiring: DevMenuWiring, from: float) -> void:
	var now: float = from
	while now < from + DevMenuWiring.FADE_SECONDS * 3.0:
		wiring.read(ControllerSampler.idle_values(), now)
		now += FRAME
