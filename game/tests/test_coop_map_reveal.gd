extends RefCounted

## A pilot's own Surveyor reveals their own map in co-op (#2995, CRW-1, MAP-1,
## MP-2): two pilots launch from their bases over 127.0.0.1, one with a Surveyor
## and one without, and on the run's first and second level one map is revealed
## and the other is not. Of the crew's benefits in the simulation only each ship's own
## salvage slots (#3250) and the team's seconds of meltdown (#3251) are there, and a
## level whose game would not open gives nothing.

const HOST_SEED: int = 2413
const JOINER_SEED: int = 12345
const TEAM_SEED: int = 2995
const FLOWN_TICKS: int = 130
const TRIES: int = 6000
## A crew with every benefit, and the same crew without its Surveyor.
const WITHOUT: Array[String] = ["shield_tech", "cargo_rigger", "reactor_hand"]
const WITH: Array[String] = ["surveyor", "shield_tech", "cargo_rigger", "reactor_hand"]

var _pilots: Array[CoopBasePilot] = []
## Each pilot's map, wired to their level start as `MainStart` wires it.
var _maps: Array[MapWiring] = []
var _rigs: Array[Node3D] = []


func test_only_the_hosts_surveyor_reveals_only_the_hosts_map() -> String:
	return _fly_two_levels([WITH, WITHOUT])


func test_only_the_joiners_surveyor_reveals_only_the_joiners_map() -> String:
	return _fly_two_levels([WITHOUT, WITH])


func test_a_level_whose_game_would_not_open_reveals_nothing() -> String:
	_seat([WITH])
	var pilot: CoopBasePilot = _pilots[0]
	var level_seed: int = RunWiring.new(TEAM_SEED).state.current_level_seed()
	pilot.level_start.coop = CoopFlight.joining(
		CoopLaunch.new(TEAM_SEED, level_seed, ["no ship"] as Array[String], 3), "127.0.0.1", [])
	var session: LocalSession = pilot.level_start.fresh_session(pilot.world, ShipInputSource.new())
	_maps[0].update(session, ShipState.TICK_DT)
	var problem: String = ""
	if pilot.flight() == null or pilot.flight().end_reason == "" or session.hosted != null:
		problem = "the game opened, or did not end with its reason"
	elif _maps[0].revealed or not pilot.level_start.crew_totals_for(session).is_empty():
		problem = "a level with no game was handed %s" % [pilot.level_start.crew_totals_for(session)]
	_stop()
	return problem


## Flies the team's first two levels with one crew per pilot, host first.
func _fly_two_levels(crews: Array) -> String:
	_seat(crews)
	var problem: String = _launch()
	if problem == "":
		problem = _judge(crews, 0)
	if problem == "":
		problem = _move_on()
	if problem == "":
		problem = _judge(crews, 1)
	_stop()
	return problem


func _seat(crews: Array) -> void:
	for index: int in crews.size():
		var pilot: CoopBasePilot = CoopBasePilot.new([HOST_SEED, JOINER_SEED][index], [TEAM_SEED] as Array[int])
		for role: String in crews[index]:
			pilot.level_start.run.profile.crew.append({Profile.CREW_ID: "own-%s" % role, Profile.CREW_ROLE: role})
		var rig: Node3D = Node3D.new()
		var hand: Node3D = Node3D.new()
		hand.name = "LeftHand"
		rig.add_child(hand)
		var map: MapWiring = MapWiring.new()
		map.attach(rig, ThumbstickMapping.new(), pilot.level_start.crew_totals_for)
		_pilots.append(pilot)
		_maps.append(map)
		_rigs.append(rig)


## Hosts, joins and launches from both bases.
func _launch() -> String:
	var host: CoopStation = _pilots[0].hub.coop
	var joiner: CoopStation = _pilots[1].hub.coop
	if host.press(CoopStationRows.HOST) != "":
		return "the lobby did not open"
	joiner.press("%s127.0.0.1:%d" % [CoopStationRows.JOIN_LAN, host.lobby_host.port])
	if not _until(func() -> bool: return joiner.screen() == CoopStationRows.LOBBY):
		return "the joiner never got in"
	joiner.press(CoopStationRows.READY)
	host.press(CoopStationRows.READY)
	if not _until(func() -> bool: return host.lobby.launch_problem() == ""):
		return "the team was never ready"
	host.press(CoopStationRows.LAUNCH)
	return ""


## Both escape, the host picks a shaft and each goes on as the end screen's press does.
func _move_on() -> String:
	for pilot: CoopBasePilot in _pilots:
		pilot.flight().coop_run.escape_for_choice({})
	var run: CoopRun = _pilots[0].flight().coop_run
	if not run.choose(run.state.offer()[0]):
		return "the host's pick was refused"
	for pilot: CoopBasePilot in _pilots:
		var knows: bool = _until(func() -> bool:
			CoopNextLevel.follow(pilot.flight())
			return CoopNextLevel.of(pilot.flight()) != null)
		if not knows or pilot.hub.open_after(pilot.level_start, pilot.session):
			return "a pilot did not go on to level 2"
		pilot.session = pilot.level_start.fresh_session(pilot.world, ShipInputSource.new(), pilot.session)
	return ""


## "" when, `FLOWN_TICKS` into level `index`, each map is revealed exactly when
## that pilot has a Surveyor, and the game they share has
## only the seconds of a crew for everybody.
func _judge(crews: Array, index: int) -> String:
	if not _until(func() -> bool:
			return _pilots.all(func(pilot: CoopBasePilot) -> bool:
				return pilot.flight() != null and pilot.flight().agreed_sim().tick >= FLOWN_TICKS)):
		return "level %d was not flown for %d ticks" % [index + 1, FLOWN_TICKS]
	for player: int in _pilots.size():
		var pilot: CoopBasePilot = _pilots[player]
		var map: MapWiring = _maps[player]
		var who: String = "level %d, player %d" % [index + 1, player]
		if pilot.flight().level_index != index:
			return "%s flies level index %d" % [who, pilot.flight().level_index]
		var surveyed: bool = (crews[player] as Array[String]).has("surveyor")
		var handed: Dictionary = pilot.level_start.crew_totals_for(pilot.session)
		if handed != ({"map_reveal": 1} if surveyed else {}):
			return "%s was handed %s" % [who, handed]
		var boxes: int = pilot.session.replay.walls().boxes.size()
		if map.revealed != surveyed or (map.start_boxes == boxes) != surveyed:
			return "%s: revealed %s, %d of %d boxes drawn at first" % [who, map.revealed, map.start_boxes, boxes]
		var client: NetClient = pilot.flight().coop.client
		var team: CrewBonus = client.sim.crew  # Both crews have one Reactor Hand (#3251).
		if team == null or team.hold_slots != 0 or team.meltdown_seconds != 5 or client.sim.ships[player].hold_capacity != ShipState.HOLD_CAPACITY + 1:
			return "%s: not just the pilot's own Cargo Rigger and the team's seconds are in the shared game" % who
		if client.hash_checks < 1 or not client.desyncs.is_empty():
			return "%s matched %d hashes, desyncs %s" % [who, client.hash_checks, client.desyncs]
	return ""


func _until(done: Callable) -> bool:
	for tries: int in TRIES:
		if done.call():
			return true
		for player: int in _pilots.size():
			_pilots[player].step()
			_maps[player].update(_pilots[player].session, ShipState.TICK_DT)
		OS.delay_msec(1)
	return false


func _stop() -> void:
	for pilot: CoopBasePilot in _pilots:
		pilot.stop()
	for rig: Node3D in _rigs:
		rig.free()
	_pilots.clear()
	_maps.clear()
	_rigs.clear()
