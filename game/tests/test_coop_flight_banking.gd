extends RefCounted

## The end of a co-op level flown from the base (#2297, COOP-4, COOP-5): an
## escape by any ship banks what the crew carried out into each pilot's own
## profile, once; a lost level banks nothing. The level is built with the
## shipped drop, rescue and alarm files, written into the header every peer
## flies, so there is something to carry out and miners to rescue.

const RUN_SEED: int = 2297
const LEVEL_SEED: int = 7


func test_an_escape_banks_the_carried_components_once() -> String:
	var flight: CoopFlight = _flight()
	var sim: Sim = _ended(true)
	sim.collected = {"scrap_plate": 3, "coil": 1}
	var profile: Profile = Profile.new()
	profile.bank({"scrap_plate": 2})
	var problem: String = flight.bank(profile, _roles(), sim)
	if problem != "":
		return problem
	if profile.count_of("scrap_plate") != 5 or profile.count_of("coil") != 1:
		return "the escape banked %s" % [profile.banked]
	flight.bank(profile, _roles(), sim)
	return "" if profile.count_of("scrap_plate") == 5 else "a second call banked again: %s" % [profile.banked]


func test_a_lost_or_undecided_level_banks_nothing() -> String:
	var lost: Sim = _ended(false)
	lost.collected = {"scrap_plate": 3}
	var profile: Profile = Profile.new()
	var flight: CoopFlight = _flight()
	flight.bank(profile, _roles(), lost)
	if profile.count_of("scrap_plate") != 0 or flight.banked:
		return "a lost level banked %s" % [profile.banked]
	var running: Sim = Sim.new(RUN_SEED, 2)
	running.ships[0].escaped = true  # The other still flies: not decided.
	running.collected = {"scrap_plate": 3}
	var waiting: Profile = Profile.new()
	_flight().bank(waiting, _roles(), running)
	return "" if waiting.count_of("scrap_plate") == 0 else "an undecided level banked %s" % [waiting.banked]


func test_the_co_op_level_carries_drops_and_rescue_to_every_peer() -> String:
	var problem: Array[String] = []
	var source: Replay = ServerMain.header_for(LEVEL_SEED, 1, problem, RunLevelRules.load_files())
	if source == null:
		return problem[0]
	var header: Replay = CoopLaunch.new(RUN_SEED, LEVEL_SEED, [_ship(), _ship()]).header(source, problem)
	if header == null:
		return problem[0]
	if header.component_rules == null or header.rescue_rules == null or header.alarm_rules == null:
		return "the co-op header flies without drops, rescue or the alarm"
	if header.crew != null:
		return "the shared header carries one pilot's crew bonus"
	var bare: Replay = ServerMain.header_for(LEVEL_SEED, 1)
	return "" if bare.rescue_rules == null else "a header asked for without rules turned rescue on"


func _flight() -> CoopFlight:
	var flight: CoopFlight = CoopFlight.new()
	flight.run_seed = RUN_SEED
	flight.level_seed = LEVEL_SEED
	return flight


## A two-ship sim whose level is decided: ship 1 destroyed and ship 0 escaped or destroyed.
func _ended(escaped: bool) -> Sim:
	var sim: Sim = Sim.new(RUN_SEED, 2)
	sim.ships[1].hull = 0.0
	if escaped:
		sim.ships[0].escaped = true
	else:
		sim.ships[0].hull = 0.0
	return sim


func _roles() -> CrewRoles:
	return CrewRoles.parse_json(FileAccess.get_file_as_string(CrewRoles.ROLES_FILE))


func _ship() -> String:
	var tuning: ShipTuning = ShipTuning.parse_json(FileAccess.get_file_as_string("res://data/ships/default_ship.json"))
	return ReplayShipLines.ship_text(tuning, ShipLoadout.from_data({"primary": []}))
