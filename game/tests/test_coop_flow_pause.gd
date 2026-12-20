extends RefCounted

## Co-op flows for #2699 (MP-1, MP-8): opening the menu mid-game or loading
## the next level must not disconnect anyone. A host and a joiner run over
## 127.0.0.1 through two Co-op stations (`AcceptanceCoopRunPair`), each flying
## through its own `LocalSession`. The scene's clock is simulated, 16 ms a
## frame, so a menu held for seconds takes a fraction of that here.

const RUN_SEED: int = 2699
const FRAME_MSEC: int = 16
## Frames the menu stays open: about four seconds, well past the host
## watch's SILENCE_MSEC.
const MENU_FRAMES: int = 240
## Frames flown after the menu closes, so the agreed game catches up and
## more state hashes are compared.
const AFTER_FRAMES: int = 120
## Agreed ticks the game must move on while one player's menu is open.
const MOST_STALL: int = 40


func test_the_host_opening_its_menu_keeps_the_joiner_in_the_game() -> String:
	return _menu_flow(true)


func test_a_joiner_opening_its_menu_keeps_the_game_going() -> String:
	return _menu_flow(false)


func test_a_quiet_host_after_the_level_ends_is_not_lost() -> String:
	return _quiet_host_flow(true)


func test_a_quiet_host_in_flight_is_still_lost() -> String:
	return _quiet_host_flow(false)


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


## The host stops answering for five simulated seconds, as a headset building
## the next level does. After the joiner's level has ended (`after_escape`)
## that is a move on, not a lost host; in flight it is still a frozen host.
func _quiet_host_flow(after_escape: bool) -> String:
	var pair: AcceptanceCoopRunPair = AcceptanceCoopRunPair.new()
	var problem: String = pair.start(RUN_SEED)
	if problem == "":
		problem = _quiet_host(pair, after_escape)
	pair.stop()
	return problem


func _quiet_host(pair: AcceptanceCoopRunPair, after_escape: bool) -> String:
	var clock: Array[int] = [0]
	_frames(pair, clock, 10)
	pair.bot.ended_early(clock[0])
	if after_escape and pair.bot.coop_run.escape_for_choice({}).is_empty():
		return "the joiner's level end offered no shafts"
	for frame: int in 50:
		pair.bot_session.advance(ShipState.TICK_DT)
		clock[0] += 100
		if pair.bot.ended_early(clock[0]):
			break
	var ended: bool = pair.bot.end_reason != ""
	if after_escape and ended:
		return "the joiner took a host that went quiet after the level's end for lost: %s" % \
			pair.bot.end_reason
	if not after_escape and not ended:
		return "a host quiet for five seconds in flight was not taken for lost"
	return ""
