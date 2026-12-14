extends RefCounted

## The dedicated server (MP-3, #2292): an in-process server with two clients
## runs a generated level for 600 ticks with matching hashes and ends when
## both clients leave and the rejoin hold runs out, which a rejoin restarts
## (#2303); a refused launch ends with its reason and exit code 1;
## and the server path builds no node and touches nothing the headless main
## scene does not already load.
##
## Every loop is bounded by `TIME_LIMIT_MSEC`, so a socket that never delivers
## fails the test instead of hanging the suite.

const SEED: int = 7
const TICKS: int = 600
const TIME_LIMIT_MSEC: int = 20000
const SERVER_FILES: Array[String] = ["res://net/server_options.gd", "res://net/coop_start.gd",
	"res://net/dedicated_server.gd", "res://server_main.gd", "res://net/room_codes.gd",
	"res://net/room_registry.gd", "res://net/room_messages.gd", "res://net/room_service.gd",
	"res://net/room_client.gd"]
## Words that would mean a node, a scene, rendering, sound or a device on the server path.
const SCENE_WORDS: Array[String] = ["Node", "add_child", "get_tree", "RenderingServer",
	"DisplayServer", "AudioServer", "Input.", "XRServer", "Viewport", "Camera3D", "load(\"res://view"]


## Climbs slowly while yawing, so the ships move and turn without racing into a wall.
class SlowPilot:
	extends ShipInputSource

	var _yaw: int = 0

	func _init(yaw: int) -> void:
		_yaw = yaw

	func next_input(_tick: int) -> ShipInput:
		return ShipInput.new(Vector3i(0, 60, -80), Vector3i(0, _yaw, 0))


func _run_until(server: DedicatedServer, clients: Array[NetClient], done: Callable) -> bool:
	var deadline: int = Time.get_ticks_msec() + TIME_LIMIT_MSEC
	while not done.call():
		if Time.get_ticks_msec() > deadline:
			return false
		var progress: int = server.advance()
		for client: NetClient in clients:
			progress += client.poll()
		if progress == 0:
			OS.delay_usec(200)
	return true


func test_two_clients_fly_the_level_for_600_ticks_and_the_server_ends_when_they_leave() -> String:
	var problem: Array[String] = []
	var header: Replay = ServerMain.header_for(SEED, 2, problem)
	if header == null:
		return "no co-op header: %s" % problem
	var server: DedicatedServer = DedicatedServer.new(header, "server-build")
	if server.start(0, "127.0.0.1") != OK:
		return "the server could not start: %s" % server.error
	var clients: Array[NetClient] = [NetClient.new(header.run(), SlowPilot.new(300), "a"),
		NetClient.new(header.run(), SlowPilot.new(-300), "b")]
	var result: String = _fly(server, clients)
	for client: NetClient in clients:
		client.stop()
	server.stop()
	return result


func _fly(server: DedicatedServer, clients: Array[NetClient]) -> String:
	for client: NetClient in clients:
		if client.connect_to(server.port()) != OK:
			return "a client could not connect: %s" % client.error
	if not _run_until(server, clients, func() -> bool:
			return clients[0].sim.tick >= TICKS and clients[1].sim.tick >= TICKS):
		return "600 ticks did not finish (server %d, clients %d and %d, ended '%s')" % [
				server.host.sim.tick, clients[0].sim.tick, clients[1].sim.tick, server.end_reason]
	if server.ended:
		return "the server ended while both clients flew: %s" % server.end_reason
	if server.host.sim.robots.is_empty():
		return "the level has no robots, so it is not the generated level"
	for i: int in clients.size():
		var client: NetClient = clients[i]
		if not client.error.is_empty() or not client.desyncs.is_empty():
			return "client %d: error '%s', desyncs %s" % [i, client.error, client.desyncs]
		if client.hash_checks < TICKS / NetHost.HASH_INTERVAL:
			return "client %d matched only %d hashes" % [i, client.hash_checks]
	clients[0].stop()
	if not _run_until(server, [], func() -> bool: return server.host.left >= 1):
		return "the server did not see the first client leave"
	if server.ended:
		return "the server ended with one client still connected"
	clients[1].stop()
	return _ends_after_the_hold(server)


## With every client gone, the server stays open for `hold_msec` and then ends.
func _ends_after_the_hold(server: DedicatedServer) -> String:
	if not _run_until(server, [], func() -> bool: return server.connected() == 0):
		return "the server did not see every client leave"
	server.advance(server.hold_msec - 1)
	if server.ended:
		return "the server ended before the rejoin hold ran out: %s" % server.end_reason
	server.advance(1)
	if not server.ended:
		return "the server did not end when the rejoin hold ran out"
	if not server.end_reason.begins_with("every player left"):
		return "ended for '%s'" % server.end_reason
	return ""


func test_a_player_who_rejoins_in_time_keeps_the_empty_server_open() -> String:
	var problem: Array[String] = []
	var header: Replay = ServerMain.header_for(SEED, 2, problem)
	if header == null:
		return problem[0]
	var server: DedicatedServer = DedicatedServer.new(header, "test")
	server.hold_msec = 1000
	if server.start(0, "127.0.0.1") != OK:
		return server.error
	var clients: Array[NetClient] = []
	for i: int in 2:
		clients.append(NetClient.new(header.run(), SlowPilot.new(1), "test"))
		clients[i].connect_to(server.port())
	var result: String = ""
	if not _run_until(server, clients, func() -> bool: return clients[0].sim.tick >= 120):
		result = "the two clients did not fly"
	var ship: int = clients[0].own_ship
	var token: int = clients[0].rejoin_token
	for client: NetClient in clients:
		client.stop()
	if result.is_empty() and not _run_until(server, [], func() -> bool: return server.connected() == 0):
		result = "the server did not see both clients leave"
	if result.is_empty():
		server.advance(server.hold_msec - 1)
		var back: NetClient = NetClient.new(header.run(), SlowPilot.new(1), "test")
		back.rejoin_as(ship, token)
		back.connect_to(server.port())
		if not _run_until(server, [back], func() -> bool: return back.rejoined_at >= 0 or server.ended):
			result = "the rejoin never finished"
		elif server.ended:
			result = "the server ended while a player rejoined: %s" % server.end_reason
		back.stop()
	if result.is_empty():
		result = _ends_after_the_hold(server)
	server.stop()
	return result


func test_a_refused_launch_ends_with_its_reason_and_exit_code_1() -> String:
	if ServerMain.from_launch(PackedStringArray(["--seed=3"])) != null:
		return "a launch without --host started a server"
	var refused: ServerMain = ServerMain.from_launch(PackedStringArray(["--host", "--players", "6"]))
	if refused == null or refused.server != null:
		return "a launch with 6 players was not refused"
	if not refused.advance() or refused.exit_code != 1:
		return "the refused launch did not end with exit code 1"
	if refused.log_lines != ["Meltdown server: refused: --players must be from 1 to 4, not 6"]:
		return "logged %s" % [refused.log_lines]
	return ""


func test_the_server_polls_rarely_until_a_player_is_connected() -> String:
	var options: ServerOptions = ServerOptions.parse(PackedStringArray(["--host", "--players", "2"]))
	options.port = 0  # Any free port; the options themselves refuse 0.
	var launched: ServerMain = ServerMain.new()
	launched.start(options, "build", "127.0.0.1")
	if launched.server == null:
		return "the server did not start: %s" % [launched.log_lines]
	var waiting: int = launched.polls_per_second()
	var client: NetClient = NetClient.new(ServerMain.header_for(1, 2).run(), SlowPilot.new(0), "build")
	client.connect_to(launched.server.port())
	var deadline: int = Time.get_ticks_msec() + 3000
	while launched.server.joined() == 0 and Time.get_ticks_msec() < deadline:
		launched.advance()
		client.poll()
		OS.delay_usec(200)
	var flying: int = launched.polls_per_second()
	client.stop()
	launched.server.stop()
	if waiting != ServerMain.IDLE_POLLS_PER_SECOND:
		return "a server with no one connected polls %d times a second" % waiting
	if waiting > 20:
		return "the idle rate %d would keep a small VM busy" % waiting
	return "" if flying == ServerMain.MAX_POLLS_PER_SECOND else "with a player connected it polls %d times a second" % flying


func test_the_server_path_builds_no_node() -> String:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var before: int = tree.root.get_child_count(true) if tree != null else 0
	var options: ServerOptions = ServerOptions.parse(PackedStringArray(["--host", "--players", "1"]))
	options.port = 0  # Any free port; the options themselves refuse 0.
	var launched: ServerMain = ServerMain.new()
	launched.start(options, "build", "127.0.0.1")
	if launched.server == null:
		return "the server did not start: %s" % [launched.log_lines]
	launched.advance()
	var after: int = tree.root.get_child_count(true) if tree != null else 0
	launched.server.stop()
	if after != before:
		return "starting the server added %d node(s)" % (after - before)
	if not launched.log_lines[0].begins_with("Meltdown server: hosting seed 1 for 1 player(s) on UDP port "):
		return "first line '%s'" % launched.log_lines[0]
	for path: String in SERVER_FILES:
		var code: String = _code_of(path)
		for word: String in SCENE_WORDS:
			if code.contains(word):
				return "%s uses %s" % [path, word]
	return _main_returns_before_the_scene()


## The main scene's `_ready` hands over to the server before it starts XR or builds anything.
func _main_returns_before_the_scene() -> String:
	var main: String = FileAccess.get_file_as_string("res://main.gd")
	var ready: int = main.find("func _ready() -> void:")
	var hand_over: int = main.find("if server != null: return", ready)
	var device: int = main.find("MainDevice.start(", ready)
	if ready < 0 or hand_over < 0 or device < 0 or hand_over > device:
		return "main.gd's _ready does not return to the server before MainDevice.start"
	var process: int = main.find("func _process(delta: float) -> void:")
	var served: int = main.find("if server != null:", process)
	var controls: int = main.find("apply_controls(", process)
	if process < 0 or served < 0 or served > controls:
		return "main.gd's _process does not run the server before the controls"
	return ""


## The lines of `path` that are not comments.
func _code_of(path: String) -> String:
	var kept: PackedStringArray = []
	for line: String in FileAccess.get_file_as_string(path).split("\n"):
		if not line.strip_edges().begins_with("#"):
			kept.append(line)
	return "\n".join(kept)
