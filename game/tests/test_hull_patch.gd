extends RefCounted

## Hull repair from salvage (#1601, CMB-2, SLV-1, ARC-1, ARC-4): a hull patch is
## a component kind with a `repair_amount`, dropped through the robots' drop
## tables. Taking one mends the hull by that much, capped at the maximum, and
## leaves the shield and the banked components alone.

const KIND_TEXT: String = "{\"id\": \"%s\", \"display_name\": \"%s\", \"tier\": 1, \"map_colour\": \"#e8604c\", \"repair_amount\": %s}"
const ROBOT: String = "{\"id\": \"drone\", \"hull\": 20.0, \"radius\": 0.8, \"max_speed\": 0.0, \"acceleration\": 0.0, \"turn_rate\": 120.0, \"movement\": \"hover\", \"weapon\": \"robot_pulse\", \"salvage\": \"pulse_cannon\", \"components\": %s}"
const PATCH_TABLE: String = "[{\"id\": \"hull_patch\", \"chance\": 1.0, \"count\": [1, 1]}]"
const ROBOTS_DIR: String = "res://data/robots"


static func shipped_kinds() -> ComponentList:
	var texts: Dictionary = {}
	for file: String in DirAccess.get_files_at(ComponentList.COMPONENTS_DIR):
		if file.ends_with(".json"):
			texts[file] = FileAccess.get_file_as_string(ComponentList.COMPONENTS_DIR.path_join(file))
	return ComponentList.parse(texts)


## The shipped pickup rules with the shipped repairs, as a run level installs them.
static func shipped_rules() -> ComponentPickup:
	return RunLevelRules.read_components(ComponentList.COMPONENTS_DIR)


## A one-ship sim with `rules`, its ship dented by `damage` past a full shield.
static func dented(rules: ComponentPickup, damage: float, run_seed: int = 1) -> Sim:
	var sim: Sim = Sim.new(run_seed, 1)
	sim.set_component_rules(rules)
	var ship: ShipState = sim.ships[0]
	ship.apply_damage(ship.shield + damage)
	return sim


static func idle(sim: Sim) -> void:
	var inputs: Array[ShipInput] = [ShipInput.new()]
	sim.step(inputs)


func test_the_shipped_patch_is_a_repair_kind_kept_out_of_the_bank() -> String:
	var kinds: ComponentList = shipped_kinds()
	if kinds.error != "":
		return kinds.error
	if not kinds.has_kind("hull_patch") or not kinds.get_kind("hull_patch").is_repair():
		return "hull_patch is not a repair kind"
	if kinds.ids().has("hull_patch"):
		return "hull_patch is listed among the banked kinds %s" % str(kinds.ids())
	if kinds.repairs.get("hull_patch", 0.0) <= 0.0:
		return "repairs are %s" % kinds.repairs
	var rules: ComponentPickup = shipped_rules()
	if rules == null or rules.repairs != kinds.repairs:
		return "the run level's rules carry %s" % ("nothing" if rules == null else str(rules.repairs))
	return ""


## Criterion 1: each shipped robot drops the patch from its own drop table, by
## chance only, and that table is all the code reads.
func test_every_shipped_robot_drops_the_patch_by_its_table() -> String:
	var kinds: ComponentList = shipped_kinds()
	for file: String in DirAccess.get_files_at(ROBOTS_DIR):
		if not file.ends_with(".json"):
			continue
		var robot: RobotDef = RobotDef.parse_json(FileAccess.get_file_as_string(ROBOTS_DIR.path_join(file)), kinds)
		if robot.error != "":
			return "%s: %s" % [file, robot.error]
		var chance: float = 0.0
		for drop: ComponentDrop in robot.components:
			if drop.id == "hull_patch":
				chance = drop.chance
		if chance <= 0.0 or chance >= 1.0:
			return "%s drops a hull patch at chance %s" % [file, chance]
	return ""


func test_repair_amount_is_checked() -> String:
	var cases: Dictionary = {"0": "repair_amount", "-5": "repair_amount", "1001": "repair_amount",
		"true": "must be a number", "\"10\"": "must be a number"}
	for value: String in cases:
		var kind: ComponentDef = ComponentDef.parse_json(KIND_TEXT % ["patch", "Patch", value])
		if not kind.error.contains(cases[value]):
			return "repair_amount %s gave \"%s\"" % [value, kind.error]
	var plain: ComponentDef = ComponentDef.parse_json(
		"{\"id\": \"scrap_alloy\", \"display_name\": \"Scrap\", \"tier\": 1, \"map_colour\": \"#9aa3ad\"}")
	if plain.error != "" or plain.is_repair():
		return "a kind without the key is a repair: \"%s\"" % plain.error
	return ""


## Criterion 2: the hull rises by the repair; the shield and the bank do not move.
func test_a_patch_mends_the_hull_and_leaves_the_shield() -> String:
	var rules: ComponentPickup = shipped_rules()
	var amount: float = rules.repairs["hull_patch"]
	var with_patch: Sim = dented(rules, 60.0)
	var without: Sim = dented(shipped_rules(), 60.0)
	with_patch.components.append(ComponentItem.new("hull_patch", 1, Vector3.ZERO))
	idle(with_patch)
	idle(without)
	var ship: ShipState = with_patch.ships[0]
	if not is_equal_approx(ship.hull, without.ships[0].hull + amount):
		return "hull %s, want %s" % [ship.hull, without.ships[0].hull + amount]
	if ship.shield != without.ships[0].shield or ship.energy != without.ships[0].energy:
		return "shield %s energy %s, without the patch %s %s" % [ship.shield, ship.energy,
			without.ships[0].shield, without.ships[0].energy]
	if not with_patch.components.is_empty() or not with_patch.collected.is_empty():
		return "heaps %d, banked %s" % [with_patch.components.size(), with_patch.collected]
	return ""


func test_a_patch_never_lifts_the_hull_past_its_maximum() -> String:
	var sim: Sim = dented(shipped_rules(), 5.0)
	sim.components.append(ComponentItem.new("hull_patch", 2, Vector3.ZERO))
	idle(sim)
	if sim.ships[0].hull != sim.ships[0].max_hull:
		return "hull %s of %s" % [sim.ships[0].hull, sim.ships[0].max_hull]
	return ""


## A patch at full hull is still taken, with its event, and changes nothing.
func test_a_patch_at_full_hull_is_taken_and_does_nothing() -> String:
	var sim: Sim = Sim.new(1, 1)
	sim.set_component_rules(shipped_rules())
	var before: float = sim.ships[0].hull
	sim.components.append(ComponentItem.new("hull_patch", 1, Vector3.ZERO))
	idle(sim)
	if not sim.components.is_empty():
		return "the patch was left lying"
	var events: int = sim.last_events.filter(func(e: SimEvent) -> bool:
		return e.kind == SimEvent.Kind.COMPONENT_COLLECTED and e.component == "hull_patch").size()
	if events != 1 or sim.ships[0].hull != before or not sim.collected.is_empty():
		return "%d events, hull %s, banked %s" % [events, sim.ships[0].hull, sim.collected]
	return ""


## A destroyed robot drops the patch through its table, and the ship takes it.
func test_a_robot_drops_a_patch_the_ship_takes() -> String:
	var sim: Sim = dented(shipped_rules(), 40.0)
	sim.spawn_robot(RobotDef.parse_json(ROBOT % PATCH_TABLE), Vector3(0.0, 0.0, -1.0), Basis.IDENTITY)
	var before: float = sim.ships[0].hull
	sim.robots[0].apply_damage(1000.0)
	idle(sim)
	idle(sim)
	if not sim.components.is_empty() or sim.ships[0].hull <= before:
		return "heaps %d, hull %s from %s" % [sim.components.size(), sim.ships[0].hull, before]
	return ""


## Criterion 4: a new repair kind is a file and a table line, with no code.
func test_a_new_repair_kind_needs_no_code() -> String:
	var texts: Dictionary = {"pickup.json": "{\"pickup_reach\": 2.5}",
		"seal_foam.json": KIND_TEXT % ["seal_foam", "Seal Foam", "40"]}
	var kinds: ComponentList = ComponentList.parse(texts)
	if kinds.error != "" or kinds.repairs != {"seal_foam": 40.0}:
		return "\"%s\", repairs %s" % [kinds.error, kinds.repairs]
	var robot: RobotDef = RobotDef.parse_json(ROBOT % PATCH_TABLE.replace("hull_patch", "seal_foam"), kinds)
	if robot.error != "":
		return robot.error
	var rules: ComponentPickup = ComponentPickup.parse_json(texts["pickup.json"])
	if rules.set_repairs(kinds.repairs) != "":
		return "the repairs were refused"
	var sim: Sim = dented(rules, 50.0)
	var before: float = sim.ships[0].hull
	sim.spawn_robot(robot, Vector3(0.0, 0.0, -1.0), Basis.IDENTITY)
	sim.robots[0].apply_damage(1000.0)
	idle(sim)
	idle(sim)
	if not is_equal_approx(sim.ships[0].hull, minf(before + 40.0, sim.ships[0].max_hull)):
		return "hull %s from %s" % [sim.ships[0].hull, before]
	return ""


func test_set_repairs_refuses_bad_values_and_keeps_the_old() -> String:
	var rules: ComponentPickup = ComponentPickup.parse_json("{\"pickup_reach\": 2.5}")
	rules.set_repairs({"hull_patch": 25.0})
	for bad: Dictionary in [{"hull_patch": 0}, {"hull_patch": true}, {"Hull Patch": 5}, {"hull_patch": 5000}]:
		if rules.set_repairs(bad) == "":
			return "accepted %s" % bad
	return "" if rules.repairs == {"hull_patch": 25.0} else "repairs became %s" % rules.repairs


## Repairs join the hash only when set, so earlier replays keep their hashes,
## and a different amount gives a different hash.
func test_repairs_join_the_hash_only_when_set() -> String:
	var plain: ComponentPickup = ComponentPickup.parse_json("{\"pickup_reach\": 2.5}")
	var before: int = plain.values_hash()
	var repaired: ComponentPickup = ComponentPickup.parse_json("{\"pickup_reach\": 2.5}")
	repaired.set_repairs({"hull_patch": 25.0})
	var other: ComponentPickup = ComponentPickup.parse_json("{\"pickup_reach\": 2.5}")
	other.set_repairs({"hull_patch": 30.0})
	if plain.values_hash() != before or repaired.values_hash() == before \
			or repaired.values_hash() == other.values_hash():
		return "hashes %d %d %d" % [before, repaired.values_hash(), other.values_hash()]
	return ""


## Criterion 3: the repairs travel in the replay, which needs version 26 (31
## with the shipped drop spread, #2563), and
## the same seed and inputs fly to the same hash with a patch taken.
func test_a_replay_with_patches_flies_to_the_same_hash() -> String:
	var replay: Replay = Replay.new(7, 1)
	replay.component_rules = shipped_rules()
	replay.robots = [RobotSpawn.new(RobotDef.parse_json(ROBOT % PATCH_TABLE), Vector3i(0, 0, -6000))]
	replay.loadout = LocalSession.load_tuning("res://data/ships/default_ship.json").loadout
	for tick: int in 240:
		var input: ShipInput = ShipInput.new()
		input.fire_primary = tick < 120
		if tick >= 120:
			input = ShipInput.from_floats(Vector3(0.0, 0.0, -0.3), Vector3.ZERO)
		var frame: Array[ShipInput] = [input]
		replay.add_tick(frame)
	var text: String = replay.to_text()
	if not text.begins_with("meltdown-replay %d\n" % ReplayRulesLine.SPREAD_VERSION) \
			or not text.contains("\"repairs\":{\"hull_patch\":"):
		return "the replay text does not carry the repairs:\n" + text.substr(0, 400)
	var hashes: Array[int] = []
	for attempt: int in 2:
		var read: Replay = Replay.from_text(text)
		if read.error != "":
			return read.error
		var sim: Sim = read.run()
		if sim == null:
			return read.run_error
		if sim.robots.size() != 0 or not sim.components.is_empty():
			return "robots %d, heaps %d: the patch was not dropped and taken" % [sim.robots.size(), sim.components.size()]
		hashes.append(sim.state_hash())
	var direct: Sim = replay.run()
	if hashes[0] != hashes[1] or direct.state_hash() != hashes[0]:
		return "hashes %s and %d" % [hashes, direct.state_hash()]
	var old: String = text.replace("meltdown-replay %d\n" % ReplayRulesLine.SPREAD_VERSION, "meltdown-replay 25\n")
	if not Replay.from_text(old).error.contains("repairs"):
		return "a version 25 replay was allowed repairs"
	return ""


## A patch is no crafting source: the Workbench's "drops from" lines and the
## kinds-reachable check list only banked kinds, and those keep their robots.
func test_component_sources_leave_the_patch_out() -> String:
	var loaded: ComponentSourcesFiles = ComponentSourcesFiles.load_shipped()
	if loaded.error != "":
		return loaded.error
	if loaded.sources.kinds().has("hull_patch") or loaded.sources.of("scrap_alloy").is_empty():
		return "sources list %s" % str(loaded.sources.kinds())
	return ""
