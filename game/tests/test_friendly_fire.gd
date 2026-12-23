extends RefCounted

## Friendly fire's direct hits (#2932, MP-1, CMB-1, ARC-4): off a shot passes
## through a teammate; on it hits the nearest thing in its way, never its own
## ship nor one that is gone, for the damage times the factor, shield first.
## Blasts and homing are in `test_friendly_fire_blast.gd`, the replay line in
## `test_replay_friendly_fire_line.gd`.

const DRONE: String = "res://data/robots/drone.json"
const RULE_FILE: String = "res://data/coop/friendly_fire.json"
const AHEAD: Vector3 = Vector3(0.0, 0.0, -30.0)
const DAMAGE: float = 5.0


func _rule(factor: float = 1.0) -> FriendlyFire:
	var rule: FriendlyFire = FriendlyFire.new()
	rule.damage_factor = factor
	return rule


## `ships` ships in open space, ship 0 at the origin and every other out of the
## way, with `rule`.
func _sim(ships: int, rule: FriendlyFire) -> Sim:
	var sim: Sim = Sim.new(1, ships)
	for i: int in range(1, ships):
		sim.ships[i].position = Vector3(100.0 * i, 0.0, 0.0)
	FriendlyFire.install(sim, rule)
	return sim


func _drone_at(sim: Sim, position: Vector3) -> void:
	sim.spawn_robot(RobotDef.parse_json(FileAccess.get_file_as_string(DRONE)), position, Basis.IDENTITY)


func _reactor(z_mm: int) -> ReactorState:
	var reactor: ReactorState = ReactorState.new()
	reactor.position_mm = Vector3i(0, 0, z_mm)
	reactor.max_hull = 100.0
	reactor.hull = 100.0
	return reactor


## Lets a shot of ship `owner` fly 20 m along -z, from 10 m before `AHEAD` to
## 10 m past it, in one tick, and returns the events.
func _shoot(sim: Sim, owner: int = 0) -> Array[SimEvent]:
	sim.projectiles.append(Projectile.new(AHEAD + Vector3(0.0, 0.0, 10.0),
		Vector3(0.0, 0.0, -1200.0), owner, 60, DAMAGE))
	var events: Array[SimEvent] = []
	ProjectileHits.advance(sim, events, {})
	return events


func _is_hit_on(events: Array[SimEvent], ship: int) -> bool:
	return events.size() == 1 and events[0].kind == SimEvent.Kind.SHIP_HIT and events[0].ship == ship


func test_off_by_default_a_shot_passes_through_a_teammate() -> String:
	var sim: Sim = Sim.new(1, 2)
	if sim.rules.friendly_fire != null:
		return "a new sim has friendly fire on"
	sim.ships[1].position = AHEAD
	var before: int = sim.ships[1].state_hash()
	var events: Array[SimEvent] = _shoot(sim)
	if not events.is_empty() or sim.projectiles.size() != 1 or sim.ships[1].state_hash() != before:
		return "the shot touched the teammate"
	return ""


func test_on_a_shot_hits_the_teammate_and_is_gone() -> String:
	var sim: Sim = _sim(3, _rule())
	sim.ships[2].position = AHEAD
	var shield: float = sim.ships[2].shield
	var events: Array[SimEvent] = _shoot(sim)
	if not _is_hit_on(events, 2) or not sim.projectiles.is_empty():
		return "expected one SHIP_HIT on ship 2 and no shot left, got %s" % [events]
	if events[0].magnitude != DAMAGE or not events[0].vector.is_equal_approx(Vector3.FORWARD):
		return "the event says %s" % events[0]
	if not is_equal_approx(sim.ships[2].shield, shield - DAMAGE) or sim.ships[2].hull != sim.ships[2].max_hull:
		return "the damage did not go to the shield first"
	return ""


func test_the_factor_scales_the_damage_and_the_event() -> String:
	var sim: Sim = _sim(2, _rule(0.5))
	sim.ships[1].position = AHEAD
	sim.ships[1].shield = 1.0
	var hull: float = sim.ships[1].hull
	var events: Array[SimEvent] = _shoot(sim)
	if not _is_hit_on(events, 1) or not is_equal_approx(events[0].magnitude, DAMAGE * 0.5):
		return "expected a hit for half the damage, got %s" % [events]
	if sim.ships[1].shield != 0.0 or not is_equal_approx(sim.ships[1].hull, hull - (DAMAGE * 0.5 - 1.0)):
		return "shield %s, hull %s" % [sim.ships[1].shield, sim.ships[1].hull]
	return ""


func test_own_escaped_and_destroyed_ships_are_never_hit() -> String:
	var own: Sim = _sim(2, _rule())
	own.ships[0].position = AHEAD
	if not _shoot(own).is_empty():
		return "the shot hit the ship that fired it"
	var escaped: Sim = _sim(2, _rule())
	escaped.ships[1].position = AHEAD
	escaped.ships[1].escaped = true
	if not _shoot(escaped).is_empty():
		return "the shot hit an escaped ship"
	var wreck: Sim = _sim(2, _rule())
	wreck.ships[1].position = AHEAD
	wreck.ships[1].hull = 0.0
	if not _shoot(wreck).is_empty() or wreck.projectiles.size() != 1:
		return "the shot hit a destroyed ship"
	return ""


func test_the_nearest_robot_or_ship_takes_the_hit() -> String:
	for ship_first: bool in [true, false]:
		var sim: Sim = _sim(3, _rule())
		var near: Vector3 = AHEAD + Vector3(0.0, 0.0, 5.0)
		sim.ships[1].position = near if ship_first else AHEAD
		sim.ships[2].position = AHEAD - Vector3(0.0, 0.0, 5.0)
		_drone_at(sim, AHEAD if ship_first else near)
		var hull: float = sim.robots[0].hull
		var events: Array[SimEvent] = _shoot(sim)
		if ship_first and (not _is_hit_on(events, 1) or sim.robots[0].hull != hull):
			return "with the ship nearer, got %s" % [events]
		if not ship_first and (events.is_empty() or events[0].kind != SimEvent.Kind.ROBOT_HIT \
				or sim.ships[1].shield != sim.ships[1].max_shield):
			return "with the robot nearer, got %s" % [events]
	return ""


func test_the_nearest_of_reactor_and_ship_takes_the_hit() -> String:
	for ship_first: bool in [true, false]:
		var sim: Sim = _sim(2, _rule())
		sim.set_reactor(_reactor(-30000))
		sim.ships[1].position = AHEAD + Vector3(0.0, 0.0, 5.0 if ship_first else -5.0)
		var hull: float = sim.reactor.hull
		var events: Array[SimEvent] = _shoot(sim)
		if ship_first and (not _is_hit_on(events, 1) or sim.reactor.hull != hull):
			return "with the ship nearer, got %s" % [events]
		if not ship_first and (not events.is_empty() or sim.reactor.hull != hull - DAMAGE):
			return "with the reactor nearer, got %s and hull %s" % [events, sim.reactor.hull]
	return ""


func test_exact_ties_go_robot_then_reactor_then_the_lower_ship() -> String:
	# Every target holds the shot's start, so each is entered at exactly 0.
	var start: Vector3 = AHEAD + Vector3(0.0, 0.0, 10.0)
	var sim: Sim = _sim(3, _rule())
	sim.ships[1].position = start
	sim.ships[2].position = start
	if not _is_hit_on(_shoot(sim), 1):
		return "a tie between ships did not go to the lower index"
	sim.set_reactor(_reactor(-20000))
	var hull: float = sim.reactor.hull
	if not _shoot(sim).is_empty() or sim.reactor.hull != hull - DAMAGE:
		return "a tie with the reactor did not go to the reactor"
	_drone_at(sim, start)
	var events: Array[SimEvent] = _shoot(sim)
	if events.is_empty() or events[0].kind != SimEvent.Kind.ROBOT_HIT or sim.reactor.hull != hull - DAMAGE:
		return "a tie with a robot did not go to the robot"
	return ""


func test_a_wide_shot_reaches_further_as_it_does_for_robots() -> String:
	for size: float in [0.0, 0.5]:
		var sim: Sim = _sim(2, _rule())
		sim.ships[1].position = AHEAD + Vector3(sim.ships[1].radius + 0.3, 0.0, 0.0)
		var shot: Projectile = Projectile.new(AHEAD + Vector3(0.0, 0.0, 10.0),
			Vector3(0.0, 0.0, -1200.0), 0, 60, DAMAGE)
		shot.shot_radius = size
		sim.projectiles.append(shot)
		var events: Array[SimEvent] = []
		ProjectileHits.advance(sim, events, {})
		if events.is_empty() == (size > 0.0):
			return "a shot %s m wide gave %s" % [size, events]
	return ""


func test_a_wall_between_two_ships_stops_the_shot() -> String:
	var sim: Sim = Sim.new(1, 2, BoxBounds.new(Vector3(-5.0, -5.0, -27.0), Vector3(5.0, 5.0, 5.0)))
	FriendlyFire.install(sim, _rule())
	sim.ships[1].position = AHEAD
	if not _shoot(sim).is_empty() or not sim.projectiles.is_empty():
		return "the shot went through the wall"
	return ""


func test_the_shipped_file_reads_and_bad_ones_name_the_key() -> String:
	var shipped: FriendlyFire = FriendlyFire.parse_json(FileAccess.get_file_as_string(RULE_FILE))
	if shipped.error != "" or shipped.damage_factor != 1.0:
		return "the shipped rule: '%s', factor %s" % [shipped.error, shipped.damage_factor]
	var cases: Dictionary = {
		"[]": "top level", "{": "invalid JSON", "{}": "missing key \"damage_factor\"",
		"{\"damage_factor\":1,\"x\":1}": "unknown key \"x\"",
		"{\"damage_factor\":true}": "must be a number", "{\"damage_factor\":0}": "above 0",
		"{\"damage_factor\":-1}": "above 0", "{\"damage_factor\":10.5}": "at most",
	}
	for text: String in cases:
		if not FriendlyFire.parse_json(text).error.contains(cases[text]):
			return "%s: got '%s'" % [text, FriendlyFire.parse_json(text).error]
	return ""


func test_it_is_set_only_before_the_first_tick() -> String:
	var sim: Sim = Sim.new(1, 1)
	var rule: FriendlyFire = _rule()
	if FriendlyFire.install(sim, FriendlyFire.parse_json("[]")) == "" or sim.rules.friendly_fire != null:
		return "a broken rule was taken"
	if FriendlyFire.install(sim, rule) != "" or sim.rules.friendly_fire != rule:
		return "a good rule was refused"
	var inputs: Array[ShipInput] = [ShipInput.new()]
	sim.step(inputs)
	if FriendlyFire.install(sim, null) == "" or sim.rules.friendly_fire != rule:
		return "the rule changed after the first tick"
	return ""
