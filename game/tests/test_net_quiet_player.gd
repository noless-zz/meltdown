extends RefCounted

## A player who stops answering without disconnecting (#2928, MP-2, MP-8): a
## host and two or three clients in a session that keeps its own time
## (`net_quiet_session.gd`), so three quiet seconds take 180 steps.

const SHIP: String = "res://data/ships/default_ship.json"
const QuietSession := preload("res://tests/net_quiet_session.gd")
const Gap := QuietSession.Gap
const SEED: int = QuietSession.SEED
const STEP_MSEC: int = QuietSession.STEP_MSEC
const QUIET_STEPS: int = 180


## Full thrust and a slow turn, every tick.
class ThrustingPilot:
	extends ShipInputSource

	func next_input(_tick: int) -> ShipInput:
		return ShipInput.new(Vector3i(0, 0, -ShipInput.SCALE), Vector3i(0, 120, 0), false, false, false)


func _sim(players: int) -> Sim:
	var sim: Sim = Sim.new(SEED, players)
	sim.equip(LocalSession.load_tuning(SHIP).loadout)
	for ship: int in players:
		sim.set_start_pose(ship, Vector3(40.0 * ship, 0.0, 0.0), Basis.IDENTITY)
	return sim


## A session at tick 120 or later; its host's error says why it is not.
func _start(players: int, predict: bool = true) -> QuietSession:
	var session: QuietSession = QuietSession.new()
	session.host = NetHost.new(_sim(players), "quiet")
	if session.host.start() != OK:
		return session
	if not predict:
		session.host.link = session.link_by_step()
	for ship: int in players:
		var client: NetClient = NetClient.new(_sim(players), ThrustingPilot.new(), "quiet")
		if predict:
			client.enable_prediction()
		else:
			client.link = session.link_by_step()
		client.connect_to(session.host.port)
		session.clients.append(client)
		session.run_until(func() -> bool: return client.own_ship == ship)
	if not session.run_until(func() -> bool: return session.host.sim.tick >= 120):
		session.host.error = "the game did not start"
	return session


func test_the_others_play_on_and_keep_their_host_while_one_is_quiet() -> String:
	var session: QuietSession = _start(3)
	var problem: String = session.problems()
	var host: NetHost = session.host
	var joiner: NetClient = session.clients[1]
	var watch: CoopHostWatch = CoopHostWatch.new()
	watch.start(joiner, session.now_msec)
	var from: int = host.sim.tick
	session.watch_stalls()
	session.gaps[session.clients[2]] = Gap.FROZEN
	for count: int in QUIET_STEPS:
		session.step()
		if watch.observe(joiner, session.now_msec) and problem.is_empty():
			problem = "the other joiner lost its host: %s" % watch.reason
	if problem.is_empty():
		problem = session.problems()
	if problem.is_empty():
		# One step more than the wait: the last one is where it ends.
		if session.longest_stall_msec > host.quiet.quiet_msec + STEP_MSEC:
			problem = "the game stood still for %d ms" % session.longest_stall_msec
		elif host.sim.tick < from + QUIET_STEPS - 10:
			problem = "the host flew %d ticks in %d" % [host.sim.tick - from, QUIET_STEPS]
		elif joiner.lockstep.last_applied[2].thrust_q != Vector3i.ZERO:
			problem = "the quiet player's ship still took input"
		elif joiner.lockstep.last_applied[0].thrust_q == Vector3i.ZERO:
			problem = "the host's own ship took no input"
		elif host.client_count() != 3 or host.slots.is_empty(2):
			problem = "the quiet player was dropped"
	session.stop()
	return problem


func test_a_quiet_player_comes_back_in_step_and_steers_again() -> String:
	for case: Array in [[2, true, Gap.FROZEN, 0], [3, true, Gap.FROZEN, 0], [3, true, Gap.CUT_OFF, 0],
			[3, false, Gap.FROZEN, 0], [3, true, Gap.FROZEN, 150], [3, true, Gap.CUT_OFF, 150]]:
		var problem: String = _come_back(case[0], case[1], case[2], case[3])
		if not problem.is_empty():
			return "%d players, %s, %s, %d ms: %s" % [case[0], "predicting" if case[1] else "lockstep",
					Gap.keys()[case[2]], case[3], problem]
	return ""


func _come_back(players: int, predict: bool, gap: Gap, latency_msec: int) -> String:
	var session: QuietSession = _start(players, predict)
	var problem: String = session.problems()
	var host: NetHost = session.host
	var player: NetClient = session.clients[-1]
	var ship: int = players - 1
	if latency_msec > 0:
		session.condition(latency_msec, 0.0)
	session.gaps[player] = gap
	for count: int in QUIET_STEPS:
		session.step()
	var behind: int = host.sim.tick - player.sim.tick
	var filled: int = host.quiet.filled
	session.gaps.clear()
	session.watch_stalls()
	for count: int in 60:
		session.step()
	var from: int = player.sim.tick
	var checks: int = player.hash_checks
	var at: Vector3 = player.sim.ships[ship].position
	var filled_back: int = host.quiet.filled
	if problem.is_empty() and not session.run_until(func() -> bool: return player.sim.tick >= from + 180):
		problem = "the game stopped after the return"
	if problem.is_empty():
		problem = session.problems()
	if problem.is_empty():
		if filled < 100 or behind < 100:
			problem = "only %d inputs were filled in and the player was %d ticks behind" % [filled, behind]
		elif session.longest_stall_msec > host.quiet.quiet_msec:
			problem = "the return held the game for %d ms" % session.longest_stall_msec
		elif host.quiet.filled != filled_back:
			problem = "%d more inputs were filled in a second after the return" % (host.quiet.filled - filled_back)
		elif player.lockstep.last_applied[ship].thrust_q == Vector3i.ZERO:
			problem = "the ship takes no input from its player"
		elif at.distance_to(player.sim.ships[ship].position) < 1.0:
			problem = "the ship does not move"
		elif player.hash_checks < checks + 2:
			problem = "only %d hashes were compared after the return" % (player.hash_checks - checks)
		elif predict and player.prediction.local_tick < player.sim.tick:
			problem = "the prediction is at tick %d, behind the agreed %d" % [
					player.prediction.local_tick, player.sim.tick]
	session.stop()
	return problem


func test_a_quiet_player_who_drops_is_still_held_and_then_lost() -> String:
	var session: QuietSession = _start(3)
	var problem: String = session.problems()
	var host: NetHost = session.host
	host.slots.hold_ticks = 300
	var player: NetClient = session.clients[2]
	session.gaps[player] = Gap.FROZEN
	for count: int in 60:
		session.step()
	if problem.is_empty() and not host.quiet.is_quiet(2):
		problem = "the player is not quiet after a second"
	player.stop()
	session.clients.erase(player)
	if problem.is_empty() and not session.run_until(func() -> bool: return host.client_count() == 2):
		problem = "the host never saw the drop"
	var dropped_at: int = host.sim.tick
	if problem.is_empty() and (not host.slots.is_empty(2) or not host.slots.lost.is_empty() or host.quiet.is_quiet(2)):
		problem = "the dropped ship is not held for its player"
	if problem.is_empty() and not session.run_until(func() -> bool:
			return session.clients[1].sim.tick >= dropped_at + 360):
		problem = "the game stopped after the drop"
	if problem.is_empty():
		problem = session.problems()
	if problem.is_empty() and (host.slots.lost != [2] or not session.clients[1].sim.ships[2].is_destroyed()):
		problem = "the ship nobody took back was not lost"
	session.stop()
	return problem


func test_the_game_waits_while_every_player_is_quiet() -> String:
	var session: QuietSession = _start(2)
	var problem: String = session.problems()
	var host: NetHost = session.host
	for client: NetClient in session.clients:
		session.gaps[client] = Gap.FROZEN
	for count: int in 60:
		session.step()
	var waiting_at: int = host.sim.tick
	for count: int in QUIET_STEPS:
		session.step()
	if problem.is_empty() and host.sim.tick != waiting_at:
		problem = "the host flew %d ticks with nobody there" % (host.sim.tick - waiting_at)
	session.gaps.clear()
	if problem.is_empty() and not session.run_until(func() -> bool:
			return session.clients.all(func(client: NetClient) -> bool: return client.sim.tick >= waiting_at + 180)):
		problem = "the game did not go on once they were back"
	if problem.is_empty():
		problem = session.problems()
	if problem.is_empty() and session.clients[1].lockstep.last_applied.any(func(input: ShipInput) -> bool:
			return input.thrust_q == Vector3i.ZERO):
		problem = "a player who came back does not steer"
	session.stop()
	return problem


func test_the_wait_is_data_and_a_bad_file_keeps_the_default() -> String:
	var shipped: int = QuietPlayers.parse(FileAccess.get_file_as_string(QuietPlayers.FILE))
	if shipped < 1 or shipped != QuietPlayers.new().quiet_msec:
		return "the shipped file gives %d, the game uses %d" % [shipped, QuietPlayers.new().quiet_msec]
	# The others must hear from the host well before they give it up.
	if shipped >= HostSilence.new().lost_msec:
		return "a wait of %d ms makes the others lose the host" % shipped
	if QuietPlayers.parse('{"quiet_msec": 750}') != 750:
		return "750 was not read"
	for text: String in ["", "[]", "{}", '{"quiet_msec": 0}', '{"quiet_msec": true}', '{"quiet_msec": 1.5}',
			'{"quiet_msec": 99999}', '{"quiet_msec": 500, "more": 1}']:
		if QuietPlayers.parse(text) != -1:
			return "%s was accepted" % text
	return ""
