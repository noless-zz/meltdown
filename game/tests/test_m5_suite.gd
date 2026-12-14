extends RefCounted

## The m5 acceptance suites (#2311, PRF-9, G5): `m5` hosts four players inside
## the running game for a few minutes (`coop_host`), and the manual `m5_soak`
## does it for 30 minutes at 150 ms and 2% loss (`coop_soak`). Off the headset
## the session is judged and the frame times are skipped. The suite's other
## step, `coop_other_ships` (#2306), is `test_m5_coop_steps.gd`'s.

const SUITE: String = "m5"
const SOAK: String = "m5_soak"
const TIME_LIMIT_MSEC: int = 20000
const FRAME_MSEC: int = 16
const RUN_FRAME_LIMIT: int = 200000
const HOST_STEP: String = "host_four_players"
const Check := preload("res://acceptance/checks/coop_host_check.gd")


func test_the_suites_list_the_hosting_and_soak_steps() -> String:
	var suites: Array[AcceptanceSuite] = AcceptanceSuite.load_named(SUITE)
	if suites.size() != 1 or suites[0].error != "" or suites[0].manual_only:
		return "the m5 suite did not load as a nightly suite"
	var hosting: Array[AcceptanceStep] = suites[0].steps.filter(
			func(step: AcceptanceStep) -> bool: return step.id == HOST_STEP)
	if hosting.size() != 1 or not hosting[0].has_check(Check.CHECK_HOST):
		return "m5 does not host four players"
	var soak: Array[AcceptanceSuite] = AcceptanceSuite.load_named(SOAK)
	if soak.size() != 1 or soak[0].error != "" or not soak[0].manual_only:
		return "the m5_soak suite did not load as a manual suite"
	if not soak[0].steps[0].has_check(Check.CHECK_SOAK) or soak[0].steps[0].time_limit_seconds < 1800.0:
		return "m5_soak does not soak for 30 minutes"
	var soak_settings: Dictionary = Check.settings(Check.CHECK_SOAK)
	if soak_settings.has("error"):
		return soak_settings["error"]
	if float(soak_settings["measure_seconds"]) < 1800.0 or int(soak_settings["latency_msec"]) != 150 \
			or not is_equal_approx(float(soak_settings["loss"]), 0.02):
		return "the soak is not G5's 30 minutes at 150 ms and 2%% loss: %s" % soak_settings
	return "" if not Check.settings(Check.CHECK_HOST).has("error") else Check.settings(Check.CHECK_HOST)["error"]


func test_the_bot_clients_connect_to_the_local_host_and_fly() -> String:
	var session: CoopBotHost = CoopBotHost.new()
	var problem: String = _run(session, 300)
	var moved: Array[float] = []
	for client: NetClient in session.clients:
		moved.append(client.sim.ships[session.clients.find(client)].position.distance_to(
			Vector3(-6.0 + 4.0 * session.clients.find(client), 0.0, 0.0)))
	var desyncs: Array[String] = session.desyncs()
	var checks: int = session.fewest_hash_checks()
	session.stop()
	if problem != "":
		return problem
	if not desyncs.is_empty():
		return "desync: %s" % desyncs[0]
	if checks == 0:
		return "a bot client made no state-hash check"
	for i: int in moved.size():
		if moved[i] < 1.0:
			return "bot client %d's ship moved %.2f m in 300 ticks" % [i, moved[i]]
	return ""


func test_the_host_keeps_to_sixty_ticks_a_second() -> String:
	var session: CoopBotHost = CoopBotHost.new()
	var now: int = 0
	var deadline: int = Time.get_ticks_msec() + TIME_LIMIT_MSEC
	session.start()
	while now < 3000 and Time.get_ticks_msec() < deadline:
		now += FRAME_MSEC
		for _round: int in 4:  # Several polls a frame, as a fast machine would.
			session.frame(now)
			OS.delay_usec(100)
	var tick: int = session.host.sim.tick
	session.stop()
	return "" if tick <= now * 60 / 1000 + NetClient.INPUT_LEAD + 1 \
		else "the host reached tick %d after %d ms" % [tick, now]


func test_the_soak_link_loses_packets_and_stays_in_step() -> String:
	var session: CoopBotHost = CoopBotHost.new(150, 0.02, 5)
	var problem: String = _run(session, 2 * NetHost.HASH_INTERVAL)
	var lost: int = session.lost_packets()
	var desyncs: Array[String] = session.desyncs()
	var checks: int = session.fewest_hash_checks()
	session.stop()
	if problem != "":
		return problem
	if checks == 0:
		return "a bot client made no state-hash check on the soak link"
	if lost == 0:
		return "no packet was lost on a 2% link"
	return "" if desyncs.is_empty() else "desync: %s" % desyncs[0]


func test_the_m5_suite_runs_headless_with_the_frames_skipped() -> String:
	var runner: AcceptanceRunner = AcceptanceRunner.new()
	runner.quit_callback = func(_code: int) -> void: pass
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	main.get_node("XRRig").call("build")
	main.call("_ready")
	var suite: AcceptanceSuite = AcceptanceSuite.load_named(SUITE)[0]
	suite.steps.assign(suite.steps.filter(func(step: AcceptanceStep) -> bool: return step.id == HOST_STEP))
	runner.setup(main, [suite] as Array[AcceptanceSuite], null)
	var frames: int = 0
	while not runner.finished and frames < RUN_FRAME_LIMIT:
		runner.process_frame()
		OS.delay_usec(200)
		frames += 1
	var steps: Array = runner.reports[0].steps if not runner.reports.is_empty() else []
	main.free()
	if steps.size() != 1:
		return "the suite reported %d steps: %s" % [steps.size(), runner.messages]
	var step: Dictionary = steps[0]
	var message: String = step.get("message", "")
	if step.get("result") == AcceptanceReport.RESULT_FAIL or not message.contains("%s: " % Check.CHECK_HOST) \
			or not message.contains("frame times"):
		return "the step gave %s: %s" % [step.get("result"), message]
	print("Meltdown: m5 host_four_players off the headset: %s" % message)
	var numbers: Dictionary = step.get("measurements", {})
	if int(numbers.get("players", 0)) != CoopBotHost.PLAYERS or float(numbers.get("ticks_per_second", 0.0)) <= 0.0:
		return "the report holds %s" % numbers
	return ""


func test_a_session_with_no_hash_checks_fails() -> String:
	var session: CoopBotHost = CoopBotHost.new()
	var problem: String = _run(session, 120)
	var work: CoopHostFrames = CoopHostFrames.new()
	work.session = session
	work.done = true
	work.measured_ticks = 120
	work.measured_seconds = 2.0
	work.client_bytes.assign([0, 0, 0, 0])
	var found: Dictionary = {"latency_msec": 0, "loss": 0.0, "min_ticks_per_second": 1}
	var checked: Dictionary = {}
	var with_checks: Array = Check.judge_session(work, found, checked)
	session.clients[2].hash_checks = 0
	var without: Dictionary = {}
	var no_checks: Array = Check.judge_session(work, found, without)
	session.stop()
	if problem != "":
		return problem
	if with_checks[0] != AcceptanceReport.RESULT_PASS or int(checked["fewest_hash_checks"]) <= 0:
		return "a session where every client checked hashes gave %s, %s" % [with_checks, checked]
	if no_checks[0] != AcceptanceReport.RESULT_FAIL or int(without["fewest_hash_checks"]) != 0:
		return "a client with no hash checks still gave %s, %s" % [no_checks, without]
	return ""


## Starts `session` and runs it on a 16 ms clock until every client has
## flown `ticks` ticks. Returns "" or what went wrong.
func _run(session: CoopBotHost, ticks: int) -> String:
	var problem: String = session.start()
	if problem != "":
		return problem
	var now: int = 0
	var deadline: int = Time.get_ticks_msec() + TIME_LIMIT_MSEC
	while not session.connected() or session.slowest_tick() < ticks:
		if Time.get_ticks_msec() > deadline:
			return "the clients reached tick %d of %d (%d connected) in %d s" % [session.slowest_tick(), ticks,
				session.clients.size(), TIME_LIMIT_MSEC / 1000]
		if session.error != "":
			return session.error
		now += FRAME_MSEC
		session.frame(now)
		OS.delay_usec(200)
	return ""
