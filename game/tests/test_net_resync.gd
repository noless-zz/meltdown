extends RefCounted

## A client whose agreed game differs from the host's takes the host's state
## again (#2931, MP-2, MP-8): a host and two clients in a session that keeps its
## own time (`net_quiet_session.gd`), the second client's agreed sim changed by
## hand. `test_coop_flow_resync.gd` does it with two headsets' sessions.

const SHIP: String = "res://data/ships/default_ship.json"
const QuietSession := preload("res://tests/net_quiet_session.gd")
const SEED: int = QuietSession.SEED
## Longest the shared game may stand still while a state is taken, steps.
const MOST_STALL_STEPS: int = 3
const WAIT_MSEC: int = 5000


## Full thrust, a turn that changes with the tick, and fire: an input sampled
## twice for different ticks is never the same.
class ChangingPilot:
	extends ShipInputSource
	var sampled: int = 0

	func next_input(_tick: int) -> ShipInput:
		sampled += 1
		return ShipInput.new(Vector3i(0, 0, -ShipInput.SCALE), Vector3i(0, sampled % 400, 0), false, false, true)


## Keeps what the game logs about co-op while it is registered with `OS.add_logger`.
class PrintedLines:
	extends Logger
	var lines: Array[String] = []

	func _log_message(message: String, _error: bool) -> void:
		if message.begins_with(NetResync.LOG_PREFIX):
			lines.append(message.strip_edges())


func _sim() -> Sim:
	var sim: Sim = Sim.new(SEED, 2)
	sim.equip(LocalSession.load_tuning(SHIP).loadout)
	for ship: int in 2:
		sim.set_start_pose(ship, Vector3(40.0 * ship, 0.0, 0.0), Basis.IDENTITY)
	return sim


## A session at tick 90 or later, `latency_msec` each way; its host's error says why it is not.
func _start(predict: bool, latency_msec: int) -> QuietSession:
	var session: QuietSession = QuietSession.new()
	session.host = NetHost.new(_sim(), "resync")
	if session.host.start() != OK:
		return session
	if not predict:
		session.host.link = session.link_by_step()
	for ship: int in 2:
		var client: NetClient = NetClient.new(_sim(), ChangingPilot.new(), "resync")
		if predict:
			client.enable_prediction()
		else:
			client.link = session.link_by_step()
		client.connect_to(session.host.port)
		session.clients.append(client)
		session.run_until(func() -> bool: return client.own_ship == ship)
	if latency_msec > 0:
		session.condition(latency_msec, 0.0)
	if not session.run_until(func() -> bool: return session.host.sim.tick >= 90):
		session.host.error = "the game did not start"
	return session


func test_a_client_out_of_step_asks_once_and_is_in_step_from_then_on() -> String:
	for case: Array in [[true, 0], [true, 75], [false, 0]]:
		var session: QuietSession = _start(case[0], case[1])
		var problem: String = session.problems()
		if problem.is_empty():
			problem = _resync(session)
		session.stop()
		if not problem.is_empty():
			return "%s, %d ms: %s" % ["predicting" if case[0] else "lockstep", case[1], problem]
	return ""


func _resync(session: QuietSession) -> String:
	var player: NetClient = session.clients[1]
	for count: int in 30:
		session.step()
	session.watch_stalls()
	player.sim.ships[0].hull -= 5.0
	if not session.run_until(func() -> bool: return player.resync.answers == 1):
		return "asked %d times and never got the host's state; desyncs %s" % [player.resync.asked, player.desyncs]
	var found: int = player.desyncs.size()
	var matched: int = player.hash_checks
	for count: int in 600:
		session.step()
	if found == 0 or player.desyncs.size() != found or player.resync.asked != 1:
		return "asked %d times; %d differences by the answer and %d after it" % [
				player.resync.asked, found, player.desyncs.size() - found]
	if player.hash_checks < matched + 9:
		return "only %d hashes matched in 600 ticks after the answer" % (player.hash_checks - matched)
	if player.rejoined_at != -1:
		return "the answer was taken for a rejoin"
	if not session.clients[0].desyncs.is_empty() or session.clients[0].resync.asked != 0:
		return "the other client was drawn in: %s" % [session.clients[0].desyncs]
	if not player.error.is_empty() or not session.host.error.is_empty():
		return "errors: '%s' '%s'" % [player.error, session.host.error]
	if session.longest_stall_msec > MOST_STALL_STEPS * QuietSession.STEP_MSEC:
		return "the shared game stood still for %d ms" % session.longest_stall_msec
	return ""


## The inputs sent before the state came are the ones the host applies, so the
## ship flown ahead must fly them again, not others: then no later answer moves it.
func test_the_prediction_flies_what_it_already_sent_from_the_new_state() -> String:
	var session: QuietSession = _start(true, 75)
	var player: NetClient = session.clients[1]
	var problem: String = session.problems()
	player.sim.ships[1].position += Vector3(2.0, 0.0, 0.0)
	if problem.is_empty() and not session.run_until(func() -> bool: return player.resync.answers == 1):
		problem = "the host's state never came"
	if problem.is_empty():
		var ahead: int = player.prediction.local_tick - player.sim.tick
		var before: int = player.prediction.corrections
		for count: int in 60:
			session.step()
		if ahead < 5:
			problem = "the prediction is %d ticks ahead of the state at 150 ms there and back" % ahead
		elif player.prediction.corrections != before:
			problem = "%d corrections after the state was taken" % (player.prediction.corrections - before)
	session.stop()
	return problem


## In a session the next tick always comes with the state and hides this.
func test_the_state_alone_restarts_the_prediction() -> String:
	var client: NetClient = NetClient.new(_sim())
	client.enable_prediction().own_ship = 1
	client.own_ship = 1
	for tick: int in 8:
		client.prediction.apply_own(ShipInput.new(Vector3i(0, 0, -ShipInput.SCALE)))
	var host: Sim = _sim()
	for tick: int in 5:
		host.step([ShipInput.new(), ShipInput.new()] as Array[ShipInput])
	host.ships[0].hull = 42.0
	client.resync.awaiting = true
	NetClientInbox.receive(client, NetSessionMessages.encode_state(5, SimWire.encode(host)))
	var predicted: Sim = client.prediction.predicted
	if not client.error.is_empty() or predicted.ships[0].hull != 42.0:
		return "the prediction shows hull %.1f, error '%s'" % [predicted.ships[0].hull, client.error]
	if predicted.tick != 8 or client.prediction.local_tick != 8:
		return "the prediction is at tick %d, sampling %d" % [predicted.tick, client.prediction.local_tick]
	# Three ticks of thrust from the host's ship at rest, not eight.
	for tick: int in 3:
		host.step([ShipInput.new(), ShipInput.new(Vector3i(0, 0, -ShipInput.SCALE))] as Array[ShipInput])
	if not predicted.ships[1].position.is_equal_approx(host.ships[1].position):
		return "the own ship is at %s, not %s" % [predicted.ships[1].position, host.ships[1].position]
	NetClientInbox.receive(client, NetSessionMessages.encode_state(8, SimWire.encode(host)))
	return "" if client.error.contains("did not ask for") else "a second state was taken"


func test_a_difference_that_comes_back_is_asked_about_once_in_five_seconds() -> String:
	var session: QuietSession = _start(true, 0)
	var player: NetClient = session.clients[1]
	var problem: String = session.problems()
	var asked_at: Array[int] = []
	for count: int in 1000:
		player.sim.ships[0].hull = 1.0 + count % 7
		session.step()
		if player.resync.asked > asked_at.size():
			asked_at.append(session.now_msec)
	if problem.is_empty() and (asked_at.size() < 2 or player.resync.asked != asked_at.size()):
		problem = "asked at %s in 1000 ticks" % [asked_at]
	for index: int in range(1, asked_at.size()):
		# A step is a whole number of msec, a third short of a 60 Hz tick.
		if (asked_at[index] - asked_at[index - 1]) / QuietSession.STEP_MSEC < NetResync.QUIET_TICKS:
			problem = "asked %d ms apart" % (asked_at[index] - asked_at[index - 1])
	if problem.is_empty() and player.desyncs.size() < 10:
		problem = "only %d differences were recorded" % player.desyncs.size()
	session.stop()
	return problem


func test_an_unanswered_request_is_not_repeated_and_every_difference_counts_once() -> String:
	var resync: NetResync = NetResync.new()
	var desyncs: Array[Dictionary] = []
	if resync.should_ask(desyncs, 60, SEED):
		return "asked without a difference"
	desyncs.append({"tick": 60, "host_hash": 1, "client_hash": 2})
	if not resync.should_ask(desyncs, 60, SEED) or resync.should_ask(desyncs, 61, SEED):
		return "one difference was not asked about once"
	desyncs.append({"tick": 900, "host_hash": 1, "client_hash": 2})
	if resync.should_ask(desyncs, 900, SEED):
		return "asked again before the answer"
	resync.answered(910)
	desyncs.append({"tick": 960, "host_hash": 1, "client_hash": 2})
	if resync.should_ask(desyncs, 910 + NetResync.QUIET_TICKS - 1, SEED):
		return "asked again within 5 s of the answer"
	desyncs.append({"tick": 1210, "host_hash": 1, "client_hash": 2})
	return "" if resync.should_ask(desyncs, 910 + NetResync.QUIET_TICKS, SEED) else "never asked again"


## The level's source and the drop stream, each under its own name (#3028).
func test_the_log_line_names_the_tick_both_hashes_the_level_and_the_drops() -> String:
	var source: String = "seed:2931:depth=2:robots=1.3"
	var line: String = NetResync.line({"tick": 180, "host_hash": -12345, "client_hash": 67890}, source, 77)
	for part: String in ["tick 180", "-12345", "67890", "level " + source, "drop stream 77"]:
		if not line.contains(part):
			return "'%s' does not say %s" % [line, part]
	if NetResync.source_in(line) != source:
		return "'%s' reads back as level %s" % [line, NetResync.source_in(line)]
	if NetResync.source_in(NetResync.line({"tick": 1, "host_hash": 1, "client_hash": 2}, "", 77)) != "":
		return "a line with no source reads back as one"
	return "" if not line.contains("\n") else "the line is more than one"


## Without the line, a difference seen at home leaves no trace (#2990, #3006).
func test_each_difference_is_logged_once_also_one_that_is_not_asked_about() -> String:
	var resync: NetResync = NetResync.new()
	var desyncs: Array[Dictionary] = [{"tick": 60, "host_hash": 1, "client_hash": 2}]
	var printed: PrintedLines = PrintedLines.new()
	OS.add_logger(printed)
	resync.should_ask(desyncs, 60, SEED)
	desyncs.append({"tick": 120, "host_hash": 3, "client_hash": 4})
	resync.should_ask(desyncs, 120, SEED)
	resync.should_ask(desyncs, 121, SEED)
	OS.remove_logger(printed)
	var wanted: Array[String] = [NetResync.line(desyncs[0], "", SEED), NetResync.line(desyncs[1], "", SEED)]
	if resync.last_line != wanted[1]:
		return "the last line kept is '%s'" % resync.last_line
	return "" if printed.lines == wanted else "the log has %s, not %s" % [printed.lines, wanted]


func test_the_host_gives_no_state_to_a_peer_that_flies_no_ship() -> String:
	var session: QuietSession = _start(true, 0)
	var problem: String = session.problems()
	for greets: bool in [true, false]:
		if problem.is_empty():
			problem = _stranger(session.host, greets)
	session.stop()
	return problem


## A peer that asks for the state, after a hello or as its first packet.
func _stranger(host: NetHost, greets: bool) -> String:
	var connection: ENetConnection = ENetConnection.new()
	connection.create_host(1, NetVoice.CHANNELS)
	var peer: ENetPacketPeer = connection.connect_to_host("127.0.0.1", host.port, NetVoice.CHANNELS)
	var deadline: int = Time.get_ticks_msec() + WAIT_MSEC
	var refusals: int = host.refusals.size()
	var problem: String = "it was never disconnected"
	while Time.get_ticks_msec() < deadline:
		host.poll(0)
		var event: Array = connection.service(1)
		if event[0] == ENetConnection.EVENT_CONNECT:
			if greets:
				peer.send(NetHost.CHANNEL, NetMessages.encode_hello("stranger"), ENetPacketPeer.FLAG_RELIABLE)
			peer.send(NetHost.CHANNEL, NetSessionMessages.encode_resync(), ENetPacketPeer.FLAG_RELIABLE)
		elif event[0] == ENetConnection.EVENT_RECEIVE:
			if peer.get_packet()[0] == NetSessionMessages.TYPE_STATE:
				problem = "it was given the state"
				break
		elif event[0] == ENetConnection.EVENT_DISCONNECT:
			problem = "" if host.refusals.size() == refusals + 1 else "the host said %s" % [host.refusals]
			break
	connection.destroy()
	return problem
