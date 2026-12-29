extends RefCounted

## The end of a co-op level flown from the base (#2297, COOP-5, MP-2): the
## base opens again on the run as it was, and what the crew carried out is in
## this pilot's profile on disk. The run's own level and seed are untouched.
## A lost host (MP-8) brings the pilot home too, with the reason on the
## Co-op station and nothing banked.

const RUN_SEED: int = 12345
const PROFILE_PATH: String = "user://t2297_coop_level_end.json"


func test_the_level_end_banks_saves_and_opens_the_base_on_the_run() -> String:
	_clean()
	var level_start: LevelStart = LevelStart.new()
	level_start.run = RunWiring.new(RUN_SEED, ProfileStore.new(PROFILE_PATH))
	var run_source: String = level_start.run.level_source()
	var flight: CoopFlight = CoopFlight.new()
	flight.run_seed = 2297
	flight.level_seed = 7
	level_start.coop_flown = flight
	level_start.source = flight.level_path()
	var session: LocalSession = LocalSession.for_level(LevelSwitch.load_level(flight.level_path()))
	session.sim.ships[0].escaped = true
	session.sim.collected = {"scrap_alloy": 4}
	var hub: HubWiring = HubWiring.new()
	var opened: bool = hub.open_after(level_start, session)
	var result: String = ""
	if not opened or not hub.is_open():
		result = "the base did not open after the co-op level"
	elif level_start.coop_flown != null or not flight.banked:
		result = "the co-op level was not left and banked"
	elif not level_start.run.active() or level_start.run.level_source() != run_source:
		result = "the run moved to %s" % level_start.run.level_source()
	else:
		var saved: Profile = ProfileStore.new(PROFILE_PATH).load_profile()
		if saved.count_of("scrap_alloy") != 4:
			result = "the profile on disk holds %s" % [saved.banked]
	if hub.panel != null:
		hub.panel.free()
	_clean()
	return result


func test_a_lost_host_brings_the_pilot_home_with_the_reason() -> String:
	_clean()
	var level_start: LevelStart = LevelStart.new()
	level_start.run = RunWiring.new(RUN_SEED, ProfileStore.new(PROFILE_PATH))
	var flight: CoopFlight = CoopFlight.joining(CoopLaunch.new(2297, 7, []), "127.0.0.1", [])
	flight.end_reason = "the host left the game"
	flight.coop = HostedCoop.new()  # The game was under way.
	flight.coop.client = NetClient.new(Sim.new(2297, 1))
	flight.coop.client.sim.tick = 1
	level_start.coop_flown = flight
	var session: LocalSession = LocalSession.for_level(LevelSwitch.load_level(flight.level_path()))
	session.sim.collected = {"scrap_alloy": 4}
	var hub: HubWiring = HubWiring.new()
	var result: String = ""
	if not hub.open_after(level_start, session) or not hub.is_open():
		result = "the base did not open after the host was lost"
	else:
		var first: String = str(hub.coop.rows()[0]["text"])
		if not first.begins_with("The co-op level ended early: the host left the game"):
			result = "the station's first row reads '%s'" % first
		elif flight.banked or ProfileStore.new(PROFILE_PATH).load_profile().count_of("scrap_alloy") != 0:
			result = "the unfinished level was banked"
		else:
			hub.coop.press(CoopStationRows.BACK)
			if str(hub.coop.rows()[0]["text"]).begins_with("The co-op level ended early"):
				result = "the reason stayed after the pilot moved on"
	if hub.coop != null:
		hub.coop.stop()
	if hub.panel != null:
		hub.panel.free()
	_clean()
	return result


func _clean() -> void:
	for each: String in [PROFILE_PATH, SafeFileWrite.temp_path(PROFILE_PATH)]:
		if FileAccess.file_exists(each):
			DirAccess.remove_absolute(each)
