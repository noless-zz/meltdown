extends RefCounted

## The m5 `coop_host` step flies the game's own hosted session and says where
## each frame's time went (#2703, PRF-9, PRF-2): the host, the own client, the
## bots, and the parts a frame_budget step reports. `test_m5_suite.gd` has the
## step in its suite and the soak's session.

const Check := preload("res://acceptance/checks/coop_host_check.gd")
## A frame of about 90 Hz, so a tick's work is seen against a frame of the
## headset's length.
const FRAME_USEC: int = 11000
const FRAME_LIMIT: int = 5000


class FakeMain:
	extends Node
	var session: LocalSession = LocalSession.new()


## [result, message, measurements, work] of `check` run off the headset, its
## frames driven in a tree of their own as the engine runs them.
static func _fly(check: String) -> Array:
	var tree: SceneTree = SceneTree.new()
	var runner: AcceptanceRunner = AcceptanceRunner.new()
	runner.main = FakeMain.new()
	runner.on_headset = false
	runner.checks = AcceptanceChecks.new()
	var hook: AcceptanceFrameHook = AcceptanceFrameHook.new()
	runner.checks.drawn = hook
	var step: AcceptanceStep = AcceptanceStep.new()
	step.checks = [check]
	Check.frame_work()[check].call(step, runner, hook)
	var work: CoopHostFrames = hook.results[check] as CoopHostFrames
	var before: int = tree.root.get_child_count()
	if work.parts != null:
		work.parts.listen(tree)
	var edges: Array[Node] = tree.root.get_children().slice(before)
	for frame: int in FRAME_LIMIT:
		if not hook.waiting():
			break
		OS.delay_usec(FRAME_USEC)
		tree.process_frame.emit()
		if work.parts != null:
			edges[0].call("_process", 0.0)
		hook.advance()
		if work.parts != null and hook.waiting():
			edges[1].call("_process", 0.0)
		for tween: Tween in tree.get_processed_tweens():
			tween.custom_step(1.0)
			tween.kill()
	var measurements: Dictionary = {}
	var outcome: Array = Check.judge(check, step, runner, measurements)
	hook.end()
	tree.free()
	runner.main.free()
	runner.free()
	return [outcome[0], outcome[1], measurements, work]


## The first part of the split that `measurements` or `message` lacks, or "".
static func _missing_part(measurements: Dictionary, message: String) -> String:
	for part: String in CoopTimedHosting.PARTS:
		for key: String in ["cpu_hosting_%s_mean_ms", "cpu_hosting_%s_p95_ms", "cpu_hosting_%s_per_tick_ms"]:
			if float(measurements.get(key % part, 0.0)) <= 0.0:
				return "%s is %s" % [key % part, measurements.get(key % part)]
		if not message.contains(CoopHostParts.SESSION_LABELS[part]):
			return "the message lacks %s" % CoopHostParts.SESSION_LABELS[part]
	for part: String in AcceptanceCpuParts.PARTS:
		# Nothing is drawn here, so there is no draw submission to read.
		if part != AcceptanceCpuParts.PART_DRAW and not measurements.has("cpu_%s_mean_ms" % part):
			return "cpu_%s_mean_ms is missing" % part
		if not message.contains(AcceptanceCpuParts.LABELS[part]):
			return "the message lacks %s" % AcceptanceCpuParts.LABELS[part]
	for side: String in ["cpu_result", "gpu_result"]:
		if not measurements.has(side):
			return "%s is missing" % side
	return ""


func test_the_step_reports_every_part_and_is_skipped_off_the_headset() -> String:
	var fps: int = Engine.max_fps
	var flown: Array = _fly(Check.CHECK_HOST)
	var found: Dictionary = flown[2]
	if flown[0] != AcceptanceReport.RESULT_SKIPPED:
		return "the check gave %s: %s" % [flown[0], flown[1]]
	if int(found.get("players", 0)) != CoopBotHost.PLAYERS or int(found.get("fewest_hash_checks", 0)) <= 0:
		return "the session's own numbers are %s" % found
	var missing: String = _missing_part(found, flown[1])
	if missing != "":
		return missing
	# The scene here does nothing, so the session's work would show if it were left in the view update.
	if float(found["cpu_view_update_mean_ms"]) >= float(found["cpu_hosting_own_client_mean_ms"]):
		return "the view update (%s ms) holds the session's work" % found["cpu_view_update_mean_ms"]
	return "" if Engine.max_fps == fps else "the frame rate limit was left at %d" % Engine.max_fps


func test_the_step_hosts_one_predicting_client_and_three_bots_without_a_sim() -> String:
	var hook: AcceptanceFrameHook = AcceptanceFrameHook.new()
	Check.frame_work()[Check.CHECK_HOST].call(AcceptanceStep.new(), null, hook)
	var game: CoopHostGame = (hook.results[Check.CHECK_HOST] as CoopHostFrames).session as CoopHostGame
	hook.end()
	if game == null or game.error != "":
		return "the step does not host the game's own session: %s" % ("" if game == null else game.error)
	if game.clients.size() != 1 or game.clients[0].prediction == null:
		return "%d full clients, or the headset's own does not predict" % game.clients.size()
	return "" if game.hosted.bots.size() == 3 else "%d bots" % game.hosted.bots.size()


func test_the_soak_keeps_its_full_clients_and_is_not_split() -> String:
	var hook: AcceptanceFrameHook = AcceptanceFrameHook.new()
	Check.frame_work()[Check.CHECK_SOAK].call(AcceptanceStep.new(), null, hook)
	var work: CoopHostFrames = hook.results[Check.CHECK_SOAK] as CoopHostFrames
	hook.end()
	if work.error != "":
		return work.error
	return "" if not (work.session is CoopHostGame) and work.parts == null else "the soak flies the coop_host session"


## Three of the soak's four full clients run on other headsets in a real game,
## so its slow frames are reported and only `coop_host`'s fail (#2960, PRF-9).
func test_slow_frames_fail_the_hosting_step_and_not_the_soak() -> String:
	var session: Array = [AcceptanceReport.RESULT_PASS, "4 players"]
	var slow: Array = [AcceptanceReport.RESULT_FAIL, "p99 20 ms"]
	var hosting: Array = Check.with_frames(Check.CHECK_HOST, session, slow)
	var soak: Array = Check.with_frames(Check.CHECK_SOAK, session, slow)
	if hosting[0] != AcceptanceReport.RESULT_FAIL:
		return "coop_host gave %s" % [hosting]
	return "" if soak[0] == AcceptanceReport.RESULT_PASS and String(soak[1]).contains("p99 20 ms") \
		else "the soak gave %s" % [soak]


## The step measures a fight, not an empty mine: everyone lives and shots fly.
func test_ships_and_robots_stay_alive_while_measured() -> String:
	var game: CoopHostGame = CoopHostGame.new()
	var problem: String = game.start()
	var most_shots: int = 0
	for step: int in 450:
		game.frame(step * 1000 / 30)
		most_shots = maxi(most_shots, game.host.sim.projectiles.size())
	var sim: Sim = game.host.sim
	var desyncs: Array[String] = game.desyncs()
	game.stop()
	if problem != "" or game.error != "" or not desyncs.is_empty():
		return "%s%s%s" % [problem, game.error, desyncs]
	if sim.tick < 890:
		return "the host stepped %d ticks in 15 s" % sim.tick
	for ship: ShipState in sim.ships:
		if ship.hull <= 0.0:
			return "a ship was shot down"
	if sim.robots.size() != CoopBotHost.DRONES or not sim.robots.all(func(robot: RobotState) -> bool: return robot.is_alive()):
		return "a drone is gone"
	return "" if most_shots > 0 else "no shot was in the air"


func test_the_clock_changes_nothing_in_the_session() -> String:
	var hashes: Array[int] = []
	for coop: HostedCoop in [HostedCoop.new(), CoopTimedHosting.new()] as Array[HostedCoop]:
		var pilots: Replay = Replay.load_file(CoopHostGame.PILOTS)
		var bots: Array[ShipInputSource] = []
		for ship: int in range(1, 4):
			bots.append(ReplayInputSource.new(pilots, true, ship))
		var problem: String = coop.start(CoopHostGame.header(), ReplayInputSource.new(pilots, true, 0), bots)
		if problem != "":
			return problem
		# The agreed state at one tick: how far the prediction is ahead depends on the sockets.
		var others_take: Callable = coop.client.agreed_tick
		coop.client.agreed_tick = func(client: NetClient) -> void:
			others_take.call(client)
			if client.sim.tick == 200:
				hashes.append(client.sim.state_hash())
		for tick: int in 260:
			coop.tick()
		problem = coop.problems()
		var whole: bool = coop.host != null and coop.client != null and coop.bots.size() == 3
		coop.stop()
		if problem != "" or not whole:
			return "an end was lost, or: %s" % problem
	return "" if hashes.size() == 2 and hashes[0] == hashes[1] else "the states at tick 200 are %s" % [hashes]


func test_cpu_and_gpu_time_are_reported_and_over_the_limit_named() -> String:
	var parts: CoopHostParts = CoopHostParts.new(CoopTimedHosting.new(), true)
	parts.times.add(9.0, 14.0)
	var found: Dictionary = {}
	var message: String = parts.report_hosting(60, 12.0, found)
	if found.get("cpu_p95_ms", 0.0) != 9.0 or found.get("gpu_p95_ms", 0.0) != 14.0:
		return "the report holds %s" % found
	return "" if message.contains("CPU p95 9.00") and message.contains("GPU p99 14.00 ms over the 12.00 ms limit") \
		else "the message is %s" % message
