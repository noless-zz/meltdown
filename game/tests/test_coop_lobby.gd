extends RefCounted

## The co-op lobby model (#2296): host and clients agree on the players, the
## launch waits for every ready mark, and every peer starts the same run with
## each ship carrying its own player's fitting.

const SHIP_FILE: String = "res://data/ships/default_ship.json"
const WEAPON_DIR: String = "res://data/weapons"
const LEVEL_SEED: int = 7


func test_host_and_clients_change_the_same_way() -> String:
	var host: CoopLobby = CoopLobby.new()
	var clients: Array[CoopLobby] = [CoopLobby.new(), CoopLobby.new()]
	var noa: int = host.join("Noa", _ship(22.0, "pulse_cannon"))
	var tal: int = host.join("Tal", _ship(24.0, "needle_gun"))
	var problem: String = _sync(host, clients, [tal, 0])
	if problem != "":
		return problem
	var dan: int = host.join("Dan", _ship(26.0, "pulse_cannon"))
	host.set_ready(noa, true)
	host.set_ready(dan, true)
	problem = _sync(host, clients, [tal, dan])
	if problem != "":
		return problem
	host.set_ready(noa, false)
	host.leave(tal)
	problem = _sync(host, clients, [0, dan])
	if problem != "":
		return problem
	if host.describe() != "%d Noa: not ready\n%d Dan: ready" % [noa, dan]:
		return "the lobby ended as:\n%s" % host.describe()
	if clients[1].my_id != dan or clients[0].my_id != 0:
		return "clients learnt ids %d and %d" % [clients[0].my_id, clients[1].my_id]
	return "" if clients[1].find(dan).ship == "" else "a client was sent another player's ship"


func test_launch_waits_for_every_ready_mark() -> String:
	var host: CoopLobby = CoopLobby.new()
	if host.launch(1, LEVEL_SEED) != null or host.refusal != "no one has joined":
		return "an empty lobby launched or said \"%s\"" % host.refusal
	var noa: int = host.join("Noa", _ship(22.0, "pulse_cannon"))
	var tal: int = host.join("Tal", _ship(24.0, "needle_gun"))
	host.set_ready(noa, true)
	if host.launch(1, LEVEL_SEED) != null or host.refusal != "waiting for Tal to be ready":
		return "launched with Tal unready, or said \"%s\"" % host.refusal
	host.set_ready(tal, true)
	host.set_ready(noa, false)
	if host.launch(1, LEVEL_SEED) != null or host.refusal != "waiting for Noa to be ready":
		return "launched after Noa took back the ready mark"
	host.set_ready(noa, true)
	if host.launch(1, LEVEL_SEED) == null:
		return "a ready lobby did not launch: %s" % host.refusal
	if host.join("Late", _ship(20.0, "pulse_cannon")) != 0 or host.set_ready(tal, false) or host.leave(tal):
		return "the lobby changed after launch"
	return ""


func test_fifth_and_bad_joins_are_refused() -> String:
	var host: CoopLobby = CoopLobby.new()
	var ship: String = _ship(22.0, "pulse_cannon")
	for name: String in ["A", "B", "C", "D"]:
		if host.join(name, ship) == 0:
			return "%s could not join: %s" % [name, host.refusal]
	var cases: Dictionary[String, String] = {
		"E": "the lobby is full: 4 players at most",
	}
	for name: String in cases:
		if host.join(name, ship) != 0 or host.refusal != cases[name]:
			return "a fifth player got \"%s\"" % host.refusal
	host.leave(host.players[3].id)
	var refused: Dictionary[String, String] = {
		"  ": "a player needs a name",
		"A": "A is already in the lobby",
	}
	for name: String in refused:
		if host.join(name, ship) != 0 or host.refusal != refused[name]:
			return "joining as '%s' gave \"%s\"" % [name, host.refusal]
	if host.join("E", "weapon primary 9 x {}") != 0 or not host.refusal.begins_with("the fitted ship was refused"):
		return "a broken ship gave \"%s\"" % host.refusal
	return "" if host.players.size() == 3 else "%d players after the refusals" % host.players.size()


func test_every_client_starts_the_same_run_with_its_own_fitting() -> String:
	var host: CoopLobby = CoopLobby.new()
	var speeds: Array[float] = [22.0, 24.0, 26.0]
	var weapons: Array[String] = ["pulse_cannon", "needle_gun", "pulse_cannon"]
	for index: int in speeds.size():
		host.set_ready(host.join("P%d" % index, _ship(speeds[index], weapons[index])), true)
	if host.launch(99, LEVEL_SEED) == null:
		return host.refusal
	var problem: Array[String] = []
	var source: Replay = ServerMain.header_for(LEVEL_SEED, 1, problem)
	if source == null:
		return problem[0]
	var hashes: Array[int] = []
	var peers: Array[CoopLaunch] = [host.launched]
	for _client: int in 2:
		var client: CoopLobby = CoopLobby.new()
		var applied: String = client.apply(host.launch_message())
		if applied != "" or client.launched == null:
			return "a client did not take the launch: %s" % applied
		peers.append(client.launched)
	for launch: CoopLaunch in peers:
		var header: Replay = launch.header(source, problem)
		if header == null:
			return problem[0]
		var sim: Sim = header.run()
		if sim == null or sim.ships.size() != 3 or sim.run_seed != 99:
			return "a peer's header built no three-ship run of seed 99"
		for index: int in 3:
			if not is_equal_approx(sim.ships[index].max_speed, speeds[index]):
				return "ship %d flies at %.1f, not its player's %.1f" % [index, sim.ships[index].max_speed, speeds[index]]
			if sim.ships[index].primary_ids[0] != weapons[index]:
				return "ship %d carries %s, not %s" % [index, sim.ships[index].primary_ids[0], weapons[index]]
		hashes.append(sim.state_hash())
		# The run's own replay carries every fitting too.
		var again: Sim = Replay.from_text(header.to_text()).run()
		if again == null or again.state_hash() != hashes[-1]:
			return "the run's replay text started differently"
	return "" if hashes.count(hashes[0]) == hashes.size() else "tick 0 hashes differ: %s" % [hashes]


func test_messages_round_trip_and_reject_junk() -> String:
	var join: Dictionary = CoopLobbyMessages.decode(CoopLobbyMessages.encode_join("Noa", "tuning {}"))
	if join.get("name") != "Noa" or join.get("ship") != "tuning {}":
		return "JOIN decoded as %s" % join
	if CoopLobbyMessages.decode(CoopLobbyMessages.encode_ready(true)).get("ready") != true:
		return "READY did not round trip"
	var client: CoopLobby = CoopLobby.new()
	client.apply(CoopLobbyMessages.encode_refused("the lobby is full: 4 players at most"))
	if client.refusal != "the lobby is full: 4 players at most":
		return "a refusal reached the client as \"%s\"" % client.refusal
	var launch: PackedByteArray = CoopLobbyMessages.encode_launch(CoopLaunch.new(1, 2, ["a", "b"]))
	var bad: Array[PackedByteArray] = [PackedByteArray(), PackedByteArray([CoopLobbyMessages.STATE, 9]),
		PackedByteArray([77, CoopLobbyMessages.VERSION]), launch.slice(0, launch.size() - 1),
		launch + PackedByteArray([0]), CoopLobbyMessages.encode_join("x", "y").slice(0, 5)]
	for index: int in bad.size():
		if not CoopLobbyMessages.decode(bad[index]).has("error"):
			return "malformed message %d decoded" % index
		if client.apply(bad[index]) == "":
			return "a client took malformed message %d" % index
	return "" if client.apply(CoopLobbyMessages.encode_ready(true)) != "" else "a client took a client's message"


## Every client applies the host's state with its own id.
func _sync(host: CoopLobby, clients: Array[CoopLobby], ids: Array) -> String:
	for index: int in clients.size():
		var problem: String = clients[index].apply(host.state_message(ids[index]))
		if problem != "":
			return problem
		if clients[index].describe() != host.describe():
			return "client %d sees\n%s\nthe host\n%s" % [index, clients[index].describe(), host.describe()]
	return ""


## A fitted ship's text: the ship file with `max_speed` and one primary weapon.
func _ship(max_speed: float, primary: String) -> String:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SHIP_FILE))
	data["max_speed"] = max_speed
	var tuning: ShipTuning = ShipTuning.parse_json(JSON.stringify(data))
	var loadout: ShipLoadout = ShipLoadout.from_data({"primary": [primary]})
	loadout.resolve({primary: FileAccess.get_file_as_string("%s/%s.json" % [WEAPON_DIR, primary])})
	return ReplayShipLines.ship_text(tuning, loadout)
