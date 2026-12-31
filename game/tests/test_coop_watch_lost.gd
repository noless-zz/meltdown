extends RefCounted

## A co-op pilot whose ship is lost watches the teammate too (#3198, COOP-3, COOP-4,
## CMF-3, CMF-8), over 127.0.0.1 (`CoopLostPilotFlight`): with a pod, whose tow puts
## them back in their ship at once, and without one, until the team's escape screen
## takes over in the same dark. Once as the host and once as the joiner.

const MOST_FRAMES: int = 6000
const A: Dictionary = {"buttons": {"right_button_lower": true}}


func test_a_lost_host_watches_with_a_pod_and_without() -> String:
	return _fly(0)


func test_a_lost_joiner_watches_with_a_pod_and_without() -> String:
	return _fly(1)


func _fly(lost: int) -> String:
	var flight: CoopLostPilotFlight = CoopLostPilotFlight.new()
	var problem: String = flight.start(lost)
	if problem == "":
		var seat: CoopWatchSeat = CoopWatchSeat.new(flight.sessions[lost], flight.screens[lost])
		problem = _with_a_pod(flight, seat)
		if problem == "":
			problem = seat.view_problem()  # The tow is a way out of the room too (#3256).
		if problem == "":
			problem = _without_one(flight, seat)
		if problem == "":
			problem = seat.wrong_view
		seat.free_nodes()
	flight.stop()
	return problem


static func _frame(flight: CoopLostPilotFlight, seat: CoopWatchSeat, values: Dictionary = {}) -> void:
	flight.frame()
	seat.frame(values, true)
	OS.delay_usec(300)


static func _until(flight: CoopLostPilotFlight, seat: CoopWatchSeat, done: Callable) -> bool:
	for waited: int in MOST_FRAMES:
		if done.call():
			return true
		_frame(flight, seat)
	return done.call()


## A press brings the room at once; the tow ends it on the frame the ship is back.
static func _with_a_pod(flight: CoopLostPilotFlight, seat: CoopWatchSeat) -> String:
	var wiring: DestroyedWiring = seat.destroyed
	if not _until(flight, seat, func() -> bool: return wiring.screen.prompt_visible()):
		return "the pilot was never lost"
	if wiring.screen.prompt_text() != DestroyedScreen.WAIT_TEXT:
		return "the lost pilot first read \"%s\"" % wiring.screen.prompt_text()
	_frame(flight, seat, A)
	if not _until(flight, seat, func() -> bool: return seat.watch.fade.room > 0.0 or not wiring.sequence.line_shown()) \
			or seat.sees() != "room" or wiring.screen.visible:
		return "with a pod the pilot saw %s, their words up: %s" % [seat.sees(), wiring.screen.visible]
	if seat.watch.watched != 1 - flight.lost:
		return "ship %d is watched" % seat.watch.watched
	if not _until(flight, seat, func() -> bool: return not flight.agreed(flight.lost).ships[flight.lost].is_destroyed()):
		return "the pod was never towed home"
	if seat.watch.room.visible or seat.watch.fade.up() or seat.watch.picture.is_watching():
		return "the ship is back and the room still there"
	return "" if wiring.sequence.state == DestroyedSequence.State.RESTARTED else "the view does not fade back in"


## The second loss starts with the words again, and the room comes by itself.
static func _without_one(flight: CoopLostPilotFlight, seat: CoopWatchSeat) -> String:
	var wiring: DestroyedWiring = seat.destroyed
	if not _until(flight, seat, func() -> bool: return wiring.screen.prompt_visible()):
		return "the pilot was not lost again"
	var words: String = wiring.screen.prompt_text()
	var read: float = 0.0
	while not seat.watch.fade.up() and read < 20.0:
		if seat.watch.room.visible or not wiring.screen.visible:
			return "%.1f s after the loss the words are gone" % read
		_frame(flight, seat)
		read += ShipState.TICK_DT
	if words != DestroyedScreen.TEAM_TEXT or absf(read - float(seat.watch.rules["after_seconds"])) > 0.2:
		return "\"%s\" stood for %.1f s" % [words, read]
	if not _until(flight, seat, func() -> bool: return seat.watch.fade.room > 0.0):
		return "without a pod the room never came"
	for waited: int in MOST_FRAMES:
		if wiring.escape.sequence.line_shown() and not seat.watch.fade.up():
			break
		_frame(flight, seat)
		if seat.alpha < 1.0:
			return "the view cleared to %.2f before the escape screen" % seat.alpha
	return "" if wiring.escape.screen.visible and not seat.watch.room.visible else "the escape screen never came"
