extends RefCounted

## Co-op escape pods (COOP-3, #2300): a destroyed ship leaves one pod per level,
## a teammate in reach tows it, and a one-ship run is unchanged.

const RULES_PATH: String = "res://data/coop/pod.json"
const REACTOR_JSON: String = '{"position": [0, 0, -60], "radius": 2, "hull": 8,' \
	+ ' "meltdown_seconds": 1, "exit_radius": 3}'


static func _rules() -> EscapePodRules:
	return EscapePodRules.parse_json(FileAccess.get_file_as_string(RULES_PATH))


static func _sim(ships: int) -> Sim:
	var sim: Sim = Sim.new(2300, ships)
	EscapePods.install(sim, _rules())
	return sim


static func _inputs(sim: Sim, thrust: Array[Vector3] = []) -> Array[ShipInput]:
	var inputs: Array[ShipInput] = []
	for i: int in sim.ships.size():
		var push: Vector3 = thrust[i] if i < thrust.size() else Vector3.ZERO
		inputs.append(ShipInput.from_floats(push, Vector3.ZERO))
	return inputs


static func _kinds(sim: Sim, kind: SimEvent.Kind) -> Array[SimEvent]:
	var found: Array[SimEvent] = []
	for event: SimEvent in sim.last_events:
		if event.kind == kind:
			found.append(event)
	return found


## Destroys ship `index` as a tick would: live at the tick's start, at zero hull
## by its end.
static func _lose(sim: Sim, index: int) -> void:
	var live: Array[bool] = ExitRule.live_ships(sim)
	sim.ships[index].hull = 0.0
	sim.last_events.clear()
	EscapePods.step(sim, live)


func test_rules_file_ships_and_errors_name_the_key() -> String:
	var shipped: EscapePodRules = _rules()
	if shipped.error != "":
		return "shipped pod.json: %s" % shipped.error
	if shipped.radius <= 0.0 or shipped.tow_reach <= 0.0 or shipped.tow_speed <= 0.0 or shipped.trail <= 0.0:
		return "shipped values not all above 0"
	var cases: Dictionary = {
		"{}": "missing key \"radius\"",
		"{\"radius\": 1, \"tow_reach\": 6, \"tow_speed\": 18, \"trail\": 3, \"x\": 1}": "unknown key \"x\"",
		"{\"radius\": true, \"tow_reach\": 6, \"tow_speed\": 18, \"trail\": 3}": "key \"radius\"",
		"{\"radius\": 1, \"tow_reach\": 0, \"tow_speed\": 18, \"trail\": 3}": "key \"tow_reach\"",
		"{\"radius\": 1, \"tow_reach\": 6, \"tow_speed\": 999, \"trail\": 3}": "key \"tow_speed\"",
		"[]": "top level",
	}
	for text: String in cases:
		var rules: EscapePodRules = EscapePodRules.parse_json(text)
		if not rules.error.contains(cases[text]):
			return "%s gave \"%s\", expected it to name %s" % [text, rules.error, cases[text]]
	var sim: Sim = Sim.new(1, 2)
	if EscapePods.install(sim, EscapePodRules.parse_json("{}")) == "":
		return "rejected rules were installed"
	sim.step(_inputs(sim))
	if EscapePods.install(sim, shipped) == "":
		return "rules were installed after the first tick"
	return ""


func test_a_destroyed_ship_leaves_one_pod_per_level() -> String:
	var sim: Sim = _sim(2)
	sim.set_start_pose(1, Vector3(30.0, 0.0, 0.0), Basis.IDENTITY)
	_lose(sim, 1)
	if sim.pods.pods.size() != 1:
		return "%d pods after the first loss, expected 1" % sim.pods.pods.size()
	var pod: EscapePod = sim.pods.pods[0]
	if pod.owner != 1 or pod.position != Vector3(30.0, 0.0, 0.0) or pod.towed_by != -1:
		return "pod owner %d at %s towed by %d, expected ship 1's at its place" \
				% [pod.owner, pod.position, pod.towed_by]
	var ejected: Array[SimEvent] = _kinds(sim, SimEvent.Kind.POD_EJECTED)
	if ejected.size() != 1 or ejected[0].ship != 1:
		return "events %s, expected one POD_EJECTED for ship 1" % [ejected]
	# Brought back as a repair point will (#2301), then lost again.
	sim.ships[1].hull = sim.ships[1].max_hull
	_lose(sim, 1)
	if sim.pods.pods.size() != 1 or not _kinds(sim, SimEvent.Kind.POD_EJECTED).is_empty():
		return "a second loss on the same level left another pod"
	# The other ship still has its own one.
	_lose(sim, 0)
	if sim.pods.pods.size() != 2 or sim.pods.pods[1].owner != 0:
		return "ship 0's first loss left no pod"
	return ""


func test_the_tick_leaves_a_pod_when_a_ship_is_lost() -> String:
	var sim: Sim = _sim(2)
	sim.set_reactor(ReactorState.parse_json(REACTOR_JSON))
	sim.step(_inputs(sim))
	# Both wait far from the exit at the origin and are lost in the meltdown.
	sim.ships[0].position = Vector3(0, 0, -30)
	sim.ships[1].position = Vector3(5, 0, -30)
	sim.reactor.apply_damage(8.0)
	var owners: Array[int] = []
	for i: int in 120:
		sim.step(_inputs(sim))
		for event: SimEvent in _kinds(sim, SimEvent.Kind.POD_EJECTED):
			owners.append(event.ship)
	if owners != [0, 1]:
		return "pods ejected by ships %s, expected [0, 1]" % [owners]
	return ""


func test_a_teammate_in_reach_tows_the_pod_and_it_follows() -> String:
	var sim: Sim = _sim(2)
	var rules: EscapePodRules = sim.pods.rules
	sim.set_start_pose(0, Vector3(0.0, 0.0, 0.0), Basis.IDENTITY)
	sim.set_start_pose(1, Vector3(rules.tow_reach + 10.0, 0.0, 0.0), Basis.IDENTITY)
	_lose(sim, 0)
	var pod: EscapePod = sim.pods.pods[0]
	sim.step(_inputs(sim))
	if pod.towed_by != -1:
		return "a ship %f m away took the pod" % sim.ships[1].position.distance_to(pod.position)
	sim.ships[1].position = Vector3(rules.tow_reach - 0.5, 0.0, 0.0)
	sim.step(_inputs(sim))
	var towed: Array[SimEvent] = _kinds(sim, SimEvent.Kind.POD_TOWED)
	if pod.towed_by != 1 or towed.size() != 1 or towed[0].ship != 1 or towed[0].magnitude != 0.0:
		return "towed by %d, events %s, expected ship 1 to take ship 0's pod" % [pod.towed_by, towed]
	# Ship 1 flies forward (-Z) for two seconds; the pod rides behind it.
	for i: int in 120:
		sim.step(_inputs(sim, [Vector3.ZERO, Vector3(0.0, 0.0, -1.0)]))
	var ship: ShipState = sim.ships[1]
	if ship.position.z > -10.0:
		return "test is wrong: ship 1 only reached z %f" % ship.position.z
	var behind: Vector3 = ship.position + ship.orientation.z.normalized() * rules.trail
	if pod.position.distance_to(behind) > rules.trail:
		return "pod at %s is %f m from its place behind ship 1 at %s" \
				% [pod.position, pod.position.distance_to(behind), ship.position]
	if pod.position.z <= ship.position.z:
		return "pod at z %f is not behind ship 1 at z %f" % [pod.position.z, ship.position.z]
	return ""


func test_a_towing_ship_that_is_lost_lets_go() -> String:
	var sim: Sim = _sim(3)
	sim.set_start_pose(0, Vector3.ZERO, Basis.IDENTITY)
	sim.set_start_pose(1, Vector3(2.0, 0.0, 0.0), Basis.IDENTITY)
	sim.set_start_pose(2, Vector3(80.0, 0.0, 0.0), Basis.IDENTITY)
	_lose(sim, 0)
	sim.step(_inputs(sim))
	var pod: EscapePod = sim.pods.pods[0]
	if pod.towed_by != 1:
		return "ship 1 next to the pod did not take it"
	_lose(sim, 1)
	sim.step(_inputs(sim))
	if pod.towed_by != -1:
		return "a lost ship still tows the pod"
	sim.ships[2].position = pod.position + Vector3(1.0, 0.0, 0.0)
	sim.step(_inputs(sim))
	if pod.towed_by != 2:
		return "ship 2 could not take the pod its teammate let go"
	return ""


func test_a_single_ship_run_is_unchanged() -> String:
	var plain: Sim = Sim.new(2300, 1)
	var with_rules: Sim = _sim(1)
	if plain.state_hash() != with_rules.state_hash():
		return "pod rules changed a one-ship hash"
	for sim: Sim in [plain, with_rules]:
		for i: int in 30:
			sim.step(_inputs(sim, [Vector3(0.0, 0.0, -1.0)]))
	_lose(with_rules, 0)
	if not with_rules.pods.pods.is_empty() or not with_rules.last_events.is_empty():
		return "a one-ship loss left a pod"
	plain.ships[0].hull = 0.0
	if plain.state_hash() != with_rules.state_hash():
		return "a one-ship run with pod rules hashes differently"
	return ""
