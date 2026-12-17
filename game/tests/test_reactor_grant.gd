extends RefCounted

## The reactor's component grant (#1540, CRF-1, CRF-2, CRF-7, ARC-2): Core
## Glass had no source at all, so the reactor now grants it when destroyed,
## more with depth and nothing on a run's first level.

const PULSE: String = "res://data/weapons/pulse_cannon.json"
const REACTOR_JSON: String = '{"position": [0, 0, -30], "radius": 2, "hull": 40, "meltdown_seconds": 2}'
const PLAIN: String = '{"pickup_reach": 2.5}'
const GRANT: String = '{"pickup_reach": 2.5, "reactor_grant": {"id": "core_glass", "first_level": 2, "count": 1, "per_level": 1}}'
const SHIPPED: String = "res://data/components/pickup.json"


func _rules(depth: int, text: String = GRANT) -> ComponentPickup:
	var rules: ComponentPickup = ComponentPickup.parse_json(text)
	if rules.reactor_grant != null:
		rules.reactor_grant = rules.reactor_grant.at_depth(depth)
	return rules


## One armed ship at the origin facing a 40-hull reactor 30 m ahead.
func _sim(rules: ComponentPickup) -> Sim:
	var sim: Sim = Sim.new(1540, 1, BoxBounds.new(Vector3(-10, -10, -100), Vector3(10, 10, 10)))
	sim.set_reactor(ReactorState.parse_json(REACTOR_JSON))
	var loadout: ShipLoadout = ShipLoadout.new()
	loadout.set_slot("primary", 0, "pulse_cannon",
		WeaponDef.parse_json(FileAccess.get_file_as_string(PULSE)))
	sim.equip(loadout)
	if rules != null:
		sim.set_component_rules(rules)
	return sim


func _fire() -> Array[ShipInput]:
	var input: ShipInput = ShipInput.new()
	input.fire_primary = true
	return [input]


## Fires for `ticks` ticks and returns every COMPONENT_COLLECTED event seen.
func _fly(sim: Sim, ticks: int = 200) -> Array[SimEvent]:
	var events: Array[SimEvent] = []
	for i: int in ticks:
		sim.step(_fire())
		for event: SimEvent in sim.last_events:
			if event.kind == SimEvent.Kind.COMPONENT_COLLECTED:
				events.append(event)
	return events


func test_the_amount_rises_with_depth_from_the_first_level() -> String:
	var grant: ReactorGrant = ComponentPickup.parse_json(GRANT).reactor_grant
	if grant == null:
		return "the grant was not read"
	var amounts: Array[int] = []
	for depth: int in range(1, 6):
		amounts.append(grant.amount_at(depth))
	if amounts != [0, 1, 2, 3, 4]:
		return "depths 1 to 5 grant %s" % str(amounts)
	if grant.amount() != 0 or grant.at_depth(3).amount() != 2 or grant.at_depth(0).amount() != 0:
		return "a parsed grant gives %d, at depth 3 %d" % [grant.amount(), grant.at_depth(3).amount()]
	return ""


func test_a_file_without_the_key_has_no_grant() -> String:
	var rules: ComponentPickup = ComponentPickup.parse_json(PLAIN)
	if rules.error != "" or rules.reactor_grant != null:
		return "error '%s', grant %s" % [rules.error, rules.reactor_grant]
	return ""


func test_bad_grants_are_rejected_with_the_key_named() -> String:
	var cases: Dictionary = {
		'[]': "key \"reactor_grant\" must be a JSON object",
		'{"id": "core_glass", "first_level": 2, "count": 1}': "key \"reactor_grant\": missing key \"per_level\"",
		'{"id": "core_glass", "first_level": 2, "count": 1, "per_level": 1, "x": 1}':
			"key \"reactor_grant\": unknown key \"x\"",
		'{"id": "core_glass", "first_level": 0, "count": 1, "per_level": 1}':
			"key \"reactor_grant\": key \"first_level\" must be a whole number 1 to 16",
		'{"id": "core_glass", "first_level": 2, "count": 0, "per_level": 1}':
			"key \"reactor_grant\": key \"count\" must be a whole number 1 to 99",
		'{"id": "core_glass", "first_level": 2, "count": 1.5, "per_level": 1}':
			"key \"reactor_grant\": key \"count\" must be a whole number 1 to 99",
		'{"id": "core_glass", "first_level": 2, "count": 1, "per_level": true}':
			"key \"reactor_grant\": key \"per_level\" must be a whole number 0 to 99",
	}
	var failures: PackedStringArray = PackedStringArray()
	for grant_json: String in cases:
		var rules: ComponentPickup = ComponentPickup.parse_json('{"pickup_reach": 2.5, "reactor_grant": %s}' % grant_json)
		if rules.error != cases[grant_json]:
			failures.append("%s: got '%s'" % [grant_json, rules.error])
	var no_id: ComponentPickup = ComponentPickup.parse_json(
			'{"pickup_reach": 2.5, "reactor_grant": {"id": 3, "first_level": 2, "count": 1, "per_level": 1}}')
	if not no_id.error.begins_with("key \"reactor_grant\": "):
		failures.append("a numeric id: got '%s'" % no_id.error)
	return "\n".join(failures)


func test_destroying_the_reactor_at_depth_grants_once_to_the_collected_pool() -> String:
	var sim: Sim = _sim(_rules(3))
	var events: Array[SimEvent] = _fly(sim)
	if not sim.reactor.destroyed:
		return "the reactor was not destroyed"
	if sim.collected != {"core_glass": 2}:
		return "collected %s, expected 2 core_glass at depth 3" % str(sim.collected)
	if events.size() != 1 or events[0].component != "core_glass" or events[0].magnitude != 2.0 \
			or events[0].ship != 0 or events[0].vector != sim.reactor.position():
		return "%d collected events" % events.size()
	return ""


func test_the_first_level_grants_nothing_and_hashes_as_rules_without_a_grant() -> String:
	var with_grant: Sim = _sim(_rules(1))
	var plain: Sim = _sim(ComponentPickup.parse_json(PLAIN))
	var events: Array[SimEvent] = _fly(with_grant)
	_fly(plain)
	if not with_grant.reactor.destroyed or not with_grant.collected.is_empty() or not events.is_empty():
		return "depth 1 collected %s with %d events" % [str(with_grant.collected), events.size()]
	if with_grant.state_hash() != plain.state_hash():
		return "a grant of nothing changed the state hash"
	return ""


func test_no_rules_no_grant() -> String:
	var sim: Sim = _sim(null)
	var events: Array[SimEvent] = _fly(sim)
	if not sim.reactor.destroyed or not sim.collected.is_empty() or not events.is_empty():
		return "a level flown alone collected %s" % str(sim.collected)
	return ""


func test_a_grant_joins_the_state_hash_where_it_grants() -> String:
	var deep: Sim = _sim(_rules(2))
	var deeper: Sim = _sim(_rules(3))
	var plain: Sim = _sim(ComponentPickup.parse_json(PLAIN))
	if deep.state_hash() == plain.state_hash() or deep.state_hash() == deeper.state_hash():
		return "the grant's amount is not in the state hash"
	return ""


func test_the_same_flight_twice_gives_the_same_state() -> String:
	var first: Sim = _sim(_rules(4))
	var second: Sim = _sim(_rules(4))
	_fly(first)
	_fly(second)
	if first.state_hash() != second.state_hash() or first.collected != {"core_glass": 3}:
		return "two flights differ, or collected %s" % str(first.collected)
	return ""


func _replay(rules: ComponentPickup) -> Replay:
	var replay: Replay = Replay.new(1540, 1)
	replay.set_box(Vector3i(-10000, -10000, -100000), Vector3i(10000, 10000, 10000))
	replay.reactor = ReactorState.parse_json(REACTOR_JSON)
	var loadout: ShipLoadout = ShipLoadout.new()
	loadout.set_slot("primary", 0, "pulse_cannon",
		WeaponDef.parse_json(FileAccess.get_file_as_string(PULSE)))
	replay.loadout = loadout
	replay.component_rules = rules
	for i: int in 200:
		replay.add_tick(_fire())
	return replay


func test_a_replay_carries_the_grant_and_grants_the_same() -> String:
	var live: Sim = _sim(_rules(3))
	_fly(live)
	var text: String = _replay(_rules(3)).to_text()
	if not text.begins_with("%s %d\n" % [Replay.FORMAT_NAME, ReplayRulesLine.GRANT_VERSION]):
		return "a replay with a grant is written as: %s" % text.get_slice("\n", 0)
	var read: Replay = Replay.from_text(text)
	if read.error != "":
		return read.error
	if read.component_rules == null or read.component_rules.reactor_grant == null \
			or read.component_rules.reactor_grant.amount() != 2:
		return "the replay's grant was not read back as 2"
	var replayed: Sim = read.run()
	if replayed.collected != {"core_glass": 2} or replayed.state_hash() != live.state_hash():
		return "the replay collected %s, hash %d against the live %d" % [str(replayed.collected),
				replayed.state_hash(), live.state_hash()]
	if read.to_text() != text:
		return "the replay does not write itself back unchanged"
	return ""


func test_a_first_level_replay_is_written_as_before() -> String:
	var with_grant: String = _replay(_rules(1)).to_text()
	var plain: String = _replay(ComponentPickup.parse_json(PLAIN)).to_text()
	if with_grant != plain:
		return "a grant of nothing changed the replay's text"
	if plain.contains(ComponentPickup.GRANT_KEY) or not plain.begins_with(
			"%s %d\n" % [Replay.FORMAT_NAME, ReplayRulesLine.VERSION]):
		return "a replay without a grant is written as: %s" % plain.get_slice("\n", 0)
	return ""


func test_an_older_replay_version_may_not_carry_a_grant() -> String:
	var text: String = _replay(_rules(3)).to_text()
	var first_line: String = text.get_slice("\n", 0)
	var older: String = "%s %d" % [Replay.FORMAT_NAME, ReplayRulesLine.GRANT_VERSION - 1] \
			+ text.substr(first_line.length())
	var read: Replay = Replay.from_text(older)
	if not read.error.contains("needs format version %d or later" % ReplayRulesLine.GRANT_VERSION):
		return "version %d read a grant: '%s'" % [ReplayRulesLine.GRANT_VERSION - 1, read.error]
	return ""


func test_run_level_rules_take_the_shipped_grant_at_the_level_depth() -> String:
	var first: ComponentPickup = RunLevelRules.read_components(RunLevelRules.COMPONENTS_DIR, [], 1)
	var third: ComponentPickup = RunLevelRules.read_components(RunLevelRules.COMPONENTS_DIR, [], 3)
	if first == null or third == null or first.reactor_grant == null:
		return "the shipped pickup rules carry no reactor grant"
	if first.reactor_grant.id != "core_glass":
		return "the shipped grant is %s" % first.reactor_grant.id
	if first.reactor_grant.amount() != 0 or third.reactor_grant.amount() <= 0:
		return "the shipped grant gives %d at depth 1 and %d at depth 3" % [
				first.reactor_grant.amount(), third.reactor_grant.amount()]
	# The shipped repair kinds (#1601) and drop spread (#2563) join the hash either way.
	var plain: ComponentPickup = ComponentPickup.parse_json(PLAIN.replace("2.5", str(first.pickup_reach)))
	plain.set_repairs(first.repairs)
	plain.spread = first.spread
	if first.values_hash() != plain.values_hash():
		return "the first level's rules do not hash as rules without a grant"
	return ""


func test_the_shipped_grant_pays_by_the_shortest_runs_last_level() -> String:
	var shipped: ComponentPickup = ComponentPickup.parse_json(FileAccess.get_file_as_string(SHIPPED))
	if shipped.error != "" or shipped.reactor_grant == null:
		return "pickup.json: %s" % shipped.error
	# Every run reaches the shortest run's last level, where the grant must pay.
	var deepest: int = RunPlan.build(1, FileAccess.get_file_as_string("res://data/run/run.json")).first_levels
	if shipped.reactor_grant.amount_at(deepest) <= 0:
		return "the shipped grant gives nothing by level %d" % deepest
	return ""
