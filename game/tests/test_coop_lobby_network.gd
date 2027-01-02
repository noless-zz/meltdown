extends RefCounted

## The co-op lobby on the network (#2297 part 3, MP-4, MP-5): a host's
## lobby lets joiners in over 127.0.0.1, both ends see the same players and
## ready marks, the launch reaches every joiner, a joiner leaving or the host
## closing is seen by the other end, a full lobby and another build's join
## are refused with the reason, and the host is announced for the network list.

const SHIP_PATH: String = "res://data/ships/default_ship.json"
const TRIES: int = 400


func test_a_joiner_is_let_in_and_both_ends_see_the_same_players() -> String:
	var host: CoopLobbyHost = _host()
	if host == null:
		return "the host could not open"
	var guest: CoopLobbyGuest = _guest(host, "Noa")
	if not _until(host, [guest], func() -> bool: return guest.is_in() and guest.lobby.players.size() == 2):
		return "the joiner was not let in: %s" % guest.problem
	var problem: String = ""
	if host.lobby.describe() != guest.lobby.describe():
		problem = "the host sees\n%s\nthe joiner\n%s" % [host.lobby.describe(), guest.lobby.describe()]
	elif guest.lobby.find(guest.lobby.my_id).name != "Noa 2":
		problem = "a second Noa was named %s" % guest.lobby.find(guest.lobby.my_id).name
	host.stop()
	guest.stop()
	return problem


func test_ready_marks_and_the_launch_reach_both_ends() -> String:
	var host: CoopLobbyHost = _host()
	var guest: CoopLobbyGuest = _guest(host, "Tal")
	_until(host, [guest], func() -> bool: return guest.is_in())
	guest.set_ready(true)
	if not _until(host, [guest], func() -> bool: return host.lobby.find(2) != null and host.lobby.find(2).ready):
		return "the host never saw the joiner ready: %s" % host.lobby.describe()
	host.set_ready(true)
	if not _until(host, [guest], func() -> bool: return guest.lobby.find(1).ready):
		return "the joiner never saw the host ready: %s" % guest.lobby.describe()
	var launched: CoopLaunch = host.launch(41, 42)
	if launched == null:
		return "the host could not launch: %s" % host.lobby.refusal
	if not _until(host, [guest], func() -> bool: return guest.lobby.launched != null):
		return "the launch never reached the joiner"
	var got: CoopLaunch = guest.lobby.launched
	host.stop()
	guest.stop()
	if got.run_seed != 41 or got.level_seed != 42 or got.ships != launched.ships:
		return "the joiner got seeds %d and %d and %d ships" % [got.run_seed, got.level_seed, got.ships.size()]
	return ""


func test_a_joiner_leaving_and_the_host_closing_are_seen() -> String:
	var host: CoopLobbyHost = _host()
	var stays: CoopLobbyGuest = _guest(host, "Tal")
	var goes: CoopLobbyGuest = _guest(host, "Ori")
	_until(host, [stays, goes], func() -> bool: return stays.lobby.players.size() == 3 and goes.is_in())
	goes.stop()
	if not _until(host, [stays], func() -> bool: return stays.lobby.players.size() == 2):
		return "Ori leaving was not seen: %s" % stays.lobby.describe()
	host.stop()
	if not _until(host, [stays], func() -> bool: return stays.problem != ""):
		return "the host closing was not seen"
	return "" if stays.problem == "the host closed the game" else "the joiner was told %s" % stays.problem


func test_a_full_lobby_tells_the_next_joiner() -> String:
	var host: CoopLobbyHost = _host()
	var guests: Array[CoopLobbyGuest] = []
	for index: int in CoopLobby.MAX_PLAYERS - 1:
		guests.append(_guest(host, "Pilot"))
	_until(host, guests, func() -> bool: return host.lobby.players.size() == CoopLobby.MAX_PLAYERS)
	var late: CoopLobbyGuest = _guest(host, "Pilot")
	var all: Array[CoopLobbyGuest] = guests.duplicate()
	all.append(late)
	var told: bool = _until(host, all, func() -> bool: return late.problem != "")
	var problem: String = late.problem
	host.stop()
	for guest: CoopLobbyGuest in all:
		guest.stop()
	if not told or not problem.contains("full"):
		return "the fifth joiner was told '%s'" % problem
	return ""


func test_the_host_is_announced_with_its_lobby_port_and_players() -> String:
	var listener: LanListener = LanListener.new()
	if listener.start(0, "127.0.0.1") != OK:
		return listener.error
	var host: CoopLobbyHost = CoopLobbyHost.new()
	var problem: String = host.start("Noa", _ship(), 0, "127.0.0.1", "127.0.0.1", listener.port())
	if problem != "":
		return problem
	var guest: CoopLobbyGuest = _guest(host, "Tal")
	var now: Array[float] = [0.0]
	var heard: Callable = func() -> bool:
		now[0] += 0.5  # Past the beacon's interval each time, so every poll announces.
		host.poll(now[0])
		listener.poll(now[0])
		var hosts: Array[Dictionary] = listener.hosts()
		return hosts.size() == 1 and int(hosts[0]["players"]) == 2
	if not _until(host, [guest], heard):
		return "the listener heard %s" % [listener.hosts()]
	var listed: Dictionary = listener.hosts()[0]
	host.stop()
	guest.stop()
	listener.stop()
	if listed["name"] != "Noa" or int(listed["port"]) != host.port or not listed["joinable"]:
		return "the host was listed as %s" % listed
	return ""


func test_anything_else_sent_to_the_lobby_is_ignored() -> String:
	var host: CoopLobbyHost = _host()
	var stranger: ENetConnection = ENetConnection.new()
	stranger.create_host(1, 1)
	var peer: ENetPacketPeer = stranger.connect_to_host("127.0.0.1", host.port, 1)
	var sent: bool = false
	for tries: int in TRIES:
		var event: Array = stranger.service(0)
		if event[0] == ENetConnection.EVENT_CONNECT and not sent:
			peer.send(0, PackedByteArray([9, 9, 9]), ENetPacketPeer.FLAG_RELIABLE)
			peer.send(0, CoopLobbyMessages.encode_ready(true), ENetPacketPeer.FLAG_RELIABLE)
			sent = true
		host.poll(0.0)
		OS.delay_msec(2)
	stranger.destroy()
	var players: String = host.lobby.describe()
	host.stop()
	if not sent:
		return "the stranger never connected"
	return "" if players == "1 Noa: not ready" else "the lobby became %s" % players


func test_a_join_from_another_build_is_refused_at_once() -> String:
	for version: int in [CoopLobbyMessages.VERSION - 1, CoopLobbyMessages.VERSION + 1]:
		var problem: String = _join_as_version(version)
		if problem != "":
			return "lobby version %d: %s" % [version, problem]
	return ""


## "" if a join that speaks lobby version `version` is told so and let go.
func _join_as_version(version: int) -> String:
	var host: CoopLobbyHost = _host()
	var stranger: ENetConnection = ENetConnection.new()
	stranger.create_host(1, 1)
	var peer: ENetPacketPeer = stranger.connect_to_host("127.0.0.1", host.port, 1)
	var join: PackedByteArray = CoopLobbyMessages.encode_join("Tal", _ship())
	join[1] = version
	var answer: Dictionary = {}
	var left: bool = false
	for tries: int in TRIES:
		var event: Array = stranger.service(0)
		if event[0] == ENetConnection.EVENT_CONNECT:
			peer.send(0, join, ENetPacketPeer.FLAG_RELIABLE)
		elif event[0] == ENetConnection.EVENT_RECEIVE:
			answer = CoopLobbyMessages.decode(peer.get_packet())
		elif event[0] == ENetConnection.EVENT_DISCONNECT:
			left = true
		host.poll(0.0)
		if left:
			break
		OS.delay_msec(2)
	stranger.destroy()
	var players: String = host.lobby.describe()
	host.stop()
	if int(answer.get("type", -1)) != CoopLobbyMessages.REFUSED or not str(answer.get("reason", "")).contains("version"):
		return "another build's join got %s" % answer
	if not left:
		return "another build's joiner was left connected"
	return "" if players == "1 Noa: not ready" else "the lobby became %s" % players


func test_a_player_leaving_before_their_launch_is_named() -> String:
	var host: CoopLobbyHost = _host()
	var first: CoopLobbyGuest = _guest(host, "Tal")
	var second: CoopLobbyGuest = _guest(host, "Ori")
	var guests: Array[CoopLobbyGuest] = [first, second]
	_until(host, guests, func() -> bool: return first.is_in() and second.is_in())
	for guest: CoopLobbyGuest in guests:
		guest.set_ready(true)
	host.set_ready(true)
	_until(host, guests, func() -> bool: return host.lobby.launch_problem() == "")
	var problem: String = "the host could not launch: %s" % host.lobby.refusal
	if host.launch(41, 42) != null:
		problem = ""
	# Only the host is in the game, so Tal's launch goes and Ori waits a turn.
	if problem == "" and not _polled(host, guests, 1, func() -> bool: return first.lobby.launched != null):
		problem = "Tal's launch never came"
	if problem == "":
		first.move_on()  # As the game does once it has let them in.
		_polled(host, [second], 1, func() -> bool: return host.joiner_count() == 1)
		if host.left_before_launch != "":
			problem = "Tal leaving with a launch read as a drop: %s" % host.left_before_launch
		elif host.lost_on_way(1) or host.holds(1) or not host.holds(2):
			problem = "Tal went on to the game: lost %s, held %s, Ori held %s" % [
				host.lost_on_way(1), host.holds(1), host.holds(2)]
	if problem == "":
		second.stop()
		if not _polled(host, [], 1, func() -> bool: return host.left_before_launch != ""):
			problem = "Ori leaving before the launch was not seen"
		elif host.left_before_launch != "Ori":
			problem = "the drop was named %s" % host.left_before_launch
	host.stop()
	for guest: CoopLobbyGuest in guests:
		guest.stop()
	return problem


## Polls as `_until` does, with `in_game` players already in the game.
func _polled(host: CoopLobbyHost, guests: Array[CoopLobbyGuest], in_game: int, done: Callable) -> bool:
	for tries: int in TRIES:
		host.poll(0.0, in_game)
		for guest: CoopLobbyGuest in guests:
			guest.poll()
		if done.call():
			return true
		OS.delay_msec(2)
	return false


func _host() -> CoopLobbyHost:
	var host: CoopLobbyHost = CoopLobbyHost.new()
	# The beacon goes to this machine's discard port: tests put nothing on the real network.
	return host if host.start("Noa", _ship(), 0, "127.0.0.1", "127.0.0.1", 9) == "" else null


func _guest(host: CoopLobbyHost, name: String) -> CoopLobbyGuest:
	var guest: CoopLobbyGuest = CoopLobbyGuest.new()
	guest.start("127.0.0.1", host.port, name, _ship())
	return guest


## Polls the host and `guests` until `done` holds; false if it never does.
func _until(host: CoopLobbyHost, guests: Array[CoopLobbyGuest], done: Callable) -> bool:
	for tries: int in TRIES:
		host.poll(0.0)
		for guest: CoopLobbyGuest in guests:
			guest.poll()
		if done.call():
			return true
		OS.delay_msec(2)
	return false


func _ship() -> String:
	var tuning: ShipTuning = ShipTuning.parse_json(FileAccess.get_file_as_string(SHIP_PATH))
	return ReplayShipLines.ship_text(tuning, ShipLoadout.from_data({"primary": []}))
