extends RefCounted

## Host loss in co-op (#2304, MP-8): every client pauses within the limit and
## says why, saves what was banked so far to its own profile and goes back to
## the base, and a host that comes back afterwards gets nothing saved twice.
## The host and clients play over real ENet sockets on 127.0.0.1; every wait
## is bounded so a socket that never delivers fails instead of hanging.

const SHIP: String = "res://data/ships/default_ship.json"
const SEED: int = 2304
const RUN_SEED: int = 4032
const TIME_LIMIT_MSEC: int = 10000
## A little over the silence that `data/coop/host_silence.json` allows (#2930).
const PAUSE_LIMIT_MSEC: int = 6500
const STEP_MSEC: int = 16
## Lobby ids: the host is 1, the two clients 2 and 3.
const IDS: Array[int] = [2, 3]
const PATHS: Array[String] = ["user://test_coop_host_loss_2.json", "user://test_coop_host_loss_3.json"]


func test_every_client_pauses_within_the_limit_when_the_host_freezes() -> String:
	var game: Dictionary = _play()
	if game.has("error"):
		return game["error"]
	var clients: Array[NetClient] = game["clients"]
	var losses: Array[CoopHostLoss] = game["losses"]
	# The host stops being polled, as a crashed or frozen host would: no
	# disconnect reaches the clients, only silence.
	var now: int = game["now"]
	var frozen_at: int = now
	while now - frozen_at <= PAUSE_LIMIT_MSEC:
		now += STEP_MSEC
		for index: int in clients.size():
			clients[index].poll()
			losses[index].poll(clients[index], now)
		if losses.all(func(loss: CoopHostLoss) -> bool: return loss.paused):
			break
	var problem: String = _cleanup(game)
	if problem != "":
		return problem
	for index: int in losses.size():
		var loss: CoopHostLoss = losses[index]
		if not loss.paused:
			return "client %d was not paused %d ms after the host froze" % [IDS[index], PAUSE_LIMIT_MSEC]
		if not loss.reason.begins_with(CoopHostLoss.REASON_PREFIX) or not loss.reason.contains("stopped answering"):
			return "client %d shows '%s'" % [IDS[index], loss.reason]
	return ""


func test_every_client_pauses_when_the_host_leaves() -> String:
	var game: Dictionary = _play()
	if game.has("error"):
		return game["error"]
	var host: NetHost = game["host"]
	var clients: Array[NetClient] = game["clients"]
	var losses: Array[CoopHostLoss] = game["losses"]
	host.stop()
	var deadline: int = Time.get_ticks_msec() + PAUSE_LIMIT_MSEC
	while not losses.all(func(loss: CoopHostLoss) -> bool: return loss.paused):
		if Time.get_ticks_msec() > deadline:
			break
		for index: int in clients.size():
			clients[index].poll()
			losses[index].poll(clients[index], Time.get_ticks_msec())
		OS.delay_usec(200)
	var problem: String = _cleanup(game)
	if problem != "":
		return problem
	for index: int in losses.size():
		if not losses[index].paused or not losses[index].reason.contains("left the game"):
			return "client %d: paused %s, '%s'" % [IDS[index], losses[index].paused, losses[index].reason]
	return ""


func test_each_client_saves_what_was_banked_and_goes_back_to_base() -> String:
	var game: Dictionary = _play()
	if game.has("error"):
		return game["error"]
	var losses: Array[CoopHostLoss] = game["losses"]
	_freeze(game)
	var saved: Array[Profile] = []
	for path: String in PATHS:
		saved.append(ProfileStore.new(path).load_profile())
	var problem: String = _cleanup(game)
	if problem != "":
		return problem
	for index: int in losses.size():
		var loss: CoopHostLoss = losses[index]
		if not loss.back_to_base or loss.saves != 1 or loss.error != "":
			return "client %d: back to base %s, %d saves, '%s'" % [IDS[index], loss.back_to_base, loss.saves, loss.error]
	# Client 2 was in both escapes; client 3 left after the first.
	if saved[0].count_of("scrap_plate") != 5 + 3 or saved[0].count_of("coil") != 1 or saved[0].crew.size() != 3:
		return "client 2 saved %s and %d crew" % [saved[0].banked, saved[0].crew.size()]
	if saved[1].count_of("scrap_plate") != 3 or saved[1].count_of("coil") != 0 or saved[1].crew.size() != 1:
		return "client 3 saved %s and %d crew" % [saved[1].banked, saved[1].crew.size()]
	return ""


func test_nothing_is_saved_twice_when_the_host_comes_back() -> String:
	var game: Dictionary = _play()
	if game.has("error"):
		return game["error"]
	var host: NetHost = game["host"]
	var clients: Array[NetClient] = game["clients"]
	var losses: Array[CoopHostLoss] = game["losses"]
	var now: int = _freeze(game)
	var before: String = FileAccess.get_file_as_string(PATHS[0])
	# The host wakes up, carries on and sends its final results.
	var final: CoopResults = _results()
	final.record_escape(2, {"scrap_plate": 9}, 2, [1, 2, 3])
	var late: String = losses[0].take_results(final.message())
	for _round: int in 50:
		host.poll(1000 / NetMeter.TICKS_PER_SECOND)
		now += STEP_MSEC
		for index: int in clients.size():
			clients[index].poll()
			losses[index].poll(clients[index], now)
		OS.delay_usec(200)
	var finished_again: bool = losses[0].finish()
	var after: String = FileAccess.get_file_as_string(PATHS[0])
	var problem: String = _cleanup(game)
	if problem != "":
		return problem
	if late == "":
		return "results from a host that came back were taken after the end"
	if finished_again or losses[0].saves != 1:
		return "the run ended again: finish %s, %d saves" % [finished_again, losses[0].saves]
	return "" if after == before else "the profile changed after the host came back"


func test_a_playing_host_is_never_taken_for_lost() -> String:
	var game: Dictionary = _play()
	if game.has("error"):
		return game["error"]
	var host: NetHost = game["host"]
	var clients: Array[NetClient] = game["clients"]
	var losses: Array[CoopHostLoss] = game["losses"]
	var target: int = clients[0].sim.tick + 300
	var deadline: int = Time.get_ticks_msec() + TIME_LIMIT_MSEC
	while clients.any(func(client: NetClient) -> bool: return client.sim.tick < target):
		if Time.get_ticks_msec() > deadline:
			break
		host.poll(1000 / NetMeter.TICKS_PER_SECOND)
		for index: int in clients.size():
			clients[index].poll()
			losses[index].poll(clients[index], Time.get_ticks_msec())
		OS.delay_usec(200)
	var problem: String = _cleanup(game)
	if problem != "":
		return problem
	if clients.any(func(client: NetClient) -> bool: return client.sim.tick < target):
		return "the clients did not reach tick %d in time" % target
	for loss: CoopHostLoss in losses:
		if loss.paused or loss.saves != 0:
			return "a playing host was taken for lost: '%s'" % loss.reason
	return ""


func test_an_unreadable_profile_is_not_overwritten() -> String:
	var path: String = PATHS[0]
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string("{ not json")
	file.close()
	var loss: CoopHostLoss = CoopHostLoss.new(ProfileStore.new(path), _roles(), IDS[0])
	loss.take_results(_results().message())
	loss.finish()
	var text: String = FileAccess.get_file_as_string(path)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	if text != "{ not json" or loss.saves != 0 or loss.error == "" or not loss.back_to_base:
		return "saves %d, error '%s', file '%s'" % [loss.saves, loss.error, text]
	return ""


## Results after two escapes: both clients in the first, client 2 in the second.
func _results() -> CoopResults:
	var results: CoopResults = CoopResults.new(RUN_SEED)
	results.record_escape(0, {"scrap_plate": 3}, 1, [1, 2, 3])
	results.record_escape(1, {"scrap_plate": 5, "coil": 1}, 2, [1, 2])
	return results


func _roles() -> CrewRoles:
	return CrewRoles.parse_json(FileAccess.get_file_as_string(CrewRoles.ROLES_FILE))


func _sim() -> Sim:
	var sim: Sim = Sim.new(SEED, 2)
	sim.equip(LocalSession.load_tuning(SHIP).loadout)
	return sim


## A host and two clients 120 ticks into a run, each client holding the
## results after two escapes. Returns {"host", "clients", "losses", "now"} or
## {"error"}.
func _play() -> Dictionary:
	for path: String in PATHS:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var host: NetHost = NetHost.new(_sim(), "host-build")
	if host.start() != OK:
		return {"error": "the host did not start"}
	var clients: Array[NetClient] = []
	var losses: Array[CoopHostLoss] = []
	for index: int in IDS.size():
		var client: NetClient = NetClient.new(_sim(), null, "host-build")
		if client.connect_to(host.port) != OK:
			host.stop()
			return {"error": "client %d could not connect: %s" % [IDS[index], client.error]}
		clients.append(client)
		losses.append(CoopHostLoss.new(ProfileStore.new(PATHS[index]), _roles(), IDS[index]))
	var game: Dictionary = {"host": host, "clients": clients, "losses": losses}
	var deadline: int = Time.get_ticks_msec() + TIME_LIMIT_MSEC
	var started: bool = false
	while clients.any(func(client: NetClient) -> bool: return client.sim.tick < 120):
		if Time.get_ticks_msec() > deadline:
			_cleanup(game)
			return {"error": "the clients did not reach tick 120 in time"}
		host.poll(1000 / NetMeter.TICKS_PER_SECOND)
		for index: int in clients.size():
			clients[index].poll()
			if not started and clients.all(func(c: NetClient) -> bool: return c.accepted):
				started = true
				for at: int in losses.size():
					losses[at].start(clients[at], Time.get_ticks_msec())
			if started:
				losses[index].poll(clients[index], Time.get_ticks_msec())
		OS.delay_usec(200)
	for loss: CoopHostLoss in losses:
		var problem: String = loss.take_results(_results().message())
		if problem != "":
			_cleanup(game)
			return {"error": problem}
	game["now"] = Time.get_ticks_msec()
	return game


## Freezes the host and polls the clients until both have ended; returns the
## clock then.
func _freeze(game: Dictionary) -> int:
	var clients: Array[NetClient] = game["clients"]
	var losses: Array[CoopHostLoss] = game["losses"]
	var now: int = game["now"]
	for _step: int in PAUSE_LIMIT_MSEC / STEP_MSEC + 1:
		now += STEP_MSEC
		for index: int in clients.size():
			clients[index].poll()
			losses[index].poll(clients[index], now)
	return now


## Stops everything and removes the test profiles. Returns "" always; a string
## so callers can treat it like a check.
func _cleanup(game: Dictionary) -> String:
	for client: NetClient in game["clients"]:
		client.stop()
	(game["host"] as NetHost).stop()
	for path: String in PATHS:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	return ""
