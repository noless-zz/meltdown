extends RefCounted

## Solo play needs no internet (#1612, PLT-1). The main scene is built as on
## the headset, the update check is let in (a debug headset build is the only
## one that asks) and pointed at an address that cannot answer, and a run is
## launched as the hub's Launch does. The ship then flies a few hundred ticks
## of scripted input, the session's replay flies them again, and the run is
## ended with "Return to base", which saves the profile.
##
## The same flight is flown with the network up (the check answered at once),
## refused (the check fails at once) and silent (the check never answers). Each
## must fly the same ticks on the same frames and end on the same state, so
## nothing in solo play waits on the network or changes with it.

const ScanScript := preload("res://tests/network_object_scan.gd")
const PROFILE_PATH: String = "user://t1612_profile.json"
## RFC 5737 TEST-NET-1: never routed, so nothing could ever answer there.
const UNREACHABLE_URL: String = "https://192.0.2.1/repos/noless-zz/meltdown/releases/tags/main-latest"
const RUN_SEED: int = 1612
const TICKS: int = 300
const FRAME_SECONDS: float = 1.0 / 60.0
const UP: String = "up"
const REFUSED: String = "refused"
const SILENT: String = "silent"

## Each network's flight, flown once for every test in the file.
static var _flown: Dictionary[String, Dictionary] = {}


## Answers at once with a release, as GitHub does when the network is up.
class AnsweringTransport extends UpdateTransport:
	func send(_url: String, _headers: PackedStringArray, _timeout_seconds: float, done: Callable) -> int:
		done.call(HTTPRequest.RESULT_SUCCESS, 200, "{\"body\": \"\", \"assets\": []}")
		return OK


## Fails at once, as a headset with Wi-Fi off does.
class RefusingTransport extends UpdateTransport:
	func send(_url: String, _headers: PackedStringArray, _timeout_seconds: float, done: Callable) -> int:
		done.call(HTTPRequest.RESULT_CANT_CONNECT, 0, "")
		return OK


## Never answers, as an address that swallows packets does until the timeout.
class SilentTransport extends UpdateTransport:
	func send(_url: String, _headers: PackedStringArray, _timeout_seconds: float, _done: Callable) -> int:
		return OK


## Holds a socket, so the scan can be shown to find one.
class SocketHolder extends RefCounted:
	var connection: ENetConnection = ENetConnection.new()


func test_a_solo_run_flies_and_saves_with_the_network_failing() -> String:
	for network: String in [REFUSED, SILENT]:
		var flown: Dictionary = _fly(network)
		var problem: String = str(flown["problem"])
		if problem == "" and int(flown["requests"]) != 1:
			problem = "the start-up check sent %d requests, expected 1" % int(flown["requests"])
		if problem == "" and int(flown["ticks"]) != TICKS:
			problem = "flew %d ticks of %d" % [int(flown["ticks"]), TICKS]
		if problem == "" and not bool(flown["replayed"]):
			problem = "the session's replay did not fly to the same state"
		if problem == "" and (int(flown["started"]) < 1 or int(flown["lost"]) != 1):
			problem = "the saved profile has %d runs started and %d lost, expected at least 1 and 1" % [
				int(flown["started"]), int(flown["lost"])]
		if problem != "":
			return "network %s: %s" % [network, problem]
	return ""


func test_solo_play_creates_no_network_peer() -> String:
	for network: String in [REFUSED, SILENT]:
		var flown: Dictionary = _fly(network)
		if str(flown["problem"]) != "":
			return "network %s: %s" % [network, flown["problem"]]
		var peers: Array[String] = flown["peers"]
		if not peers.is_empty():
			return "network %s: %s" % [network, ", ".join(peers)]
	return ""


## A failing or silent network flies the same ticks on the same frames as a
## working one, from the launch on, and ends on the same state.
func test_nothing_waits_on_the_network() -> String:
	var up: Dictionary = _fly(UP)
	if str(up["problem"]) != "":
		return "network up: %s" % up["problem"]
	var per_frame: Array[int] = up["per_frame"]
	if per_frame.is_empty() or per_frame[0] != 1:
		return "with the network up, the launch frame flew %s ticks" % [per_frame.slice(0, 1)]
	for network: String in [REFUSED, SILENT]:
		var flown: Dictionary = _fly(network)
		if str(flown["problem"]) != "":
			return "network %s: %s" % [network, flown["problem"]]
		var frames: Array[int] = flown["per_frame"]
		for index: int in mini(frames.size(), per_frame.size()):
			if frames[index] != per_frame[index]:
				return "network %s: frame %d flew %d ticks, %d with the network up" % [
					network, index, frames[index], per_frame[index]]
		if frames.size() != per_frame.size():
			return "network %s: %d frames, %d with the network up" % [network, frames.size(), per_frame.size()]
		if int(flown["hash"]) != int(up["hash"]):
			return "network %s: ended on hash %d, %d with the network up" % [
				network, int(flown["hash"]), int(up["hash"])]
	return ""


## The scan finds a socket held by a script variable, and a plain scene has none.
func test_the_scan_finds_a_held_socket() -> String:
	var root: Node = Node.new()
	var holder: Node = Node.new()
	holder.set_script(_holding_script())
	holder.set("held", SocketHolder.new())
	root.add_child(holder)
	var found: Array[String] = ScanScript.find(root)
	var bare: Node = Node.new()
	var plain: Array[String] = ScanScript.find(bare)
	bare.free()
	root.free()
	if found.size() != 1 or not found[0].contains("ENetConnection"):
		return "the scan found %s" % [found]
	if not plain.is_empty():
		return "a plain node holds %s" % [plain]
	return ""


## Builds the main scene, lets the update check in with `network`'s transport,
## launches a run, flies `TICKS` ticks and returns to base. Returns what was
## seen: `problem` ("" when it ran), `requests`, `ticks`, `per_frame` (ticks
## flown by each frame from the launch), `hash`, `replayed`, `started`, `lost`
## (the saved profile's counts) and `peers` (network objects found).
func _fly(network: String) -> Dictionary:
	if not _flown.has(network):
		_flown[network] = _fly_once(network)
	return _flown[network]


func _fly_once(network: String) -> Dictionary:
	_remove_profile()
	var seen: Dictionary = {"problem": "", "requests": 0, "ticks": 0, "per_frame": [] as Array[int],
		"hash": 0, "replayed": false, "started": 0, "lost": 0, "peers": [] as Array[String]}
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	main.get_node("XRRig").call("build")
	main.call("_ready")
	var update: UpdateWiring = main.get("update")
	var request: UpdateRequest = UpdateRequest.new(_unreachable_settings(), _transport(network),
		main.get("build_info"), true)
	update.attach_with(main.get("status_panel"), request)
	# The hub's launch: a new run, its first level flown through `restart_level(true)`.
	var level_start: LevelStart = main.get("level_start")
	var run: RunWiring = level_start.choose(LevelSwitch.RUN_PREFIX + str(RUN_SEED), ProfileStore.new(PROFILE_PATH))
	(main.get("destroyed") as DestroyedWiring).escape.run = run
	main.call("restart_level", true)
	var session: LocalSession = main.get("session")
	if run == null or not run.active() or session.replay == null:
		seen["problem"] = "the run did not launch"
	else:
		_fly_ticks(main, seen)
		session = main.get("session")
		seen["requests"] = request.requests_sent
		seen["ticks"] = session.sim.tick
		seen["hash"] = SimHash.of(session.sim)
		var again: Sim = session.replay.run()
		seen["replayed"] = again != null and SimHash.of(again) == SimHash.of(session.sim)
		seen["peers"] = ScanScript.find(main)
		if not RunLevelEnd.abandon(run):
			seen["problem"] = "Return to base found no run in flight"
		var saved: Profile = ProfileStore.new(PROFILE_PATH).load_profile()
		seen["started"] = saved.stats.runs_started
		seen["lost"] = saved.stats.runs_lost
	main.free()
	_remove_profile()
	return seen


## One frame at a time, as `_process` runs them: the controls (which step the
## update wiring through the menu), then this frame's scripted input, then the
## frame. Stops at `TICKS` ticks or after twice that many frames.
func _fly_ticks(main: Node, seen: Dictionary) -> void:
	var session: LocalSession = main.get("session")
	var input_source: LatestInputSource = main.get("input_source")
	var keyboard: KeyboardSampler = main.get("keyboard")
	var per_frame: Array[int] = seen["per_frame"]
	for frame: int in TICKS * 2:
		if session.sim.tick >= TICKS:
			break
		main.call("apply_controls", keyboard.sample([]))
		input_source.set_input(_scripted_input(frame))
		main.call("advance_frame", FRAME_SECONDS)
		per_frame.append(session.ticks_last_advance)


## Forward with a slow turn, firing every half second.
static func _scripted_input(frame: int) -> ShipInput:
	var input: ShipInput = ShipInput.from_floats(Vector3(0.0, 0.0, -0.6), Vector3(0.0, 0.15, 0.0))
	input.fire_primary = frame % 30 < 3
	return input


static func _transport(network: String) -> UpdateTransport:
	match network:
		UP:
			return AnsweringTransport.new()
		REFUSED:
			return RefusingTransport.new()
	return SilentTransport.new()


static func _unreachable_settings() -> UpdateSettings:
	var settings: UpdateSettings = UpdateSettings.new()
	settings.enabled = true
	settings.url = UNREACHABLE_URL
	settings.timeout_seconds = UpdateSettings.MAX_TIMEOUT_SECONDS
	return settings


static func _holding_script() -> GDScript:
	var script: GDScript = GDScript.new()
	script.source_code = "extends Node\nvar held: Object = null\n"
	script.reload()
	return script


static func _remove_profile() -> void:
	for each: String in [PROFILE_PATH, SafeFileWrite.temp_path(PROFILE_PATH)]:
		if FileAccess.file_exists(each):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(each))
