extends RefCounted

## Rejoin within five minutes after a drop (#2303, MP-8): a host and two
## clients over real ENet sockets on 127.0.0.1. Ship 1's player drops; its ship
## is kept for `NetSlots.REJOIN_TICKS` and takes no input, the same player can
## take it back with the token from its welcome and is in step again by the
## next hash, and after the hold the ship is lost on the host and every client.
##
## Every loop is bounded by `TIME_LIMIT_MSEC`, so a socket that never delivers
## fails the test instead of hanging the suite.

const SHIP: String = "res://data/ships/default_ship.json"
const DRONE: String = "res://data/robots/drone.json"
const WEAPONS: String = "res://data/weapons/"
const SEED: int = 2303
const TIME_LIMIT_MSEC: int = 60000
## Ticks of coasting after which a ship with no input has stopped: damping 2
## per second takes 20 m/s under a millimetre per second in five seconds.
const SETTLE_TICKS: int = 300


## Full thrust forward and fire, every tick: a ship flown by it never stops.
class ThrustingPilot:
	extends ShipInputSource
	var first_asked: int = -1

	func next_input(tick: int) -> ShipInput:
		first_asked = tick if first_asked < 0 else first_asked
		return ShipInput.new(Vector3i(0, 0, -ShipInput.SCALE), Vector3i(0, 120, 0), false, false, true)


## Two armed ships and an armed drone well away from them; every end builds its
## own from the same values.
func _sim() -> Sim:
	var sim: Sim = Sim.new(SEED, 2)
	sim.equip(LocalSession.load_tuning(SHIP).loadout)
	var def: RobotDef = RobotDef.parse_json(FileAccess.get_file_as_string(DRONE))
	var weapon: WeaponDef = WeaponDef.parse_json(
			FileAccess.get_file_as_string(WEAPONS + def.weapon + ".json"))
	sim.spawn_robot(def, Vector3(0.0, 0.0, -400.0), Basis.IDENTITY, weapon)
	sim.set_start_pose(0, Vector3(-20.0, 0.0, 0.0), Basis.IDENTITY)
	sim.set_start_pose(1, Vector3(20.0, 0.0, 0.0), Basis.IDENTITY)
	return sim


class Session:
	extends RefCounted
	var host: NetHost
	var clients: Array[NetClient] = []
	var error: String = ""

	## Polls everything until `done` is true or the time runs out.
	func run_until(done: Callable) -> bool:
		var deadline: int = Time.get_ticks_msec() + TIME_LIMIT_MSEC
		while not done.call():
			if Time.get_ticks_msec() > deadline:
				return false
			var progress: int = host.poll(1000 / NetMeter.TICKS_PER_SECOND)
			for client: NetClient in clients:
				progress += client.poll()
				if client.prediction != null:
					while client.tick_local():
						progress += 1
			if progress == 0:
				OS.delay_usec(100)
		return true

	func join(client: NetClient) -> bool:
		if client.connect_to(host.port) != OK:
			error = "client could not start connecting: %s" % client.error
			return false
		clients.append(client)
		return run_until(func() -> bool: return client.accepted or not client.refusal.is_empty())

	func stop() -> void:
		for client: NetClient in clients:
			client.stop()
		host.stop()


func _start(predict: bool) -> Session:
	var session: Session = Session.new()
	session.host = NetHost.new(_sim(), "rejoin")
	if session.host.start() != OK:
		session.error = "the host could not open a port"
		return session
	for ship: int in 2:
		var client: NetClient = NetClient.new(_sim(), ThrustingPilot.new(), "rejoin")
		if predict:
			client.enable_prediction()
		if not session.join(client) or not client.accepted:
			session.error = "client %d was not accepted: %s" % [ship, client.refusal]
			return session
	return session


## Drops ship 1's player once the host is at `tick`; returns its ticket.
func _drop_at(session: Session, tick: int) -> Dictionary:
	var player: NetClient = session.clients[1]
	if not session.run_until(func() -> bool: return session.host.sim.tick >= tick):
		session.error = "the game did not reach tick %d" % tick
		return {}
	var ticket: Dictionary = {"ship": player.own_ship, "token": player.rejoin_token}
	player.stop()
	session.clients.remove_at(1)
	if not session.run_until(func() -> bool: return session.host.client_count() == 1):
		session.error = "the host never saw the drop"
	return ticket


func _problems(session: Session) -> String:
	if not session.host.error.is_empty():
		return "host: %s" % session.host.error
	for client: NetClient in session.clients:
		if not client.error.is_empty() or not client.desyncs.is_empty():
			return "client %d: %s %s" % [client.own_ship, client.error, client.desyncs]
	return ""


func test_a_dropped_ship_is_kept_and_takes_no_input() -> String:
	var session: Session = _start(false)
	var ticket: Dictionary = _drop_at(session, 120) if session.error.is_empty() else {}
	var problem: String = session.error
	var host: NetHost = session.host
	var watcher: NetClient = session.clients[0] if problem.is_empty() else null
	var dropped_at: int = host.sim.tick
	var settled: Vector3 = Vector3.ZERO
	if problem.is_empty() and not session.run_until(func() -> bool:
			return watcher.sim.tick >= dropped_at + SETTLE_TICKS):
		problem = "the game stopped after the drop"
	if problem.is_empty():
		settled = watcher.sim.ships[1].position
		if not session.run_until(func() -> bool: return watcher.sim.tick >= dropped_at + SETTLE_TICKS + 600):
			problem = "the game stopped after the drop"
	if problem.is_empty():
		problem = _problems(session)
	if problem.is_empty():
		var moved: float = settled.distance_to(watcher.sim.ships[1].position)
		print("  ship 1 dropped at tick %d; it moved %.4f m in the 10 s after it settled" % [dropped_at, moved])
		if ticket["ship"] != 1:
			problem = "the dropped client flew ship %d" % ticket["ship"]
		elif moved > 0.01:
			problem = "the dropped ship moved %.3f m in 10 s: it is still taking input" % moved
		elif watcher.sim.ships[1].is_destroyed() or not host.slots.lost.is_empty():
			problem = "the dropped ship was lost before its hold ran out"
		elif not watcher.lockstep.last_applied[1].thrust_q == Vector3i.ZERO:
			problem = "the host applied %s for the dropped ship" % watcher.lockstep.last_applied[1].thrust_q
		elif watcher.sim.ships[0].position.distance_to(host.sim.start_positions[0]) < 10.0:
			problem = "ship 0 stopped flying while ship 1 was away"
	session.stop()
	return problem


func test_the_same_player_rejoins_and_hashes_match_within_one_interval() -> String:
	for predict: bool in [false, true]:
		var problem: String = _rejoin(predict)
		if not problem.is_empty():
			return "%s: %s" % ["predicting" if predict else "lockstep", problem]
	return ""


func _rejoin(predict: bool) -> String:
	var session: Session = _start(predict)
	var ticket: Dictionary = _drop_at(session, 200) if session.error.is_empty() else {}
	var problem: String = session.error
	var host: NetHost = session.host
	var pilot: ThrustingPilot = ThrustingPilot.new()
	var player: NetClient = NetClient.new(_sim(), pilot, "rejoin")
	if predict:
		player.enable_prediction()
	if problem.is_empty() and not session.run_until(func() -> bool: return host.sim.tick >= 500):
		problem = "the game stopped after the drop"
	if problem.is_empty():
		player.rejoin_as(ticket["ship"], ticket["token"])
		if not session.join(player) or not player.refusal.is_empty():
			problem = "the rejoin was refused: %s %s" % [player.refusal, host.refusals]
	if problem.is_empty() and not session.run_until(func() -> bool: return player.rejoined_at >= 0):
		problem = "the agreed state never arrived"
	var back_at: int = player.rejoined_at
	if problem.is_empty() and not session.run_until(func() -> bool:
			return player.hash_checks > 0 or not player.desyncs.is_empty()):
		problem = "no hash was compared after the rejoin"
	var matched_at: int = player.first_hash_match
	if problem.is_empty():
		problem = _problems(session)
	if problem.is_empty():
		var first_hash: int = (back_at / NetHost.HASH_INTERVAL + 1) * NetHost.HASH_INTERVAL
		print("  %s: rejoined at tick %d, first hash matched at tick %d (first hash tick %d)" % [
				"predicting" if predict else "lockstep", back_at, matched_at, first_hash])
		if player.own_ship != 1 or host.client_count() != 2 or host.rejoins != 1:
			problem = "the player got ship %d back; host has %d clients" % [player.own_ship, host.client_count()]
		elif back_at < 500:
			problem = "the state was for tick %d, before the host's" % back_at
		elif pilot.first_asked != back_at:
			problem = "input was sent from tick %d on, not from the state's tick %d" % [pilot.first_asked, back_at]
		elif matched_at != first_hash:
			problem = "the first hash matched at tick %d, not at the first hash tick %d" % [matched_at, first_hash]
	if problem.is_empty():
		# Flown again by its player, the ship moves.
		var at: Vector3 = player.sim.ships[1].position
		if not session.run_until(func() -> bool: return player.sim.tick >= back_at + 300):
			problem = "the game stopped after the rejoin"
		elif at.distance_to(player.sim.ships[1].position) < 1.0:
			problem = "the rejoined ship does not answer its player's input"
		elif player.hash_checks < 4 or not player.desyncs.is_empty():
			problem = "after the rejoin: %d hashes matched, desyncs %s" % [player.hash_checks, player.desyncs]
	session.stop()
	return problem


func test_a_wrong_token_or_a_taken_ship_is_refused() -> String:
	var session: Session = _start(false)
	var ticket: Dictionary = _drop_at(session, 60) if session.error.is_empty() else {}
	var problem: String = session.error
	var cases: Array[Array] = [[1, (int(ticket.get("token", 0)) + 1) % 0x100000000, "token"],
			[0, session.clients[0].rejoin_token if problem.is_empty() else 0, "still has its player"]]
	for case: Array in cases:
		if not problem.is_empty():
			break
		var intruder: NetClient = NetClient.new(_sim(), ThrustingPilot.new(), "rejoin")
		intruder.rejoin_as(case[0], case[1])
		session.join(intruder)
		if not session.run_until(func() -> bool: return intruder.disconnected):
			problem = "a rejoin for ship %d with %s was not refused" % [case[0], case[2]]
		elif not intruder.refusal.contains("cannot be taken back") \
				or not session.host.refusals.back().contains(case[2]):
			problem = "ship %d: refused as '%s', host said %s" % [case[0], intruder.refusal,
					session.host.refusals]
	if problem.is_empty() and session.host.client_count() != 1:
		problem = "the host has %d clients after the refusals" % session.host.client_count()
	session.stop()
	return problem


func test_after_five_minutes_the_slot_is_released_and_the_ship_lost() -> String:
	var session: Session = _start(false)
	var ticket: Dictionary = _drop_at(session, 60) if session.error.is_empty() else {}
	var problem: String = session.error
	var host: NetHost = session.host
	var dropped_at: int = host.sim.tick
	var lost_at: int = dropped_at + NetSlots.REJOIN_TICKS
	var started_msec: int = Time.get_ticks_msec()
	if problem.is_empty() and not session.run_until(func() -> bool:
			return session.clients[0].sim.tick >= lost_at + NetHost.HASH_INTERVAL):
		problem = "the game did not reach tick %d: host at %d" % [lost_at, host.sim.tick]
	if problem.is_empty():
		problem = _problems(session)
	if problem.is_empty():
		var watcher: NetClient = session.clients[0]
		print("  ship 1 dropped at tick %d and was lost at %d; %d ticks took %d ms" % [dropped_at,
				lost_at, watcher.sim.tick, Time.get_ticks_msec() - started_msec])
		if host.slots.lost.size() != 1 or host.slots.lost[0] != 1:
			problem = "the host lost ships %s" % host.slots.lost
		elif not host.sim.ships[1].is_destroyed() or not watcher.sim.ships[1].is_destroyed():
			problem = "ship 1 is not destroyed on the host and the client"
		elif watcher.sim.ships[0].is_destroyed():
			problem = "ship 0 was lost too"
		elif watcher.hash_checks < lost_at / NetHost.HASH_INTERVAL:
			problem = "only %d hashes matched" % watcher.hash_checks
	if problem.is_empty():
		var late: NetClient = NetClient.new(_sim(), ThrustingPilot.new(), "rejoin")
		late.rejoin_as(ticket["ship"], ticket["token"])
		session.join(late)
		if not session.run_until(func() -> bool: return late.disconnected):
			problem = "a rejoin after the hold was not refused"
		elif not host.refusals.back().contains("was lost"):
			problem = "a late rejoin was refused as: %s" % host.refusals
	session.stop()
	return problem


## `hash_checks` stays writable as it was before the count moved into
## `NetHashCheck`, so a test can zero it to judge a session with no checks.
func test_the_hash_check_count_can_be_reset() -> String:
	var client: NetClient = NetClient.new(Sim.new(1, 1))
	client.hash_checks = 5
	if client.hash_checks != 5:
		return "hash_checks reads %d after setting 5" % client.hash_checks
	client.hash_checks = 0
	return "" if client.hash_checks == 0 else "hash_checks reads %d after setting 0" % client.hash_checks


func test_the_first_matching_hash_keeps_its_own_tick() -> String:
	var check: NetHashCheck = NetHashCheck.new()
	check.own(60, 7)
	check.host(60, 8)
	check.host(120, 9)
	check.own(180, 3)
	check.own(120, 9)
	check.host(180, 3)
	if check.first_match != 120 or check.matched != 2 or check.desyncs.size() != 1:
		return "first match %d, %d matched, %d desyncs" % [check.first_match, check.matched, check.desyncs.size()]
	return ""
