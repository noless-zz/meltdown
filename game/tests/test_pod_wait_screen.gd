extends RefCounted

## A lost co-op pilot whose escape pod waits for a tow (#2392, COOP-3): the
## restart is held back and the screen says so, and when the tow restores the
## ship the view fades back in with no restart asked for (CMF-8).
## A pilot with no pod waits for the team to end the level instead (#2998, COOP-4).

const DT: float = 1.0 / 60.0


static func _sequence() -> DestroyedSequence:
	return DestroyedSequence.new({"fade_seconds": 1.0, "hold_seconds": 3.0})


static func _run(sequence: DestroyedSequence, seconds: float, hull: float, waiting: bool,
		held: bool = false) -> int:
	var restarts: int = 0
	for frame: int in int(seconds / DT):
		if sequence.update(hull, DT, held and frame % 2 == 0, waiting):
			restarts += 1
	return restarts


func test_a_waiting_pilot_cannot_restart_and_sees_the_wait_line() -> String:
	var sequence: DestroyedSequence = _sequence()
	_run(sequence, 0.1, 1.0, false)
	var restarts: int = _run(sequence, 6.0, 0.0, true, true)
	if restarts != 0:
		return "a pilot whose pod waits for a tow restarted %d times" % restarts
	if sequence.prompt_shown() or not sequence.wait_shown() or not sequence.line_shown():
		return "while waiting the line should show with the wait text and no prompt"
	if sequence.fade_alpha() < 1.0:
		return "the view did not stay dark while waiting"
	# No teammate left to tow: the restart comes back.
	restarts = _run(sequence, 4.0, 0.0, false, true)
	if restarts != 1 or sequence.wait_shown():
		return "with no tow possible the restart should come back, got %d restarts" % restarts
	return ""


func test_a_restored_ship_fades_back_in_without_a_restart() -> String:
	var sequence: DestroyedSequence = _sequence()
	_run(sequence, 0.1, 1.0, false)
	_run(sequence, 2.0, 0.0, true)
	if sequence.update(0.5, DT, false, false):
		return "the restore asked for a restart"
	if sequence.state != DestroyedSequence.State.RESTARTED or sequence.line_shown():
		return "the restore left state %s with the line up" % DestroyedSequence.State.keys()[sequence.state]
	var before: float = sequence.fade_alpha()
	_run(sequence, 0.5, 0.5, false)
	if sequence.fade_alpha() >= before:
		return "the view did not fade back in after the restore"
	_run(sequence, 1.0, 0.5, false)
	return "" if sequence.state == DestroyedSequence.State.ALIVE else "the sequence never came back to ALIVE"


func test_solo_play_is_unchanged() -> String:
	var sequence: DestroyedSequence = _sequence()
	_run(sequence, 0.1, 1.0, false)
	var restarts: int = _run(sequence, 5.0, 0.0, false, true)
	if restarts != 1 or sequence.wait_shown():
		return "a solo loss should offer the restart once, got %d" % restarts
	return ""


func test_pod_wait_reads_the_sim() -> String:
	var sim: Sim = Sim.new(2392, 2)
	if PodWait.waiting(sim, 1):
		return "waiting without pod rules"
	EscapePods.install(sim, EscapePodRules.parse_json(FileAccess.get_file_as_string("res://data/coop/pod.json")),
		Vector3.ZERO)
	sim.set_start_pose(1, Vector3(40.0, 0.0, 0.0), Basis.IDENTITY)
	if PodWait.waiting(sim, 1):
		return "waiting before any loss"
	var live: Array[bool] = ExitRule.live_ships(sim)
	sim.ships[1].hull = 0.0
	EscapePods.step(sim, live)
	if not PodWait.waiting(sim, 1):
		return "ship 1's pod floats and ship 0 can tow it, but no wait"
	if PodWait.waiting(sim, 0):
		return "ship 0 has no pod but was said to wait"
	sim.ships[0].hull = 0.0
	return "" if not PodWait.waiting(sim, 1) else "still waiting with no teammate left to tow"


func test_the_screen_shows_the_wait_text_in_place_of_the_prompt() -> String:
	var screen: DestroyedScreen = DestroyedScreen.new()
	screen.show_state(true, false, true, "", "", [], true)
	var problem: String = ""
	if not screen.prompt_visible() or screen.prompt_text() != DestroyedScreen.WAIT_TEXT:
		problem = "the wait text did not show: '%s'" % screen.prompt_text()
	screen.show_state(true, false, true)
	if problem == "" and screen.prompt_visible():
		problem = "the prompt showed with neither the restart nor the wait"
	screen.free()
	return problem


func test_a_pilot_without_a_pod_waits_until_the_level_ends() -> String:
	var session: LocalSession = _session_of(3)
	session.sim.ships[0].hull = 0.0
	var wiring: DestroyedWiring = _wiring()
	var problem: String = ""
	if _press_through(wiring, session, 6.0) or wiring.sequence.prompt_shown():
		problem = "a pilot with no pod was offered the way out while two teammates fly"
	elif wiring.screen.prompt_text() != DestroyedScreen.TEAM_TEXT:
		problem = "a pilot with no pod reads '%s'" % wiring.screen.prompt_text()
	session.sim.ships[1].hull = 0.0
	if problem == "" and _press_through(wiring, session, 1.0):
		problem = "the way out opened with a teammate still flying"
	session.sim.ships[2].hull = 0.0
	if problem == "" and not _press_through(wiring, session, 1.0):
		problem = "with every ship lost the press led nowhere"
	_free_screens(wiring)
	return problem


func test_the_teams_escape_takes_over_from_the_lost_screen_in_the_dark() -> String:
	var session: LocalSession = _session_of(2)
	session.sim.ships[0].hull = 0.0
	var wiring: DestroyedWiring = _wiring()
	_press_through(wiring, session, 0.5)
	var before: float = wiring.fade_alpha()
	session.sim.ships[1].escaped = true
	_press_through(wiring, session, 2.0 * DT)
	var problem: String = ""
	if wiring.screen.line_visible() or not wiring.escape.screen.visible:
		problem = "the escape screen did not take the lost screen's place"
	elif wiring.fade_alpha() < before or before <= 0.0:
		problem = "the change of screens let the view clear from %.2f to %.2f" % [before, wiring.fade_alpha()]
	elif _press_through(wiring, session, 2.5):
		problem = "a press before the escape screen's hold led on"
	elif wiring.fade_dropped or wiring.fade_alpha() < 1.0:
		problem = "the view cleared under the escape screen"
	elif not _press_through(wiring, session, 1.0):
		problem = "the escape screen's press led nowhere"
	_free_screens(wiring)
	return problem


## `count` ships in open space, flown by nobody.
static func _session_of(count: int) -> LocalSession:
	var session: LocalSession = LocalSession.new(2998)
	var others: Array[ShipInputSource] = []
	for other: int in count - 1:
		others.append(ShipInputSource.new())
	session.fly_ships(Replay.new(2998, count), others)
	return session


static func _wiring() -> DestroyedWiring:
	var wiring: DestroyedWiring = DestroyedWiring.new()
	wiring.screen = DestroyedScreen.new(wiring.escape.lists)
	wiring.escape.screen = EscapeScreen.new(wiring.escape.look, wiring.escape.lists)
	return wiring


## Runs `seconds` of frames with the restart button down on every other one;
## true, at once, when a frame asked for the way out.
static func _press_through(wiring: DestroyedWiring, session: LocalSession, seconds: float) -> bool:
	var recentre: HeadRecentre = HeadRecentre.new()
	for frame: int in roundi(seconds / DT):
		session.advance(DT)
		wiring.read_buttons({DestroyedWiring.KEYBOARD_BUTTON: frame % 2 == 1})
		if wiring.update(session, DT, recentre, false):
			return true
	return false


static func _free_screens(wiring: DestroyedWiring) -> void:
	wiring.screen.free()
	wiring.escape.screen.free()
