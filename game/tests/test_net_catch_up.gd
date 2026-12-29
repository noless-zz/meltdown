extends RefCounted

## When a client asks for the ticks it missed in a cut, and what the host sends
## again (#3005, MP-8). `test_coop_wifi_cut.gd` does it over a real cut.

const STEP_MSEC: int = 10


func test_a_client_asks_only_while_its_game_stands_still() -> String:
	var catch_up: NetCatchUp = NetCatchUp.new()
	var rules: ConnectionRules = catch_up.rules
	for tick: int in 500:
		if not catch_up.pass_time(STEP_MSEC, tick).is_empty():
			return "it asked at tick %d of a moving game" % tick
	var asked_at: Array[int] = []
	var attempts: Array[int] = []
	for msec: int in range(STEP_MSEC, rules.ask_after_msec + 5 * rules.ask_every_msec + STEP_MSEC, STEP_MSEC):
		var bytes: PackedByteArray = catch_up.pass_time(STEP_MSEC, 499)
		if bytes.is_empty():
			continue
		var message: Dictionary = NetMessages.decode(bytes)
		if message.get("type", -1) != NetSessionMessages.TYPE_CATCH_UP or message["tick"] != 499:
			return "the request reads %s" % message
		asked_at.append(msec)
		attempts.append(message["attempt"])
	var due: Array[int] = []
	for index: int in 6:
		due.append(rules.ask_after_msec + index * rules.ask_every_msec)
	if asked_at != due or attempts != [1, 1, 1, 1, 2, 2]:
		return "asked at %s with numbers %s, not at %s" % [asked_at, attempts, due]
	if catch_up.pass_time(rules.ask_every_msec, 500).is_empty():
		return "one tick that came through stopped the requests for the rest"
	if not catch_up.take_answer(2) or catch_up.take_answer(1) or catch_up.take_answer(2) or catch_up.take_answer(3):
		return "it took an old answer, one twice, or one it never asked for"
	for tick: int in range(500, 1000):
		if not catch_up.pass_time(STEP_MSEC, tick).is_empty():
			return "it asked again after the answer, at tick %d of a moving game" % tick
	# The answer to 2 moved the game to its channel, which the next cut blocks.
	var after: Array[int] = []
	for ask: int in 4 * NetCatchUp.ASKS_PER_ATTEMPT:
		var number: int = NetMessages.decode(catch_up.pass_time(rules.ask_after_msec, 999))["attempt"]
		if NetCatchUp.channel_of(number) == NetCatchUp.channel_of(2):
			return "request %d names the channel in use" % number
		if not after.has(number):
			after.append(number)
	if after.size() != 4:
		return "after the answer it made the requests %s" % [after]
	for attempt: int in range(1, 20):
		var channel: int = NetCatchUp.channel_of(attempt)
		if channel in [NetHost.CHANNEL, NetVoice.CHANNEL, NetCatchUp.channel_of(attempt + 1)] or channel >= NetVoice.CHANNELS:
			return "answer %d comes on channel %d" % [attempt, channel]
	return ""


func test_the_host_sends_again_what_is_missing_and_answers_a_burst_once() -> String:
	var history: NetHistory = NetHistory.new(ConnectionRules.new())
	var peer: RefCounted = RefCounted.new()
	for tick: int in 100:
		history.keep(tick, PackedByteArray([tick]))
	if history.channel_of(peer) != NetHost.CHANNEL:
		return "a player who never asked is not on the first channel"
	if not history.answer(peer, 1, 100, 100).is_empty():
		return "a player who lacks nothing was answered"
	var sent: Array[PackedByteArray] = history.answer(peer, 1, 90, 100)
	var first: Dictionary = NetMessages.decode(sent[0]) if not sent.is_empty() else {}
	if sent.size() != 11 or first.get("attempt", -1) != 1 or first.get("tick", -1) != 100 \
			or sent[1] != PackedByteArray([90]) or sent[10] != PackedByteArray([99]):
		return "from tick 90 of 100 it sent %s" % [sent]
	if history.channel_of(peer) != NetCatchUp.channel_of(1):
		return "the answer goes on channel %d" % history.channel_of(peer)
	if not history.answer(peer, 2, 90, 100).is_empty():
		return "a second request in the same moment was answered too"
	history.pass_time(NetHistory.ANSWER_EVERY_MSEC)
	if not history.answer(peer, 1, 90, 100).is_empty():
		return "a request already answered was answered again"
	if history.answer(peer, 2, 90, 100).is_empty() or history.channel_of(peer) != NetCatchUp.channel_of(2):
		return "a later request got no answer on its own channel"
	history.forget(peer)
	return "" if history.channel_of(peer) == NetHost.CHANNEL else "a player who left is remembered"


## Ticks as old as a connection may be silent are kept, and not for ever.
func test_the_history_covers_the_longest_silence_and_no_more() -> String:
	var rules: ConnectionRules = ConnectionRules.new()
	var history: NetHistory = NetHistory.new(rules)
	var peer: RefCounted = RefCounted.new()
	var longest: int = rules.timeout_max_msec * NetMeter.TICKS_PER_SECOND / 1000
	var now: int = longest * 5
	for tick: int in now:
		history.keep(tick, PackedByteArray([1]))
	if not history.answer(peer, 1, 0, now).is_empty():
		return "it answered with a gap, or keeps everything"
	var sent: int = history.answer(peer, 1, now - longest, now).size()
	return "" if sent == longest + 1 else "%d ticks back it sent %d messages" % [longest, sent]


func test_repeats_of_ticks_already_flown_change_nothing() -> String:
	var client: NetClient = NetClient.new(Sim.new(3005, 2))
	var idle: Array[ShipInput] = [ShipInput.new(), ShipInput.new()]
	var waits: Array[int] = [0, 0]
	for tick: int in NetHost.HASH_INTERVAL:
		NetClientInbox.receive(client, NetMessages.encode_tick(tick, idle, waits))
	client.lockstep.step_ready()
	var state_hash: int = client.sim.state_hash()
	var hash_message: PackedByteArray = NetMessages.encode_state_hash(client.sim.tick, state_hash)
	client.catch_up.answers = 1
	for repeat: int in 2:
		NetClientInbox.receive(client, hash_message)
		NetClientInbox.receive(client, NetSessionMessages.encode_ship_lost(5, 1))
		NetClientInbox.receive(client, NetMessages.encode_tick(5, idle, waits))
	if client.lockstep.step_ready() != 0 or client.sim.state_hash() != state_hash or client.error != "":
		return "the repeats moved the game: '%s'" % client.error
	if client.hash_checks != 1 or not client.desyncs.is_empty():
		return "a repeated hash was compared again: %d matched, %s" % [client.hash_checks, client.desyncs]
	return ""


## ENet brings single ticks back before the rest: they must not start the wait
## anew. A host that waits for someone now and then is no cut.
func test_single_ticks_do_not_put_the_request_off_and_short_stops_are_forgotten() -> String:
	var catch_up: NetCatchUp = NetCatchUp.new()
	var after: int = catch_up.rules.ask_after_msec
	var msec: int = 0
	while catch_up.pass_time(STEP_MSEC, msec / 400).is_empty():
		msec += STEP_MSEC
		if msec > after * 3 / 2:
			return "no request within %d ms of a game that moves a tick every 400 ms" % msec
	catch_up = NetCatchUp.new()
	var tick: int = 0
	for stop: int in 10:
		if not catch_up.pass_time(after * 3 / 4, tick).is_empty():
			return "it asked in stop %d of three quarters of the wait" % stop
		for flown: int in 60:
			tick += 1
			if not catch_up.pass_time(1000 / 60, tick).is_empty():
				return "it asked in flight after stop %d" % stop
	return ""


## The host's state for an earlier tick, asked for before the cut (#2931), must
## not take the game back to ticks the host has already sent twice.
func test_a_state_older_than_the_game_is_left_alone() -> String:
	var client: NetClient = NetClient.new(Sim.new(3005, 1))
	var old_state: PackedByteArray = NetSessionMessages.encode_state(0, SimWire.encode(client.sim))
	NetClientInbox.receive(client, NetMessages.encode_tick(0, [ShipInput.new()] as Array[ShipInput], [0] as Array[int]))
	client.lockstep.step_ready()
	client.resync.awaiting = true
	NetClientInbox.receive(client, old_state)
	if client.sim.tick != 1 or client.error != "":
		return "the game went back to tick %d: '%s'" % [client.sim.tick, client.error]
	return "" if not client.resync.awaiting else "the client still waits for a state, so it never asks again"


func test_a_ship_lost_twice_at_one_tick_is_lost_once() -> String:
	var table: NetInputTable = NetInputTable.new(2)
	for repeat: int in 2:
		table.lose(7, 1)
	var lost: Array[int] = table.take_losses(7)
	return "" if lost == [1] else "lost at tick 7: %s" % [lost]


func test_a_request_survives_the_wire_and_a_cut_one_is_refused() -> String:
	var bytes: PackedByteArray = NetSessionMessages.encode_catch_up(65535, 123456)
	var message: Dictionary = NetMessages.decode(bytes)
	if message.get("attempt", -1) != 65535 or message.get("tick", -1) != 123456:
		return "read back as %s" % message
	if not NetSessionMessages.encode_catch_up(65536, 1).is_empty() or not NetSessionMessages.encode_catch_up(1, -1).is_empty():
		return "a number that does not fit was packed"
	for size: int in [bytes.size() - 1, bytes.size() + 1]:
		var wrong: PackedByteArray = bytes.duplicate()
		wrong.resize(size)
		if not NetMessages.decode(wrong).has("error"):
			return "%d bytes were read as a request" % size
	return ""


## Inputs for ticks the host has not flown may be stuck on the old channel, and
## it would wait for them.
func test_the_client_sends_its_inputs_again_from_the_hosts_tick_on() -> String:
	var meter: NetMeter = NetMeter.new()
	var outbox: NetClientOutbox = NetClientOutbox.new(meter, NetHeads.new())
	var connection: ENetConnection = ENetConnection.new()
	connection.create_host(1, NetVoice.CHANNELS)
	outbox.host = connection.connect_to_host("127.0.0.1", 9, NetVoice.CHANNELS)
	for tick: int in 10:
		outbox.send_input(tick, ShipInput.new())
	var sent: Array[int] = []
	for from_tick: int in [6, 8, 20]:
		var before: int = meter.messages_sent
		outbox.send_again(from_tick, 3)
		sent.append(meter.messages_sent - before)
	connection.destroy()
	if sent != [4, 2, 0] or outbox.channel != 3:
		return "from ticks 6, 8 and 20 of 10 it sent %s again, on channel %d" % [sent, outbox.channel]
	return ""
