extends RefCounted

## Friendly fire flown over 127.0.0.1 (#2744, MP-1, MP-2, CMB-1, AUD-1): a host
## and a joiner launch from a real lobby, each builds its game from the launch
## it holds, and the joiner fires one shot at the host's ship ahead of it. Off,
## the shot passes through and strikes the far wall; on, it hits, only the host
## feels it, and each headset hears it once, as a hit and never also as a wall.
## Either way every state hash matches. Each headset is flown and heard as in
## `test_coop_flow_ship_sounds.gd`.

const Flow: GDScript = preload("res://tests/test_coop_flow_ship_sounds.gd")
const SEED: int = 2744
## The joiner at the origin; the host ahead of it, both facing the far wall.
const HOST_AT: Vector3 = Vector3(0, 0, -10)
const FIRE_TICK: int = 60
const FLOWN_TICKS: int = 300
const MOST_FRAMES: int = 3000


## Holds still and pulls the trigger for one tick, `at`; -1 for never.
class OneShot extends ShipInputSource:
	var at: int = -1

	func _init(p_at: int) -> void:
		at = p_at

	func next_input(tick: int) -> ShipInput:
		return ShipInput.new(Vector3i.ZERO, Vector3i.ZERO, false, false, tick == at)


## What one headset heard and felt.
class Heard:
	var hits: int = 0
	var knocks: int = 0
	var felt: int = 0
	var flash: HitFlash = HitFlash.load_file()

	func take(side: RefCounted) -> void:
		var session: LocalSession = side.session
		var ship: ShipState = session.current_ship()
		felt += flash.feed(session.frame_events(), session.own_ship, ship.orientation, ship.shield, ship.hull).size()
		if session.ticks_last_advance == 0:
			return  # No tick, so the cues are still the last frame's.
		for hit: SoundCueHit in side.sound.sound_cues.last_hits:
			hits += 1 if hit.cue == "SHIP_HIT" else 0
			knocks += 1 if hit.cue.begins_with("BOLT_IMPACT") else 0

	func _to_string() -> String:
		return "%d hits and %d knocks heard, %d hits felt" % [hits, knocks, felt]


func test_off_the_joiners_shot_passes_through_the_host() -> String:
	var heard: Array[Heard] = [Heard.new(), Heard.new()]
	var damage: Array[float] = [0.0, 0.0]
	var problem: String = _fly(false, heard, damage)
	if problem != "":
		return problem
	if damage != [0.0, 0.0]:
		return "the ships took %s" % [damage]
	for side: Heard in heard:
		if side.hits != 0 or side.felt != 0 or side.knocks != 1:
			return "host: %s; joiner: %s; want one knock on the wall each" % heard
	return ""


func test_on_it_hits_the_host_who_alone_feels_it_and_it_sounds_once() -> String:
	var heard: Array[Heard] = [Heard.new(), Heard.new()]
	var damage: Array[float] = [0.0, 0.0]
	var problem: String = _fly(true, heard, damage)
	if problem != "":
		return problem
	if not damage[0] > 0.0 or damage[1] != 0.0:
		return "the host took %.1f, the joiner %.1f" % damage
	if heard[0].felt != 1 or heard[1].felt != 0:
		return "host: %s; joiner: %s; want it felt by the host alone" % heard
	for side: Heard in heard:
		if side.hits != 1 or side.knocks != 0:
			return "host: %s; joiner: %s; want one hit and no knock each" % heard
	return ""


## Launches with friendly fire `on` and flies both headsets; `damage` gets the
## most each ship was down in the agreed game (its shield grows back). "" or why it went wrong.
static func _fly(on: bool, heard: Array[Heard], damage: Array[float]) -> String:
	var launches: Array[CoopLaunch] = []
	var problem: String = _launch(on, launches)
	if problem != "":
		return problem
	var headers: Array[Replay] = []
	for launch: CoopLaunch in launches:
		var refused: Array[String] = []
		var header: Replay = launch.header(_level(), refused)
		if header == null:
			return refused[0]
		header.set_start_pose(1, Vector3.ZERO, Vector3.FORWARD)
		headers.append(header)
	var host: HostedCoop = HostedCoop.new()
	var joiner: HostedCoop = HostedCoop.new()
	problem = host.open(headers[0], OneShot.new(-1), "127.0.0.1")
	if problem == "":
		problem = joiner.join(headers[1], OneShot.new(FIRE_TICK), "127.0.0.1", host.port())
	var sides: Array[Flow.Headset] = [Flow.Headset.new("host", host), Flow.Headset.new("joiner", joiner)]
	if problem == "":
		problem = Flow._start(sides)
	if problem == "":
		problem = _fly_on(sides, heard, damage)
	for side: Flow.Headset in sides:
		side.stop()
	joiner.stop()
	host.stop()
	return problem


static func _fly_on(sides: Array[Flow.Headset], heard: Array[Heard], damage: Array[float]) -> String:
	for frame: int in MOST_FRAMES:
		for index: int in sides.size():
			var side: Flow.Headset = sides[index]
			side.session.advance(ShipState.TICK_DT)
			side.sound.update_music(side.session, false, ShipState.TICK_DT)
			side.sound.feed(side.session)
			heard[index].take(side)
			var agreed: ShipState = sides[1].coop.client.sim.ships[index]
			damage[index] = maxf(damage[index], agreed.max_shield + agreed.max_hull - agreed.shield - agreed.hull)
		if sides.all(func(side: Flow.Headset) -> bool: return side.coop.client.sim.tick >= FLOWN_TICKS):
			break
		OS.delay_msec(1)
	for side: Flow.Headset in sides:
		var client: NetClient = side.coop.client
		if client.sim.tick < FLOWN_TICKS or client.hash_checks == 0 or not client.desyncs.is_empty():
			return "the %s flew %d ticks, %d hashes matched, desyncs %s" % [side.label, client.sim.tick,
				client.hash_checks, client.desyncs]
	return ""


## The launch as the host holds it and as it reached the joiner, from a lobby
## where the host set friendly fire `on`.
static func _launch(on: bool, launches: Array[CoopLaunch]) -> String:
	var host: CoopLobbyHost = CoopLobbyHost.new()
	var guest: CoopLobbyGuest = CoopLobbyGuest.new()
	var problem: String = host.start("Noa", _ship(), 0, "127.0.0.1", "127.0.0.1", 9)
	if problem == "":
		problem = guest.start("127.0.0.1", host.port, "Tal", _ship())
	if problem == "" and not _until(host, guest, func() -> bool: return guest.is_in()):
		problem = "the joiner never got in"
	if problem == "":
		host.set_friendly_fire(on)
		host.set_ready(true)
		guest.set_ready(true)
		if not _until(host, guest, func() -> bool: return host.lobby.launch_problem() == ""):
			problem = host.lobby.launch_problem()
		elif host.launch(SEED, SEED) == null:
			problem = host.lobby.refusal
		elif not _until(host, guest, func() -> bool: return guest.lobby.launched != null):
			problem = "the launch never reached the joiner"
	if problem == "":
		launches.assign([host.lobby.launched, guest.lobby.launched])
	guest.stop()
	host.stop()
	return problem


static func _until(host: CoopLobbyHost, guest: CoopLobbyGuest, done: Callable) -> bool:
	for tries: int in 3000:
		host.poll(tries * 0.001)
		guest.poll()
		if done.call():
			return true
		OS.delay_msec(1)
	return false


## A bare box for one ship, the host's.
static func _level() -> Replay:
	var level: Replay = Replay.new(SEED, 1)
	level.set_box(Flow.ROOM_MIN_MM, Flow.ROOM_MAX_MM)
	level.set_start_pose(0, HOST_AT, Vector3.FORWARD)
	return level


static func _ship() -> String:
	var tuning: ShipTuning = ShipTuning.parse_json(FileAccess.get_file_as_string(Flow.DEFAULT_SHIP))
	var loadout: ShipLoadout = ShipLoadout.from_data({"primary": ["pulse_cannon"]})
	loadout.resolve({"pulse_cannon": FileAccess.get_file_as_string(Flow.WEAPON_DIR + "pulse_cannon.json")})
	return ReplayShipLines.ship_text(tuning, loadout)
