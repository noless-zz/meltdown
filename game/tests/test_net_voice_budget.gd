extends RefCounted

## The host's per-speaker voice budget (MP-7, #2310 review), over real ENet
## sockets on 127.0.0.1: a player flooding frames is held to one talker's rate,
## and a normal talker is never cut, even when the sim stands still in the lobby
## or while lockstep waits for a late input, or when the host is polled with
## wall-clock time. The budget runs on the time given to `NetHost.poll`, not on
## sim ticks. Shares its session helpers with
## `test_net_voice.gd`.

const OPUS_BYTES: int = VoiceCapture.BITRATE / 8 / VoiceMessages.FRAMES_PER_SECOND
const TIME_LIMIT_MSEC: int = 20000

const Voice := preload("res://tests/test_net_voice.gd")

var _rig: Voice = Voice.new()


func test_one_player_flooding_voice_is_held_to_one_talkers_rate() -> String:
	var session: Array = _rig._start(3, false)
	if session.is_empty():
		return "the three-player session did not start"
	var host: NetHost = session[0]
	var clients: Array[NetClient] = []
	clients.assign(session[1])
	var flooder: NetClient = _rig._flying(clients, 0)
	var frame: PackedByteArray = PackedByteArray()
	frame.resize(VoiceMessages.MAX_OPUS_BYTES)
	frame.fill(0x33)
	var start: int = host.sim.tick
	var flood: Callable = func() -> void:
		for _frame: int in 20:
			flooder.speak(frame)
	var finished: bool = _rig._run_until(host, clients, func() -> bool: return host.sim.tick >= start + 120, flood)
	# Let the last frames in flight reach the host before counting.
	for _round: int in 20:
		host.poll(0)
		OS.delay_usec(500)
	var ticks: int = host.sim.tick - start
	var cap: int = NetVoice.BURST_FRAMES + ceili(float(ticks + 1) * VoiceMessages.FRAMES_PER_SECOND
			/ NetMeter.TICKS_PER_SECOND)
	# Every frame the host passed on was the flooder's, sent to the two others.
	var passed: int = host.voice.sent / (clients.size() - 1)
	var problem: String = "" if finished else "the flood did not run 120 ticks in %d ms" % TIME_LIMIT_MSEC
	if problem.is_empty():
		problem = _rig._check_errors(host, clients)
	print("  flood: %d frames sent, %d passed on (cap %d over %d ticks), %d dropped" % [flooder.voice.sent,
			passed, cap, ticks, host.voice.over_budget])
	if problem.is_empty() and flooder.voice.sent < 4 * cap:
		problem = "test is wrong: the flooder sent only %d frames" % flooder.voice.sent
	elif problem.is_empty() and passed > cap:
		problem = "the host passed on %d of the flooder's frames, over the cap of %d" % [passed, cap]
	elif problem.is_empty() and (host.voice.over_budget == 0 or passed < cap / 2):
		problem = "the host passed on %d and dropped %d, not one talker's rate" % [passed, host.voice.over_budget]
	_rig._stop(host, clients)
	return problem


func test_a_normal_talker_gets_through_in_the_lobby_and_while_lockstep_waits() -> String:
	# The lobby: two of three players are in, so the run has not started.
	var host: NetHost = NetHost.new(_rig._sim(3), "host-build")
	if host.start() != OK:
		return "the host could not open a port"
	var clients: Array[NetClient] = []
	for i: int in 2:
		clients.append(NetClient.new(_rig._sim(3), Voice.BusyPilot.new(), "client-%d" % i))
		clients[i].connect_to(host.port)
	var problem: String = "" if _rig._run_until(host, clients, func() -> bool:
			return clients.all(func(client: NetClient) -> bool: return client.accepted), Callable()) \
			else "the two lobby players were not let in"
	if problem.is_empty() and host.started:
		problem = "test is wrong: the run started with two of three players"
	if problem.is_empty():
		problem = _talk_on_clock(host, clients, clients[0], 2)
	var lobby_tick: int = host.sim.tick
	var lobby_passed: int = host.voice.sent
	_rig._stop(host, clients)
	if problem.is_empty() and (lobby_passed != 2 * VoiceMessages.FRAMES_PER_SECOND or host.voice.over_budget > 0):
		problem = "in the lobby the host passed on %d of %d frames and dropped %d (sim at tick %d)" % [
				lobby_passed, 2 * VoiceMessages.FRAMES_PER_SECOND, host.voice.over_budget, lobby_tick]
	if not problem.is_empty():
		return problem
	# A stall: the run is on, and client 2 stops sending, so the host waits.
	var session: Array = _rig._start(3, false)
	if session.is_empty():
		return "the three-player session did not start"
	host = session[0]
	host.quiet.quiet_msec = 60000  # Longer than the stall, so the host does wait (#2928).
	clients.assign(session[1])
	var held: NetClient = _rig._flying(clients, 2)
	var talking: Array[NetClient] = clients.filter(func(client: NetClient) -> bool: return client != held)
	var speaker: NetClient = _rig._flying(clients, 0)
	var before: int = host.voice.sent
	var dropped: int = host.voice.over_budget
	var stall_from: int = host.sim.tick
	problem = _talk_on_clock(host, talking, speaker, 2)
	var stall_ticks: int = host.sim.tick - stall_from
	# Every frame went to the listening client and the held one.
	var passed: int = (host.voice.sent - before) / 2
	_rig._stop(host, clients)
	if problem.is_empty() and stall_ticks > NetClient.INPUT_LEAD + 1:
		problem = "test is wrong: the host stepped %d ticks while client 2 held back" % stall_ticks
	elif problem.is_empty() and (passed != 2 * VoiceMessages.FRAMES_PER_SECOND or host.voice.over_budget > dropped):
		problem = "while the host waited it passed on %d of %d frames and dropped %d" % [passed,
				2 * VoiceMessages.FRAMES_PER_SECOND, host.voice.over_budget - dropped]
	return problem



func test_a_host_polled_with_wall_clock_time_keeps_a_talker_going_past_the_burst() -> String:
	# A real host loop: each poll is told the wall-clock time since the last,
	# as `HostedCoop` and the dedicated server do, and a talker speaks at
	# `FRAMES_PER_SECOND` for three seconds, far past the burst.
	var session: Array = _rig._start(2, false)
	if session.is_empty():
		return "the two-player session did not start"
	var host: NetHost = session[0]
	var clients: Array[NetClient] = []
	clients.assign(session[1])
	var speaker: NetClient = _rig._flying(clients, 0)
	var frame: PackedByteArray = PackedByteArray()
	frame.resize(OPUS_BYTES)
	frame.fill(0x4c)
	var before: int = host.voice.sent
	var dropped: int = host.voice.over_budget
	var frames: int = 3 * VoiceMessages.FRAMES_PER_SECOND
	var frame_msec: int = 1000 / VoiceMessages.FRAMES_PER_SECOND
	var started: int = Time.get_ticks_msec()
	var last: int = started
	var spoken: int = 0
	var problem: String = ""
	while spoken < frames:
		var now: int = Time.get_ticks_msec()
		if now - started > TIME_LIMIT_MSEC:
			problem = "three seconds of talk did not finish in %d ms" % TIME_LIMIT_MSEC
			break
		if now - started >= spoken * frame_msec:
			if not speaker.speak(frame):
				problem = "client %d could not speak" % speaker.own_ship
				break
			spoken += 1
		host.poll(now - last)
		last = now
		for client: NetClient in clients:
			client.poll()
		OS.delay_usec(1000)
	for _round: int in 40:
		var now: int = Time.get_ticks_msec()
		host.poll(now - last)
		last = now
		for client: NetClient in clients:
			client.poll()
		OS.delay_usec(500)
	var passed: int = host.voice.sent - before
	_rig._stop(host, clients)
	if problem.is_empty() and (passed != frames or host.voice.over_budget > dropped):
		problem = "on wall-clock time the host passed on %d of %d frames and dropped %d (burst %d)" % [
				passed, frames, host.voice.over_budget - dropped, NetVoice.BURST_FRAMES]
	return problem

## Talks from `speaker` at one frame every 20 ms of a test clock that runs on
## while the sim may not, for `seconds`, polling `polled`. Returns "" or why
## the run could not finish.
func _talk_on_clock(host: NetHost, polled: Array[NetClient], speaker: NetClient, seconds: int) -> String:
	var frame: PackedByteArray = PackedByteArray()
	frame.resize(OPUS_BYTES)
	frame.fill(0x2b)
	var deadline: int = Time.get_ticks_msec() + TIME_LIMIT_MSEC
	for _step: int in seconds * VoiceMessages.FRAMES_PER_SECOND:
		if Time.get_ticks_msec() > deadline:
			return "%d s of talk did not finish in %d ms" % [seconds, TIME_LIMIT_MSEC]
		if not speaker.speak(frame):
			return "client %d could not speak" % speaker.own_ship
		host.poll(1000 / VoiceMessages.FRAMES_PER_SECOND)
		for client: NetClient in polled:
			client.poll()
		OS.delay_usec(300)
	for _round: int in 40:  # Let the last frames land, with no more time passing.
		host.poll(0)
		for client: NetClient in polled:
			client.poll()
		OS.delay_usec(500)
	return ""
