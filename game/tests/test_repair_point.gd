extends RefCounted

## The co-op repair point (COOP-3, GEN-1, #2301): every generated co-op level
## has one a ship can reach, a towed pod brought there restores its pilot's ship
## with its fitting, and a one-ship level is unchanged.

const RULES_PATH: String = "res://data/coop/pod.json"
const PULSE: String = "res://data/weapons/pulse_cannon.json"
const SEEDS: Array[int] = [1, 2, 3, 12345]


static func _rules() -> EscapePodRules:
	return EscapePodRules.parse_json(FileAccess.get_file_as_string(RULES_PATH))


static func _idle(sim: Sim) -> void:
	var inputs: Array[ShipInput] = []
	for i: int in sim.ships.size():
		inputs.append(ShipInput.new())
	sim.step(inputs)


static func _restored(sim: Sim) -> Array[SimEvent]:
	var found: Array[SimEvent] = []
	for event: SimEvent in sim.last_events:
		if event.kind == SimEvent.Kind.SHIP_RESTORED:
			found.append(event)
	return found


func test_every_generated_coop_level_has_a_reachable_repair_point() -> String:
	var radius: float = ShipState.new().radius
	for level_seed: int in SEEDS:
		var level: LevelDef = SeedLevel.load_level(level_seed)
		if level == null or level.error != "":
			return "seed %d did not build a validated level" % level_seed
		var point: Vector3 = RepairPoint.of(level, 2)
		if point != level.start_position():
			return "seed %d put the repair point at %s, not the start %s" \
					% [level_seed, point, level.start_position()]
		var problem: String = RepairPoint.check(level, point, radius)
		if problem != "":
			return "seed %d: %s" % [level_seed, problem]
		if RepairPoint.of(level, 1) != Vector3.INF:
			return "seed %d placed a repair point for one ship" % level_seed
	return ""


func test_a_pod_towed_to_the_repair_point_restores_its_ship_there() -> String:
	var rules: EscapePodRules = _rules()
	var repair: Vector3 = Vector3(0.0, 0.0, -40.0)
	var sim: Sim = Sim.new(2301, 2)
	if EscapePods.install(sim, rules, repair) != "":
		return "pod rules refused"
	sim.ships[0].primary_slots[0] = WeaponDef.parse_json(FileAccess.get_file_as_string(PULSE))
	sim.set_start_pose(0, Vector3(20.0, 0.0, 0.0), Basis.IDENTITY)
	sim.set_start_pose(1, Vector3(20.0 + rules.tow_reach - 1.0, 0.0, 0.0), Basis.IDENTITY)
	var fitted: WeaponDef = sim.ships[0].primary_slots[0]
	var live: Array[bool] = ExitRule.live_ships(sim)
	sim.ships[0].hull = 0.0
	sim.ships[0].shield = 0.0
	EscapePods.step(sim, live)
	_idle(sim)
	if sim.pods.pods.size() != 1 or sim.pods.pods[0].towed_by != 1:
		return "ship 1 did not take ship 0's pod in tow"
	# Ship 1 carries the pod to the repair point.
	sim.ships[1].position = repair + Vector3(0.0, 0.0, -rules.trail)
	var events: Array[SimEvent] = []
	# About 45 m at the tow speed: well under ten seconds.
	for i: int in 600:
		_idle(sim)
		events.append_array(_restored(sim))
		if not events.is_empty():
			break
	if events.size() != 1 or events[0].ship != 0 or events[0].magnitude != 1.0:
		return "restore events %s, expected one for ship 0 towed by ship 1" % [events]
	var ship: ShipState = sim.ships[0]
	if ship.is_destroyed() or not is_equal_approx(ship.hull, ship.max_hull * rules.restore_hull):
		return "restored hull %f, expected %f" % [ship.hull, ship.max_hull * rules.restore_hull]
	if ship.position.distance_to(repair) > 0.5:
		return "restored at %s, expected the repair point %s" % [ship.position, repair]
	if ship.primary_slots[0] != fitted:
		return "the restored ship lost its fitting"
	if not sim.pods.pods.is_empty():
		return "the pod is still there after the restore"
	# Its one pod for the level is spent.
	var again: Array[bool] = ExitRule.live_ships(sim)
	ship.hull = 0.0
	EscapePods.step(sim, again)
	return "" if sim.pods.pods.is_empty() else "a restored ship lost again left a second pod"


func test_a_floating_pod_at_the_repair_point_is_not_restored() -> String:
	var sim: Sim = Sim.new(2301, 2)
	EscapePods.install(sim, _rules(), Vector3.ZERO)
	sim.set_start_pose(1, Vector3(80.0, 0.0, 0.0), Basis.IDENTITY)
	var live: Array[bool] = ExitRule.live_ships(sim)
	sim.ships[0].hull = 0.0
	EscapePods.step(sim, live)
	for i: int in 10:
		_idle(sim)
	return "" if sim.ships[0].is_destroyed() and sim.pods.pods.size() == 1 \
			else "a pod no one towed restored its ship"


func test_a_one_ship_level_is_unchanged() -> String:
	var level: LevelDef = SeedLevel.load_level(SEEDS[0])
	var plain: Sim = Sim.new(9, 1)
	var with_pods: Sim = Sim.new(9, 1)
	EscapePods.install(with_pods, _rules(), RepairPoint.of(level, 1))
	for i: int in 20:
		_idle(plain)
		_idle(with_pods)
	return "" if plain.state_hash() == with_pods.state_hash() else "pod rules changed a one-ship hash"
