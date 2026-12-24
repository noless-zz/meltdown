extends RefCounted

## Gate G5's soak session steps at the game's rate at its own 150 ms and 2% loss
## (#2960, MP-6): its four full clients fly ahead of the agreed sim, so a tick no
## longer costs a round trip. `test_m5_suite.gd` has the suite's step.
##
## The clock is counted, not read, so the rate does not depend on how fast the
## machine runs the test.

const Check := preload("res://acceptance/checks/coop_host_check.gd")
const FRAME_MSEC: int = 14
const SECONDS: int = 15
const CONNECT_FRAMES: int = 2000


func test_the_soak_steps_at_the_games_rate_within_its_limits() -> String:
	var found: Dictionary = Check.settings(Check.CHECK_SOAK)
	var session: CoopBotHost = CoopBotHost.new(int(found["latency_msec"]), float(found["loss"]), int(found["link_seed"]))
	var now: int = _connect(session)
	if now < 0:
		session.stop()
		return "the clients did not connect: %s" % session.error
	session.host.meter.reset()
	for client: NetClient in session.clients:
		client.meter.reset()
	var from: int = now
	while now - from < SECONDS * 1000 and session.error == "":
		now = _frame(session, now)
	var work: CoopHostFrames = CoopHostFrames.new()
	work.session = session
	work.error = session.error
	work.done = true
	work.measured_ticks = session.host.sim.tick
	work.measured_seconds = (now - from) / 1000.0
	work.host_bytes = session.host.meter.per_tick_bytes(work.measured_ticks)
	for client: NetClient in session.clients:
		work.client_bytes.append(client.meter.per_tick_bytes(work.measured_ticks))
	var measured: Dictionary = {}
	var outcome: Array = Check.judge_session(work, found, measured)
	var filled: int = session.host.quiet.filled
	var predicting: bool = session.clients.all(func(client: NetClient) -> bool:
		return client.prediction != null and client.prediction.predicted.tick > client.sim.tick)
	session.stop()
	print("Meltdown: m5 soak session: %s" % outcome[1])
	if outcome[0] != AcceptanceReport.RESULT_PASS:
		return outcome[1]
	if int(measured["lost_packets"]) == 0:
		return "no packet was lost, so the link was not the soak's"
	if filled > 0:
		return "the host flew %d ticks without waiting for a client's input" % filled
	return "" if predicting else "a client does not fly ahead of the agreed sim"


func test_a_slow_frame_drops_ticks_instead_of_catching_up() -> String:
	var session: CoopBotHost = CoopBotHost.new()
	var now: int = _connect(session)
	if now < 0:
		session.stop()
		return "the clients did not connect: %s" % session.error
	var before: int = session.clients[0].prediction.local_tick
	session.frame(now + 1000)
	var flown: int = session.clients[0].prediction.local_tick - before
	session.stop()
	return "" if flown == LocalSession.MAX_TICKS_PER_ADVANCE else "a frame of one second flew %d ticks" % flown


## Starts `session` and runs it until every client is in and welcomed. Returns
## the time by then, or -1.
func _connect(session: CoopBotHost) -> int:
	if session.start() != "":
		return -1
	var now: int = 0
	for frame: int in CONNECT_FRAMES:
		if session.error != "":
			return -1
		if session.connected() and session.clients.all(func(client: NetClient) -> bool: return client.own_ship >= 0):
			return now
		now = _frame(session, now)
	return -1


## One frame, with a moment for the sockets to hand on what was sent.
func _frame(session: CoopBotHost, now: int) -> int:
	session.frame(now + FRAME_MSEC)
	OS.delay_usec(200)
	return now + FRAME_MSEC
