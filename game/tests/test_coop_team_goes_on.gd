extends RefCounted

## A co-op team goes on to the run's next level with the players who are there
## (#2957, MP-8, MP-1, COOP-4, RUN-1). Over 127.0.0.1: a dropped player is not
## waited for, a slow one only for the time in `data/coop/next_level.json`,
## everyone keeps the ship they flew, and a missing player's ship does not keep
## the level from ending.

const RUN_SEED: int = 2957
const TIME_LIMIT_MSEC: int = 20000
## A dead reactor with five seconds of meltdown and its exit at ship 0's start.
const REACTOR_JSON: String = '{"position": [0, 0, -60], "radius": 2, "hull": 8,' \
	+ ' "meltdown_seconds": 5, "exit_radius": 3}'


func test_with_the_joiner_gone_the_host_flies_level_two_at_once() -> String:
	var team: CoopTeamFlights = CoopTeamFlights.new()
	var problem: String = team.start(2, RUN_SEED)
	if problem == "":
		problem = team.drop(1)
	if problem == "":
		problem = team.pick_and_move_on()
	if problem == "":
		team.tick()
		var host: CoopFlight = team.flights[0]
		if host.coop.waiting() or host.coop.handoff != null:
			problem = "the host still waits for the player who dropped"
		elif host.level_index != 1 or not host.coop.host.slots.is_empty(1):
			problem = "level %d flies with ship 1 not dropped" % host.level_index
		elif host.ended_early(0) or host.ended_early(CoopFlight.NEXT_WAIT_MSEC * 2):
			problem = "the run ended: %s" % host.end_reason
	if problem == "":
		problem = team.fly_in_step(300)
	if problem == "" and team.flights[0].coop.others.dropped() != [true]:
		problem = "the missing pilot is not marked as dropped"
	team.stop()
	return problem


func test_with_ship_one_gone_ships_zero_and_two_fly_on_in_step() -> String:
	var team: CoopTeamFlights = CoopTeamFlights.new()
	var problem: String = team.start(3, RUN_SEED)
	if problem == "":
		problem = team.drop(1)
	if problem == "":
		problem = team.pick_and_move_on()
	if problem == "":
		problem = team.bring(2)
	if problem == "":
		problem = team.fly_in_step(600)
	if problem == "" and team.flights[0].coop.client.own_ship != 0:
		problem = "the host flies ship %d" % team.flights[0].coop.client.own_ship
	team.stop()
	return problem


## Ship 2's player is there first; ship 1's comes in time, then too late.
func test_a_slow_player_keeps_their_ship_and_does_not_end_the_run() -> String:
	var problem: String = _slow_player(false)
	return problem if problem != "" else _slow_player(true)


func _slow_player(too_late: bool) -> String:
	var team: CoopTeamFlights = CoopTeamFlights.new()
	var problem: String = team.start(3, RUN_SEED)
	if problem == "":
		problem = team.pick_and_move_on()
	if problem == "":
		problem = team.bring(2)
	var host: CoopFlight = team.flights[0]
	if problem == "" and not host.coop.waiting():
		problem = "the game started without waiting for ship 1"
	if problem == "" and too_late:
		# Two more seconds: flying out the shipped 30 s would take the suite half a minute.
		host.coop.handoff.arrive_msec = host.coop.handoff.waited_msec + 2000
		var ticks: int = 0
		while host.coop.waiting() and ticks < 10000:
			team.tick()
			ticks += 1
		if absi(ticks - 2 * NetMeter.TICKS_PER_SECOND) > 1:
			problem = "the host waited %d ticks for ship 1" % ticks
		elif host.coop.host.error != "" or host.ended_early(0):
			problem = "ship 1 missing ended the run: %s %s" % [host.coop.host.error, host.end_reason]
		elif not host.coop.host.slots.is_empty(1) or host.coop.host.client_count() != 2:
			problem = "ship 1 does not count as dropped"
		else:
			team.idle.append(1)
			problem = team.fly_in_step(120)
			team.idle.clear()
	if problem == "":
		problem = team.bring(1)
	if problem == "":
		problem = team.fly_in_step(120)
	if problem == "" and host.coop.host.slots.is_empty(1):
		problem = "ship 1 still counts as dropped with its player back"
	team.stop()
	return "" if problem == "" else "%s: %s" % ["too late" if too_late else "slow", problem]


## Ship 1's player takes their ship on level 2 and is gone again before ship 2's
## comes, so the drop falls before the start (#2967, #3006).
func test_a_player_who_drops_again_before_the_start_does_not_end_the_run() -> String:
	var team: CoopTeamFlights = CoopTeamFlights.new()
	var problem: String = team.start(3, RUN_SEED)
	if problem == "":
		problem = team.pick_and_move_on()
	if problem == "":
		problem = team.bring(1)
	var host: CoopFlight = team.flights[0]
	if problem == "" and not host.coop.waiting():
		problem = "the game started before ship 2 came, so no drop can fall before the start"
	if problem == "":
		problem = team.drop(1)
	if problem == "" and (host.coop.host.error != "" or host.ended_early(0)):
		problem = "the drop ended the run: %s %s" % [host.coop.host.error, host.end_reason]
	if problem == "":
		problem = team.bring(2)
	if problem == "":
		# Not the shipped 30 s, which would only make the suite slower.
		host.coop.handoff.arrive_msec = host.coop.handoff.waited_msec + 500
		problem = team.fly_in_step(120)
	if problem == "" and not host.coop.host.slots.is_empty(1):
		problem = "ship 1 does not count as dropped"
	team.stop()
	return problem


func test_a_missing_players_ship_does_not_keep_the_level_from_ending() -> String:
	var host: NetHost = NetHost.new(_meltdown_sim())
	var before: NetSlots = NetSlots.new(2)
	host.door.keep_seats(before)
	var problem: String = "" if host.start() == OK else host.error
	var client: NetClient = NetClient.new(_meltdown_sim())
	client.rejoin_as(0, before.token(0), false)
	client.connect_to(host.port)
	if problem == "" and not _run(host, [client], func() -> bool: return client.own_ship == 0):
		problem = "the player was not let in: %s" % client.refusal
	host.door.start_without_missing()
	if problem == "" and not _run(host, [client], func() -> bool: return client.hash_checks >= 1):
		problem = "the game did not go on: %s %s" % [host.error, client.error]
	if problem == "" and (host.sim.outcome() != ExitRule.Outcome.ESCAPED
			or client.sim.outcome() != ExitRule.Outcome.ESCAPED):
		problem = "with ship 0 out and ship 1 missing the level still runs"
	if problem == "" and (not client.desyncs.is_empty() or client.sim.reactor.meltdown_ticks_left < 290):
		problem = "the level ended with %d ticks left, desyncs %s" % [
			client.sim.reactor.meltdown_ticks_left, client.desyncs]
	client.stop()
	host.stop()
	return problem


func test_a_player_who_is_there_and_still_flies_keeps_the_level_going() -> String:
	var host: NetHost = NetHost.new(_meltdown_sim())
	var problem: String = "" if host.start() == OK else host.error
	var clients: Array[NetClient] = [NetClient.new(_meltdown_sim()), NetClient.new(_meltdown_sim())]
	for client: NetClient in clients:
		client.connect_to(host.port)
	if problem == "" and not _run(host, clients, func() -> bool: return clients[0].hash_checks >= 1):
		problem = "the game did not start: %s" % host.error
	if problem == "" and (not host.sim.ships[0].escaped or host.sim.outcome() != ExitRule.Outcome.RUNNING):
		problem = "the level ended with ship 1's player still flying"
	for client: NetClient in clients:
		client.stop()
	host.stop()
	return problem


func test_the_wait_is_data_and_a_bad_file_is_refused() -> String:
	if CoopHandoff.parse(FileAccess.get_file_as_string(CoopHandoff.FILE)) != 30000:
		return "the shipped wait is not 30 s"
	for bad: String in ["", "[]", "{}", '{"arrive_msec": 0}', '{"arrive_msec": true}', '{"arrive_msec": 1.5}',
			'{"arrive_msec": 120001}', '{"arrive_msec": 9, "more": 1}']:
		if CoopHandoff.parse(bad) != -1:
			return "%s was read as a wait" % bad
	return ""


## Two ships in a mine whose reactor is dead: ship 0 is in the exit, ship 1 is not.
static func _meltdown_sim() -> Sim:
	var sim: Sim = Sim.new(RUN_SEED, 2, BoxBounds.new(Vector3(-20, -10, -100), Vector3(20, 10, 2)))
	sim.set_start_pose(0, Vector3.ZERO, Basis.IDENTITY)
	sim.set_start_pose(1, Vector3(10, 0, 0), Basis.IDENTITY)
	sim.set_reactor(ReactorState.parse_json(REACTOR_JSON))
	sim.reactor.apply_damage(8.0)
	return sim


static func _run(host: NetHost, clients: Array[NetClient], done: Callable) -> bool:
	var deadline: int = Time.get_ticks_msec() + TIME_LIMIT_MSEC
	while not done.call():
		if Time.get_ticks_msec() > deadline:
			return false
		host.poll(1)
		for client: NetClient in clients:
			client.poll()
		OS.delay_usec(100)
	return true
