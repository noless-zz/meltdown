extends RefCounted

## Co-op flows for #2699 (MP-1, MP-8): opening the menu mid-game or loading
## the next level must not disconnect anyone. A host and a joiner run over
## 127.0.0.1 through two Co-op stations (`AcceptanceCoopRunPair`), each flying
## through its own `LocalSession`. The scene's clock is simulated, 16 ms a
## frame, so a menu held for seconds takes a fraction of that here.

const RUN_SEED: int = 2699
const FRAME_MSEC: int = 16
## Frames the menu stays open: nearly seven seconds, past the silence after
## which a joiner gives its host up (`HostSilence`, #2930).
const MENU_FRAMES: int = 420
## Frames of 100 simulated ms the host is quiet for: seven seconds, past it too.
const QUIET_FRAMES: int = 70
## Frames flown after the menu closes, so the agreed game catches up and
## more state hashes are compared.
const AFTER_FRAMES: int = 120
## Agreed ticks the game must move on while one player's menu is open.
const MOST_STALL: int = 40
## When the host goes quiet in `_quiet_host_flow`: in flight; after the agreed
## level ended but before the joiner pressed on; after the joiner pressed on.
const IN_FLIGHT: int = 0
const LEVEL_ENDED: int = 1
const ESCAPE_PRESSED: int = 2
const FORWARD_Q: Vector3i = Vector3i(0, 0, -1000)


func test_the_host_opening_its_menu_keeps_the_joiner_in_the_game() -> String:
	return _menu_flow(true)


func test_a_joiner_opening_its_menu_keeps_the_game_going() -> String:
	return _menu_flow(false)


func test_a_quiet_host_after_the_level_ends_is_not_lost() -> String:
	return _quiet_host_flow(ESCAPE_PRESSED)


func test_a_quiet_host_is_not_lost_by_a_joiner_still_on_the_escape_screen() -> String:
	return _quiet_host_flow(LEVEL_ENDED)


func test_a_quiet_host_in_flight_is_still_lost() -> String:
	return _quiet_host_flow(IN_FLIGHT)


func test_after_a_quiet_load_both_fly_level_two_in_sync() -> String:
	var pair: AcceptanceCoopRunPair = AcceptanceCoopRunPair.new()
	var problem: String = pair.start(RUN_SEED)
	if problem == "":
		problem = _load_and_fly_on(pair)
	pair.stop()
	return problem


func test_a_coop_ship_with_the_menu_open_keeps_its_vignette() -> String:
	var pair: AcceptanceCoopRunPair = AcceptanceCoopRunPair.new()
	var host_pilot: FlowInput = FlowInput.new()
	pair.host_input = host_pilot
	var problem: String = pair.start(RUN_SEED)
	if problem == "":
		problem = _vignette_with_menu(pair, host_pilot)
	pair.stop()
	return problem


## One side opens its menu for MENU_FRAMES and closes it. Neither may drop,
## the agreed game must move on meanwhile, and the hashes must still match.
func _menu_flow(host_menu: bool) -> String:
	var pair: AcceptanceCoopRunPair = AcceptanceCoopRunPair.new()
	var problem: String = pair.start(RUN_SEED)
	if problem == "":
		problem = _menu(pair, host_menu)
	pair.stop()
	return problem


func _menu(pair: AcceptanceCoopRunPair, host_menu: bool) -> String:
	var who: String = "host" if host_menu else "joiner"
	var menu_session: LocalSession = pair.host_session if host_menu else pair.bot_session
	var clock: Array[int] = [0]
	_frames(pair, clock, 10)
	pair.bot.ended_early(clock[0])  # Starts the joiner's watch on its host.
	var hashes_before: int = pair.bot.coop.client.hash_checks
	var agreed_before: int = pair.host.coop.client.sim.tick
	DevMenuPause.hold(menu_session, true)
	var why: String = _frames(pair, clock, MENU_FRAMES)
	if why != "":
		return "with the %s's menu open: %s" % [who, why]
	var moved: int = pair.host.coop.client.sim.tick - agreed_before
	if moved < MENU_FRAMES - MOST_STALL:
		return "with the %s's menu open the shared game moved %d ticks in %d frames" % [who, moved,
			MENU_FRAMES]
	DevMenuPause.hold(menu_session, false)
	why = _frames(pair, clock, AFTER_FRAMES)
	if why != "":
		return "after the %s's menu closed: %s" % [who, why]
	var client: NetClient = pair.bot.coop.client
	if not client.desyncs.is_empty():
		return "%d state hashes differed from the host's, first %s" % [client.desyncs.size(),
			client.desyncs[0]]
	if client.hash_checks <= hashes_before:
		return "no state hash was compared after the %s's menu" % who
	return ""


## Advances both sessions `count` frames on the simulated clock; "" or why the
## joiner's game ended or either connection dropped.
func _frames(pair: AcceptanceCoopRunPair, clock: Array[int], count: int) -> String:
	for frame: int in count:
		pair.host_session.advance(ShipState.TICK_DT)
		pair.bot_session.advance(ShipState.TICK_DT)
		clock[0] += FRAME_MSEC
		if pair.bot.ended_early(clock[0]):
			return "the joiner's level ended: %s" % pair.bot.end_reason
		if pair.bot.coop.client.disconnected:
			return "the joiner's connection dropped"
		OS.delay_msec(1)
	return ""


## The host stops answering for seven simulated seconds, as a headset building
## the next level does. After the agreed level has ended (`when` is
## LEVEL_ENDED or ESCAPE_PRESSED) that is a move on, not a lost host; in
## flight it is still a frozen host.
func _quiet_host_flow(when: int) -> String:
	var pair: AcceptanceCoopRunPair = AcceptanceCoopRunPair.new()
	var problem: String = pair.start(RUN_SEED)
	if problem == "":
		problem = _quiet_host(pair, when)
	pair.stop()
	return problem


func _quiet_host(pair: AcceptanceCoopRunPair, when: int) -> String:
	var clock: Array[int] = [0]
	_frames(pair, clock, 10)
	pair.bot.ended_early(clock[0])
	if when == ESCAPE_PRESSED and pair.bot.coop_run.escape_for_choice({}).is_empty():
		return "the joiner's level end offered no shafts"
	if when == LEVEL_ENDED:
		# The agreed game says every ship is out; this pilot has not pressed on.
		for ship: ShipState in pair.bot.coop.client.sim.ships:
			ship.escaped = true
	var ended: bool = _quiet(pair, clock, QUIET_FRAMES)
	if when != IN_FLIGHT and ended:
		return "the joiner took a host that went quiet after the level's end for lost: %s" % \
			pair.bot.end_reason
	if when == IN_FLIGHT and not ended:
		return "a host quiet for seven seconds in flight was not taken for lost"
	return ""


## Only the joiner runs, `frames` frames of 100 simulated ms; true when its
## level ended early meanwhile.
func _quiet(pair: AcceptanceCoopRunPair, clock: Array[int], frames: int) -> bool:
	for frame: int in frames:
		pair.bot_session.advance(ShipState.TICK_DT)
		clock[0] += 100
		if pair.bot.ended_early(clock[0]):
			return true
	return false


## Both press on from the escape screen, the host goes quiet seven simulated
## seconds as it would while it chooses and loads, then chooses; both fly
## level 2 and their state hashes are compared there with none differing.
func _load_and_fly_on(pair: AcceptanceCoopRunPair) -> String:
	var clock: Array[int] = [0]
	_frames(pair, clock, 10)
	pair.bot.ended_early(clock[0])
	var offered: Array[String] = pair.host.coop_run.escape_for_choice({})
	if offered.is_empty() or pair.bot.coop_run.escape_for_choice({}) != offered:
		return "host and joiner were not offered the same shafts"
	if _quiet(pair, clock, QUIET_FRAMES):
		return "the joiner lost the host while it chose and loaded: %s" % pair.bot.end_reason
	if not pair.host.coop_run.choose(offered[0]):
		return "the host's pick was refused"
	var problem: String = pair.move_on()
	if problem != "":
		return problem
	var why: String = _frames(pair, clock, AFTER_FRAMES)
	if why != "":
		return "on level 2: %s" % why
	if pair.bot.level_index != 1 or pair.host.level_index != 1:
		return "the host flies level %d and the joiner level %d" % [pair.host.level_index + 1,
			pair.bot.level_index + 1]
	var client: NetClient = pair.bot.coop.client
	if client.hash_checks == 0:
		return "no state hash was compared on level 2"
	if not client.desyncs.is_empty():
		return "%d state hashes differed on level 2, first %s" % [client.desyncs.size(), client.desyncs[0]]
	return ""


## The host flies ahead at full thrust, then opens its menu: its ship goes on
## moving, so its vignette on preset 1 must stay up, as it would with no menu.
func _vignette_with_menu(pair: AcceptanceCoopRunPair, host_pilot: FlowInput) -> String:
	var clock: Array[int] = [0]
	host_pilot.input = ShipInput.new(FORWARD_Q)
	_frames(pair, clock, 60)
	var preset: ComfortPreset = ComfortPresetFiles.load_number(1)
	var wiring: VignetteWiring = VignetteWiring.new()
	DevMenuPause.hold(pair.host_session, true)
	if not pair.host_session.paused or pair.host_session.holds_still():
		return "with the menu open the co-op session is paused %s and holds still %s" % [
			pair.host_session.paused, pair.host_session.holds_still()]
	for frame: int in 30:
		_frames(pair, clock, 1)
		wiring.advance_session(preset, pair.host_session, false, float(FRAME_MSEC) / 1000.0)
	var speed: float = pair.host_session.current_ship().velocity.length()
	if speed <= 1.0:
		return "the host's ship stood still with its menu open (%.1f m/s)" % speed
	if wiring.row_target <= 0.0:
		return "with the menu open at %.1f m/s the vignette's target is %.2f" % [speed, wiring.row_target]
	return ""
