extends RefCounted

## Robots hold their fire in a run level's first seconds (#3098, CMB-3, GEN-3):
## they still wake, turn and move, the first shot comes once the time is over, a
## ship that hits a robot may be shot at from then on and only that ship, and a
## sim without the rule flies as before. `test_hold_fire_levels.gd` flies the
## generated levels.

const DRONE: String = "res://data/robots/drone.json"
const HOLD_TICKS: int = 120
const WINDUP: int = 10


func _rule(seconds: float = 2.0) -> HoldFire:
	return HoldFire.parse_json("{\"seconds\": %s}" % seconds)


func _weapon(interval: int) -> WeaponDef:
	return WeaponDef.parse_json(JSON.stringify({"fire_interval_ticks": interval, "energy_cost": 0.0,
		"projectile_speed": 60.0, "lifetime": 2.0, "damage": 1.0, "windup_ticks": WINDUP}))


## `ships` side by side, 6 m apart, and one armed robot that chases, 30 m ahead of
## ship 0 with its back to it.
func _sim(rule: HoldFire, ships: int = 1) -> Sim:
	var sim: Sim = Sim.new(1, ships)
	for index: int in ships:
		sim.set_start_pose(index, Vector3(6.0 * index, 0.0, 0.0), Basis.IDENTITY)
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DRONE))
	data["movement"] = "chase"
	var def: RobotDef = RobotDef.parse_json(JSON.stringify(data))
	sim.spawn_robot(def, Vector3(0.0, 0.0, -30.0), Basis.IDENTITY, _weapon(5))
	HoldFire.install(sim, rule)
	return sim


func _step(sim: Sim, shooter: int = -1) -> void:
	var inputs: Array[ShipInput] = []
	for index: int in sim.ships.size():
		var input: ShipInput = ShipInput.new()
		input.fire_primary = index == shooter
		inputs.append(input)
	sim.step(inputs)


## The tick on which a robot first has a shot in the air within `limit`, or -1.
func _first_shot(sim: Sim, limit: int) -> int:
	while sim.tick < limit:
		var at: int = sim.tick
		_step(sim)
		for shot: Projectile in sim.projectiles:
			if shot.is_robot_owned():
				return at
	return -1


func test_the_first_shot_waits_for_the_time() -> String:
	var without: int = _first_shot(_sim(null), 300)
	if without < 0 or without >= HOLD_TICKS:
		return "without the rule the robot first shot on tick %d, so this proves nothing" % without
	var with_rule: int = _first_shot(_sim(_rule()), 300)
	# The wind-up the pilot sees starts once the time is over too.
	if with_rule != HOLD_TICKS + WINDUP:
		return "with the rule the robot first shot on tick %d, expected %d" % [with_rule, HOLD_TICKS + WINDUP]
	return ""


func test_robots_still_wake_turn_and_move() -> String:
	var sim: Sim = _sim(_rule())
	var robot: RobotState = sim.robots[0]
	var from: Vector3 = robot.position
	while sim.tick < HOLD_TICKS:
		_step(sim)
	if not robot.awake or robot.position.distance_to(from) < 1.0:
		return "awake %s, moved %.2f m" % [robot.awake, robot.position.distance_to(from)]
	if robot.forward().dot((sim.ships[0].position - robot.position).normalized()) < 0.9:
		return "the robot did not turn to the ship"
	return "" if not robot.is_winding_up() else "it winds up for a shot it may not fire"


func test_a_ship_that_hits_a_robot_draws_fire() -> String:
	var sim: Sim = _sim(_rule(10.0))
	sim.ships[0].primary_slots[0] = _weapon(200)
	var hit_at: int = -1
	while sim.tick < 300:
		_step(sim, 0)
		for event: SimEvent in sim.last_events:
			if event.kind == SimEvent.Kind.ROBOT_HIT and hit_at < 0:
				hit_at = sim.tick
		for shot: Projectile in sim.projectiles:
			if shot.is_robot_owned():
				if hit_at < 0:
					return "the robot shot on tick %d, before it was hit" % sim.tick
				return "" if sim.fire_drawn_by == 1 else "drawn by %d" % sim.fire_drawn_by
	return "hit on tick %d and never shot back" % hit_at


func test_only_the_ship_that_hit_may_be_shot_at() -> String:
	var sim: Sim = _sim(_rule(), 2)
	sim.fire_drawn_by = 1 << 1
	if HoldFire.allowed(sim, sim.ships[0]) != null:
		return "a ship that hit nothing may be shot at"
	if HoldFire.allowed(sim, sim.ships[1]) != sim.ships[1]:
		return "the ship that hit a robot may not be shot at"
	while sim.tick < HOLD_TICKS:
		_step(sim)
	return "" if HoldFire.allowed(sim, sim.ships[0]) == sim.ships[0] else "the time never ends"


## The idle ship is nearer to the robot than the one that hits it, and must be no
## shield: the robot answers before the time is over, and only the shooter.
func test_an_idle_teammate_does_not_shield_the_shooter() -> String:
	var sim: Sim = _sim(_rule(10.0), 2)
	var shooter: ShipState = sim.ships[0]
	var idle: ShipState = sim.ships[1]
	shooter.primary_slots[0] = _weapon(200)
	sim.set_start_pose(1, Vector3(12.0, 0.0, -25.0), Basis.IDENTITY)
	while sim.tick < 400:
		_step(sim, 0)
		if sim.nearest_live_ship(sim.robots[0].position) != idle:
			return "on tick %d the idle ship is not the nearer one, so this proves nothing" % sim.tick
		for shot: Projectile in sim.projectiles:
			if not shot.is_robot_owned():
				continue
			var to_shooter: float = shot.velocity.angle_to(shooter.position - shot.position)
			var to_idle: float = shot.velocity.angle_to(idle.position - shot.position)
			if sim.fire_drawn_by != 1:
				return "drawn by %d when the robot shot" % sim.fire_drawn_by
			return "" if to_shooter < to_idle else "the robot shot at the idle ship"
	return "the robot never shot back in %d ticks" % sim.tick


## With nobody left who drew fire the robots turn to the nearest ship again, and
## still may not shoot at it.
func test_a_lost_shooter_leaves_the_others_safe() -> String:
	var sim: Sim = _sim(_rule(), 2)
	sim.fire_drawn_by = 1
	if HoldFire.target_from(sim, sim.ships[1].position) != sim.ships[0]:
		return "the ship that drew fire is not the target"
	sim.ships[0].hull = 0.0
	var target: ShipState = HoldFire.target_from(sim, sim.ships[0].position)
	if target != sim.ships[1] or HoldFire.allowed(sim, target) != null:
		return "the robots do not turn to the ship left, or may shoot at it"
	return ""


## Who drew fire early is state: a desync shows in the hash, and a snapshot and
## the bytes a rejoining headset gets both carry it (ARC-2, MP-8).
func test_who_drew_fire_is_hashed_and_travels() -> String:
	var sim: Sim = _sim(_rule(), 2)
	_step(sim)
	var before: int = sim.state_hash()
	var snapshot: SimSnapshot = SimSnapshot.take(sim)
	sim.fire_drawn_by = 2
	if sim.state_hash() == before:
		return "the hash does not show who drew fire"
	var other: Sim = _sim(_rule(), 2)
	var problem: String = SimWire.decode(SimWire.encode(sim), other)
	if problem != "" or other.fire_drawn_by != 2 or other.state_hash() != sim.state_hash():
		return "over the wire: drawn by %d '%s'" % [other.fire_drawn_by, problem]
	snapshot.restore(sim)
	return "" if sim.fire_drawn_by == 0 and sim.state_hash() == before else "the snapshot lost it"


func test_the_rule_is_set_before_the_first_tick() -> String:
	var sim: Sim = _sim(null)
	_step(sim)
	if HoldFire.install(sim, _rule()) == "" or sim.rules.hold_fire != null:
		return "the rule was set after the first tick"
	return "" if HoldFire.install(_sim(null), HoldFire.parse_json("{}")) != "" else "a refused rule was set"


func test_bad_files_are_refused_with_the_key() -> String:
	var cases: Dictionary[String, String] = {
		"{": "invalid JSON",
		"[]": "top level must be a JSON object",
		"{}": "missing key \"seconds\"",
		"{\"seconds\": 3, \"x\": 1}": "unknown key \"x\"",
		"{\"seconds\": true}": "must be a number",
		"{\"seconds\": 0}": "must be above 0",
		"{\"seconds\": 31}": "at most 30",
	}
	for text: String in cases:
		var error: String = HoldFire.parse_json(text).error
		if not error.contains(cases[text]):
			return "%s gave '%s'" % [text, error]
	var shipped: HoldFire = RunLevelRules.read_hold_fire(RunLevelRules.HOLD_FIRE_FILE)
	if shipped == null or shipped.ticks() != 180:
		return "the shipped file does not hold fire for 3 seconds"
	return "" if RunLevelRules.read_hold_fire("user://t3098_missing.json") == null else "a missing file gave a rule"
