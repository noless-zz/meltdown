extends RefCounted

## What each pilot brought out of a co-op level (#3017, RUN-7, COOP-5, SLV-3):
## the sim keeps the components each ship took beside the one pool, out of the
## hash and copied and sent with the rest of its state; the escape screen lists
## the team's banked row and then a row per pilot, "You" and "Pilot N", with
## what that ship took and the miners it brought out; solo is as before.

const RULES: String = "{\"pickup_reach\": 2.5}"
const LEFT: Vector3 = Vector3(-20.0, 0.0, 0.0)
const RIGHT: Vector3 = Vector3(20.0, 0.0, 0.0)
const RUN_SEED: int = 3017
const RUN_FILE: String = "{\"first_levels\": 3, \"cap\": 8, \"curve\": \"plus_one\", \"seed_salt\": 2654435769}"


static func _sim() -> Sim:
	var sim: Sim = Sim.new(7, 2)
	sim.set_component_rules(ComponentPickup.parse_json(RULES))
	sim.set_start_pose(0, LEFT, Basis.IDENTITY)
	sim.set_start_pose(1, RIGHT, Basis.IDENTITY)
	sim.components.append(ComponentItem.new("scrap_alloy", 2, LEFT))
	sim.components.append(ComponentItem.new("scrap_alloy", 3, RIGHT))
	sim.components.append(ComponentItem.new("cell_salts", 1, RIGHT))
	sim.step([ShipInput.new(), ShipInput.new()] as Array[ShipInput])
	return sim


func test_each_ship_keeps_what_it_took_and_the_pool_is_their_sum() -> String:
	var sim: Sim = _sim()
	var took: Array[Dictionary] = EscapeEndWiring.taken_by_ship(sim)
	if took != [{"scrap_alloy": 2}, {"scrap_alloy": 3, "cell_salts": 1}]:
		return "each ship took %s" % [took]
	var summed: Dictionary = {}
	for taken: Dictionary in took:
		for kind: String in taken:
			summed[kind] = int(summed.get(kind, 0)) + int(taken[kind])
	return "" if summed == sim.collected else "the ships took %s, the pool holds %s" % [summed, sim.collected]


func test_who_took_what_stays_out_of_the_hash_and_travels_with_the_sim() -> String:
	var sim: Sim = _sim()
	var hashed: int = sim.state_hash()
	sim.ships[0].taken["scrap_alloy"] = 99
	if sim.state_hash() != hashed:
		return "who took what changed the state hash, so old replays would end on other hashes"
	sim.ships[0].taken["scrap_alloy"] = 2
	var copy: Sim = Sim.new(7, 2)
	SimSnapshot.copy(sim, copy)
	if EscapeEndWiring.taken_by_ship(copy) != EscapeEndWiring.taken_by_ship(sim):
		return "a copy of the sim holds %s" % [EscapeEndWiring.taken_by_ship(copy)]
	var sent: Sim = Sim.new(7, 2)
	sent.set_component_rules(ComponentPickup.parse_json(RULES))
	var problem: String = SimWire.decode(SimWire.encode(sim), sent)
	if problem != "":
		return "the sim could not be sent: %s" % problem
	var got: Array[Dictionary] = EscapeEndWiring.taken_by_ship(sent)
	return "" if got == EscapeEndWiring.taken_by_ship(sim) else "a rejoining headset gets %s" % [got]


func test_the_reactors_grant_counts_for_the_ship_that_destroyed_it() -> String:
	var sim: Sim = Sim.new(7, 2)
	sim.set_component_rules(ComponentPickup.parse_json(
		"{\"pickup_reach\": 2.5, \"reactor_grant\": {\"id\": \"core_glass\", \"first_level\": 1, \"count\": 2, \"per_level\": 0}}"))
	sim.set_reactor(ReactorState.new())
	var events: Array[SimEvent] = []
	ReactorGrant.give(sim, 1, events)
	var took: Array[Dictionary] = EscapeEndWiring.taken_by_ship(sim)
	if took != [{}, {"core_glass": 2}]:
		return "after the grant to ship 2 the ships took %s" % [took]
	return "" if sim.collected == {"core_glass": 2} else "the pool holds %s" % [sim.collected]


func test_two_headsets_that_fly_the_same_inputs_list_the_same_pilots() -> String:
	var lists: EndScreenLists = EndScreenLists.load_shipped()
	var host: Sim = _sim()
	var joiner: Sim = _sim()
	var host_rows: Array = _headings_and_counts(lists.pilot_rows(host.collected, EscapeEndWiring.taken_by_ship(host),
		[0, 1] as Array[int], 0))
	var joiner_rows: Array = _headings_and_counts(lists.pilot_rows(joiner.collected, EscapeEndWiring.taken_by_ship(joiner),
		[0, 1] as Array[int], 1))
	var want_host: Array = [["Banked", 6], ["You brought out", 2], ["Pilot 2 brought out", 4]]
	var want_joiner: Array = [["Banked", 6], ["Pilot 1 brought out", 2], ["You brought out", 4]]
	if host_rows != want_host or joiner_rows != want_joiner:
		return "the host lists %s and the joiner %s" % [host_rows, joiner_rows]
	return ""


func test_the_escape_screen_lists_each_pilot_in_co_op_and_solo_as_before() -> String:
	var wiring: EscapeEndWiring = EscapeEndWiring.new()
	wiring.coop_run = CoopRun.new(RUN_SEED, false)
	wiring.run = RunWiring.new(RUN_SEED, null, func() -> int: return 77, RUN_FILE, false)
	var session: LocalSession = LocalSession.for_level(LevelSwitch.load_level("res://data/levels/g2_level.json"), 0, null,
		LocalSession.load_tuning(LevelStart.SHIP_TUNING_PATH))
	var solo: Array[Dictionary] = wiring.banked_rows(session)
	session.sim = _sim()
	session.own_ship = 1
	var rescue: MinerRescue = MinerRescue.new()
	rescue.carried = [0, 2] as Array[int]
	rescue.rescued = 2
	session.sim.rescue = rescue
	session.sim.ships[1].escaped = true
	wiring.in_coop = true
	var rows: Array[Dictionary] = wiring.banked_rows(session)
	var headings: Array = rows.map(func(row: Dictionary) -> String: return row["heading"])
	if headings != ["Banked", "Pilot 1 brought out", "You brought out"]:
		return "the co-op escape lists %s" % [headings]
	var mine: Array = rows[2]["entries"]
	if mine[-1]["id"] != EndScreenLists.MINERS_ID or mine[-1]["count"] != 2 or rows[1]["entries"][-1]["count"] != 0:
		return "the pilots' miners read %s and %s" % [rows[1]["entries"][-1], mine[-1]]
	if not wiring.banked_lists(session).contains("You brought out: 3 Scrap Alloy, 1 Cell Salts") \
			and not wiring.banked_lists(session).contains("You brought out: 1 Cell Salts, 3 Scrap Alloy"):
		return "the co-op escape reads:\n%s" % wiring.banked_lists(session)
	wiring.in_coop = false
	var solo_again: Array[Dictionary] = wiring.banked_rows(session)
	if solo.size() != 2 or solo_again.size() != 2 or solo_again[1]["heading"] != "Miners brought out":
		return "a solo escape lists %s" % [solo_again.map(func(row: Dictionary) -> String: return row["heading"])]
	return ""


func test_the_pilot_heading_must_carry_the_number() -> String:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(EndScreenListsLook.DEFAULT_FILE))
	if EndScreenListsLook.parse(JSON.stringify(data)).has("error"):
		return "the shipped words were refused: %s" % EndScreenListsLook.parse(JSON.stringify(data))["error"]
	data["pilot_heading"] = "A teammate brought out"
	return "" if EndScreenListsLook.parse(JSON.stringify(data)).has("error") else "a pilot heading with no number was read"


## Each row's heading and the sum of its counts.
static func _headings_and_counts(rows: Array[Dictionary]) -> Array:
	var out: Array = []
	for row: Dictionary in rows:
		var total: int = 0
		for entry: Dictionary in row["entries"]:
			if entry["id"] != EndScreenLists.MINERS_ID:
				total += int(entry["count"])
		out.append([row["heading"], total])
	return out
