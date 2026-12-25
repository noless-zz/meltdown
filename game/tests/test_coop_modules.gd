extends RefCounted

## The utility modules a pilot fitted work in a co-op game as they do in solo
## (#2994, CRF-5, CMB-7, MP-2, ARC-2): every headset's sim has each ship's own,
## aim assist bends only its owner's shots, and the wide radar and the mine
## scanner mark only their owner's map. Look-aim is in `test_coop_look_aim`.

const RUN_SEED: int = 2994
const SHIP: String = "res://data/ships/default_ship.json"
const DRONE: String = "res://data/robots/drone.json"
const FLOWN_TICKS: int = 240
const MOST_FRAMES: int = 4000
const HOST_MODULES: Array[String] = ["wide_radar", "aim_assist"]
const JOINER_MODULES: Array[String] = ["mine_scanner", "look_aim"]


func test_every_sim_has_each_ships_own_modules_and_no_hash_differs() -> String:
	var pair: AcceptanceCoopRunPair = _pair(HOST_MODULES, JOINER_MODULES)
	var problem: String = pair.start(RUN_SEED)
	if problem == "":
		problem = _own_modules(pair, "level 1")
	if problem == "":
		problem = _fly(pair)
	if problem == "":
		pair.host.coop_run.escape_for_choice({})
		pair.bot.coop_run.escape_for_choice({})
		var offered: String = pair.host.coop_run.state.offer()[0]
		problem = pair.move_on() if pair.host.coop_run.choose(offered) else "the host's pick was refused"
	if problem == "":
		problem = _own_modules(pair, "level 2")
	pair.stop()
	return problem


func test_only_the_pilot_with_aim_assist_has_shots_that_bend() -> String:
	for owner: int in 2:
		var ships: Array[String] = [_armed([]), _armed([])]
		ships[owner] = _armed([ShipLoadout.AIM_ASSIST_MODULE])
		var bends: Array[float] = []
		var problem: String = _first_shots(ships, bends)
		if problem != "":
			return problem
		if bends[owner] < 1.0 or bends[1 - owner] > 0.01:
			return "with aim assist on ship %d the first shots leave %s degrees off the nose" % [owner, bends]
	return ""


func test_the_radar_and_the_scanner_mark_only_their_owners_map() -> String:
	var pair: AcceptanceCoopRunPair = _pair(["wide_radar"], ["mine_scanner"])
	var problem: String = pair.start(RUN_SEED)
	if problem == "":
		pair.host_session.advance(ShipState.TICK_DT)
		pair.bot_session.advance(ShipState.TICK_DT)
		var host: Vector2i = _mapped(pair.host_session)
		var joiner: Vector2i = _mapped(pair.bot_session)
		var miners: int = MapRouteWiring.trapped_miners(pair.bot_session).size()
		if miners == 0:
			problem = "the level has no miners to scan for"
		elif host.x <= joiner.x or host.y != 0 or joiner.y != miners:
			problem = "boxes and miners marked: host with the radar %s, joiner with the scanner %s, %d miners" % [
				host, joiner, miners]
	pair.stop()
	return problem


## A joiner's session shows ship 0, the host's, until its first tick after the welcome.
func test_a_joiner_waiting_for_the_welcome_does_not_use_the_hosts_modules() -> String:
	var pair: AcceptanceCoopRunPair = _pair(["wide_radar", "mine_scanner"], [])
	var problem: String = pair.start(RUN_SEED)
	if problem == "":
		var shown: Array[String] = pair.bot_session.current_ship().utility_slots
		var waiting: Vector2i = _mapped(pair.bot_session)
		pair.bot_session.advance(ShipState.TICK_DT)
		var plain: Vector2i = _mapped(pair.bot_session)
		if not shown.has("wide_radar"):
			problem = "the joiner's session did not start on the host's ship"
		elif waiting != plain or pair.bot_session.own_ship != 1:
			problem = "on the host's ship the joiner's map marks %s, on the own ship %s" % [waiting, plain]
	pair.stop()
	return problem


static func _pair(host_modules: Array[String], joiner_modules: Array[String]) -> AcceptanceCoopRunPair:
	var pair: AcceptanceCoopRunPair = AcceptanceCoopRunPair.new()
	pair.host_modules = host_modules
	pair.bot_modules = joiner_modules
	return pair


static func _own_modules(pair: AcceptanceCoopRunPair, level: String) -> String:
	var sims: Dictionary[String, Sim] = {"the host's": pair.host.coop.host.sim,
		"the host player's": pair.host.coop.client.sim, "the host player's drawn": pair.host.coop.sim(),
		"the joiner's": pair.bot.coop.client.sim, "the joiner's drawn": pair.bot.coop.sim()}
	for whose: String in sims:
		var ships: Array[ShipState] = sims[whose].ships
		if ships[0].utility_slots != HOST_MODULES or ships[1].utility_slots != JOINER_MODULES:
			return "on %s %s sim has the modules %s and %s" % [level, whose, ships[0].utility_slots,
				ships[1].utility_slots]
	return ""


static func _fly(pair: AcceptanceCoopRunPair) -> String:
	var clients: Array[NetClient] = [pair.host.coop.client, pair.bot.coop.client]
	for frame: int in MOST_FRAMES:
		pair.tick()
		if clients.all(func(client: NetClient) -> bool: return client.sim.tick >= FLOWN_TICKS):
			break
		OS.delay_msec(1)
	for client: NetClient in clients:
		if client.sim.tick < FLOWN_TICKS or client.hash_checks < 2 or not client.desyncs.is_empty():
			return "ship %d flew %d ticks, %d hashes matched, desyncs %s" % [client.own_ship, client.sim.tick,
				client.hash_checks, client.desyncs]
	return ""


## The shipped ship, armed, with `modules`, as a lobby sends it.
static func _armed(modules: Array) -> String:
	var tuning: ShipTuning = LocalSession.load_tuning(SHIP)
	tuning.loadout.utility_ids.assign(modules)
	return ReplayShipLines.ship_text(tuning, tuning.loadout)


## Hosts a game of `ships`, both firing down -z with a drone between their
## noses, and appends each ship's first shot's angle off the nose, in degrees.
static func _first_shots(ships: Array[String], bends: Array[float]) -> String:
	var source: Replay = Replay.new(1, 1)
	source.set_box(Vector3i(-20000, -20000, -60000), Vector3i(20000, 20000, 20000))
	var middle_mm: int = int(CoopStart.SPACING * 500.0)
	source.robots.append(RobotSpawn.new(RobotDef.parse_json(FileAccess.get_file_as_string(DRONE)),
		Vector3i(middle_mm, 0, -25000), Vector3i(0, 0, 1000), null))
	var problems: Array[String] = []
	var header: Replay = CoopLaunch.new(1, 1, ships).header(source, problems)
	if header == null:
		return problems[0]
	var firing: FlowInput = FlowInput.new()
	firing.input.fire_primary = true
	var coop: HostedCoop = HostedCoop.new()
	var problem: String = coop.start(header, firing, [firing] as Array[ShipInputSource])
	var found: Dictionary[int, float] = {}
	var frame: int = 0
	while problem == "" and frame < MOST_FRAMES and (found.size() < 2 or coop.client.hash_checks < 2):
		coop.tick()
		for shot: Projectile in coop.client.sim.projectiles:
			if not found.has(shot.owner_index):
				found[shot.owner_index] = rad_to_deg(shot.velocity.angle_to(Vector3.FORWARD))
		OS.delay_msec(1)
		frame += 1
	if problem == "":
		problem = coop.problems()
	if problem == "" and (found.size() < 2 or coop.client.hash_checks < 2):
		problem = "%d ships fired and %d hashes matched" % [found.size(), coop.client.hash_checks]
	coop.stop()
	if problem == "":
		bends.append_array([found[0], found[1]])
	return problem


## The boxes explored and the miners marked on a new map of `session`; the
## scanner reaches the whole level.
static func _mapped(session: LocalSession) -> Vector2i:
	var rig: Node3D = Node3D.new()
	var hand: Node3D = Node3D.new()
	hand.name = "LeftHand"
	rig.add_child(hand)
	var map: MapWiring = MapWiring.new()
	map.attach(rig, ThumbstickMapping.new())
	map.scanner = MineScanner.new()
	map.scanner.scan_radius_m = 100000.0
	map.update(session, ShipState.TICK_DT)
	var markers: MapMinerMarkers = map.hologram.get_node(MapMinerMarkers.NODE_NAME) as MapMinerMarkers
	var marked: Vector2i = Vector2i(map.explored.explored().size(), markers.marker_count())
	rig.free()
	return marked
