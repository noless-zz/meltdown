extends RefCounted

## A co-op run past its first level (#2413, RUN-1, MP-1, from Noam's headset
## run): a pilot who hosts alone flies level 1, escapes and picks a shaft as
## the escape screen's press does, and flies level 2 through `LevelStart`. On
## level 2 the escape offers the shafts again and leads to level 3 with a new
## seed, and a lost ship brings the pilot home. Before the fix level 2 kept
## the first level's escape and shaft, so its end flew level 2 again forever.

const RUN_SEED: int = 2413
const TICKS: int = 120


func test_level_two_offers_shafts_and_goes_on_to_level_three() -> String:
	var setup: Array = _fly_to_level_two()
	if setup[0] != "":
		return setup[0]
	var station: CoopStation = setup[1]
	var level_start: LevelStart = setup[2]
	var session: LocalSession = setup[3]
	var world: Node3D = setup[4]
	var level_two: CoopFlight = level_start.coop_flown
	var run: CoopRun = level_two.coop_run
	var result: String = ""
	var offer: Array[String] = run.escape_for_choice({})
	if offer.is_empty():
		result = "level 2's escape offered no shafts"
	elif not run.choose(offer[0]):
		result = "the host's pick on level 2 was refused"
	else:
		session.sim.ships[0].escaped = true
		var hub: HubWiring = HubWiring.new()
		if hub.open_after(level_start, session):
			result = "the base opened instead of level 3"
		else:
			level_start.fresh_session(world, ShipInputSource.new(), session)
			var level_three: CoopFlight = level_start.coop_flown
			if level_three == null or level_three.level_index != 2:
				result = "level 2's end flew level index %d" % (level_three.level_index if level_three != null else -1)
			elif level_three.level_seed == level_two.level_seed:
				result = "level 3 flies level 2's seed %d again" % level_two.level_seed
		if hub.panel != null:
			hub.panel.free()
	_stop(station, level_start, world)
	return result


func test_a_ship_lost_on_level_two_brings_the_pilot_home() -> String:
	var setup: Array = _fly_to_level_two()
	if setup[0] != "":
		return setup[0]
	var station: CoopStation = setup[1]
	var level_start: LevelStart = setup[2]
	var session: LocalSession = setup[3]
	var world: Node3D = setup[4]
	var level_two_seed: int = level_start.coop_flown.level_seed
	var hub: HubWiring = HubWiring.new()
	var result: String = ""
	if not hub.open_after(level_start, session) or not hub.is_open():
		level_start.fresh_session(world, ShipInputSource.new(), session)
		result = "the base stayed shut and seed %d flew again (level 2 was %d)" % [
			level_start.coop_flown.level_seed if level_start.coop_flown != null else -1, level_two_seed]
	elif level_start.coop_flown != null:
		result = "the co-op game was not left"
	if hub.panel != null:
		hub.panel.free()
	_stop(station, level_start, world)
	return result


## Hosts alone, launches, flies level 1, escapes it, picks the first shaft and
## flies level 2. Returns [problem, station, level start, level 2's session, world].
func _fly_to_level_two() -> Array:
	var station: CoopStation = CoopStation.new(func() -> String: return _ship())
	station.beacon_address = "127.0.0.1"
	station.beacon_port = 9
	var world: Node3D = Node3D.new()
	var level_start: LevelStart = LevelStart.new()
	level_start.run = RunWiring.new(RUN_SEED)  # The pilot's own run at the base; no profile on disk.
	if station.press(CoopStationRows.HOST) != "":
		return ["the lobby did not open", station, level_start, null, world]
	station.press(CoopStationRows.READY)
	station.press(CoopStationRows.LAUNCH)
	var flight: CoopFlight = station.take_flight()
	if flight == null:
		return ["the launch left no flight: %s" % station.lobby.launch_problem(), station, level_start, null, world]
	flight.start_run(RUN_SEED)  # As the base's launch does for the host.
	level_start.coop = flight
	var first: LocalSession = level_start.fresh_session(world, ShipInputSource.new())
	if level_start.coop_flown == null or flight.coop_run == null:
		return ["level 1 did not fly as a co-op run", station, level_start, null, world]
	_fly(first)
	var offer: Array[String] = flight.coop_run.escape_for_choice({})
	if offer.is_empty() or not flight.coop_run.choose(offer[0]):
		return ["level 1's escape gave no shaft to pick", station, level_start, null, world]
	first.sim.ships[0].escaped = true
	var hub: HubWiring = HubWiring.new()
	var opened: bool = hub.open_after(level_start, first)
	if hub.panel != null:
		hub.panel.free()
	if opened:
		return ["the base opened after level 1's shaft pick", station, level_start, null, world]
	var second: LocalSession = level_start.fresh_session(world, ShipInputSource.new(), first)
	if level_start.coop_flown == null or level_start.coop_flown.level_index != 1:
		return ["level 2 did not fly as the run's second level", station, level_start, null, world]
	_fly(second)
	return ["", station, level_start, second, world]


func _fly(session: LocalSession) -> void:
	for tick: int in TICKS:
		session.advance(ShipState.TICK_DT)
		OS.delay_msec(1)


func _stop(station: CoopStation, level_start: LevelStart, world: Node3D) -> void:
	if level_start.coop_flown != null:
		level_start.coop_flown.stop()
	station.stop()
	world.free()


static func _ship() -> String:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/ships/default_ship.json"))
	var tuning: ShipTuning = ShipTuning.parse_json(JSON.stringify(data))
	return ReplayShipLines.ship_text(tuning, ShipLoadout.from_data({"primary": []}))
