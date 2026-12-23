extends RefCounted

## Ships bounce off each other (#2743, FLT-3, MP-1, ARC-2): a pair that touches
## is parted half each, the closing speed is turned back and hurts as a wall
## hit does, and both ships report it. That the walls keep the last word is in
## `test_ship_bump_walls.gd`, the network in `test_ship_bump_network.gd`.

const POD_RULES: String = "res://data/coop/pod.json"
## Rounding room in metres and metres per second.
const SLACK: float = 0.001


## Open space with one ship at each of `positions`, moving at `velocities`.
static func sim_of(positions: Array[Vector3], velocities: Array[Vector3]) -> Sim:
	var sim: Sim = Sim.new(2743, positions.size())
	for i: int in positions.size():
		sim.set_start_pose(i, positions[i], Basis.IDENTITY)
		sim.ships[i].velocity = velocities[i]
		# Damping would blur the speeds the tests compare, and the shield's
		# recharge the damage.
		sim.ships[i].damping = 0.0
		sim.ships[i].shield_recharge = 0.0
	return sim


static func idle(sim: Sim) -> void:
	var inputs: Array[ShipInput] = []
	for i: int in sim.ships.size():
		inputs.append(ShipInput.new())
	sim.step(inputs)


## The ships that reported a WALL_IMPACT on the last tick, in event order.
static func hits(sim: Sim) -> Array[SimEvent]:
	return sim.last_events.filter(func(event: SimEvent) -> bool:
		return event.kind == SimEvent.Kind.WALL_IMPACT)


static func damage(ship: ShipState) -> float:
	return (ship.max_shield - ship.shield) + (ship.max_hull - ship.hull)


static func gap(sim: Sim, a: int, b: int) -> float:
	return sim.ships[a].position.distance_to(sim.ships[b].position) \
		- sim.ships[a].radius - sim.ships[b].radius


func test_two_ships_head_on_bounce_apart_and_both_are_hit() -> String:
	var sim: Sim = sim_of([Vector3.ZERO, Vector3(0, 0, -2.1)], [Vector3(0, 0, -10), Vector3(0, 0, 10)])
	idle(sim)
	if gap(sim, 0, 1) < -SLACK:
		return "the ships still overlap by %f m" % -gap(sim, 0, 1)
	# 20 m/s closing, half of it kept: each flies back at 5 m/s.
	if not sim.ships[0].velocity.is_equal_approx(Vector3(0, 0, 5)) \
			or not sim.ships[1].velocity.is_equal_approx(Vector3(0, 0, -5)):
		return "velocities after: %s and %s" % [sim.ships[0].velocity, sim.ships[1].velocity]
	var middle: Vector3 = (sim.ships[0].position + sim.ships[1].position) * 0.5
	if middle.distance_to(Vector3(0, 0, -1.05)) > SLACK:
		return "the push was not half each: the middle moved to %s" % middle
	var seen: Array[SimEvent] = hits(sim)
	if seen.size() != 2 or seen[0].ship != 0 or seen[1].ship != 1:
		return "%d wall impacts, expected one for each ship in order" % seen.size()
	if not seen[0].vector.is_equal_approx(Vector3.BACK) or not seen[1].vector.is_equal_approx(Vector3.FORWARD):
		return "the normals %s and %s do not point away from the other ship" % [seen[0].vector, seen[1].vector]
	for i: int in 2:
		var ship: ShipState = sim.ships[i]
		if absf(seen[i].magnitude - 20.0) > SLACK:
			return "ship %d reported %f m/s, expected 20" % [i, seen[i].magnitude]
		if absf(damage(ship) - 20.0 * ship.wall_damage_per_speed) > SLACK:
			return "ship %d lost %f, a wall hit at 20 m/s costs %f" % [i, damage(ship),
				20.0 * ship.wall_damage_per_speed]
	return ""


func test_a_ship_flown_into_a_resting_one_passes_on_speed_and_keeps_momentum() -> String:
	var sim: Sim = sim_of([Vector3.ZERO, Vector3(2.1, 0, 0)], [Vector3(12, 0, 0), Vector3.ZERO])
	idle(sim)
	if not sim.ships[0].velocity.is_equal_approx(Vector3(3, 0, 0)) \
			or not sim.ships[1].velocity.is_equal_approx(Vector3(9, 0, 0)):
		return "velocities after: %s and %s, expected 3 and 9" % [sim.ships[0].velocity, sim.ships[1].velocity]
	return ""


func test_speed_along_the_contact_is_kept() -> String:
	var sim: Sim = sim_of([Vector3.ZERO, Vector3(2.05, 0, 0)], [Vector3(6, 0, 0), Vector3.ZERO])
	# Both slide the same way, so the line between them stays along x.
	sim.ships[0].velocity.z = -15.0
	sim.ships[1].velocity.z = -15.0
	idle(sim)
	for ship: ShipState in sim.ships:
		if absf(ship.velocity.z + 15.0) > SLACK:
			return "speed along the contact went from -15 to %f" % ship.velocity.z
	return "" if hits(sim).size() == 2 else "the ships never touched"


func test_each_ship_uses_its_own_damage_and_the_pair_the_mean_restitution() -> String:
	var sim: Sim = sim_of([Vector3.ZERO, Vector3(2.1, 0, 0)], [Vector3(10, 0, 0), Vector3.ZERO])
	sim.ships[0].wall_restitution = 1.0
	sim.ships[1].wall_damage_per_speed = 2.0
	idle(sim)
	var apart: float = sim.ships[1].velocity.x - sim.ships[0].velocity.x
	if absf(apart - 7.5) > SLACK:
		return "the ships part at %f m/s, expected 7.5 of 10" % apart
	if absf(damage(sim.ships[0]) - 5.0) > SLACK or absf(damage(sim.ships[1]) - 20.0) > SLACK:
		return "damage %f and %f, expected 5 and 20" % [damage(sim.ships[0]), damage(sim.ships[1])]
	return ""


func test_a_light_touch_bounces_but_does_no_damage() -> String:
	var sim: Sim = sim_of([Vector3.ZERO, Vector3(2.02, 0, 0)], [Vector3(3.5, 0, 0), Vector3.ZERO])
	idle(sim)
	if hits(sim).size() != 2:
		return "%d wall impacts for a light touch" % hits(sim).size()
	if damage(sim.ships[0]) != 0.0 or damage(sim.ships[1]) != 0.0:
		return "a 3.5 m/s touch cost %f and %f" % [damage(sim.ships[0]), damage(sim.ships[1])]
	return ""


## The best nozzle and manifold together give more than 50 m/s each; faster
## still, two ships would swap places between one tick and the next.
func test_ships_too_fast_to_overlap_on_any_tick_still_bounce() -> String:
	for speed: float in [54.0, 100.0, 300.0]:
		for start: float in [2.01, 2.5, 3.3]:
			var sim: Sim = sim_of([Vector3.ZERO, Vector3(0.3, 0, -start)],
				[Vector3(0, 0, -speed), Vector3(0, 0, speed)])
			for ship: ShipState in sim.ships:
				ship.max_speed = 300.0
			for tick: int in 3:
				idle(sim)
				if sim.ships[0].position.z <= sim.ships[1].position.z:
					return "at %.0f m/s from %.2f m the ships passed through each other" % [speed, start]
	return ""


func test_escaped_and_destroyed_ships_touch_nobody() -> String:
	for gone: String in ["escaped", "destroyed"]:
		var sim: Sim = sim_of([Vector3.ZERO, Vector3(0.5, 0, 0)], [Vector3.ZERO, Vector3.ZERO])
		if gone == "escaped":
			sim.ships[1].escaped = true
		else:
			sim.ships[1].hull = 0.0
		idle(sim)
		if sim.ships[0].position != Vector3.ZERO or not hits(sim).is_empty():
			return "a live ship was pushed to %s by one %s" % [sim.ships[0].position, gone]
	return ""


func test_a_floating_pod_touches_nobody() -> String:
	var sim: Sim = sim_of([Vector3(0, 0, 0.5), Vector3.ZERO], [Vector3(0, 0, -1), Vector3.ZERO])
	EscapePods.install(sim, EscapePodRules.parse_json(FileAccess.get_file_as_string(POD_RULES)))
	sim.ships[1].hull = 0.0
	sim.pods.ejected[1] = true
	sim.pods.pods.append(EscapePod.new(1, Vector3.ZERO))
	for tick: int in 60:
		idle(sim)
		if not hits(sim).is_empty():
			return "a ship hit the pod on tick %d" % tick
	return "" if absf(sim.ships[0].position.z + 0.5) < 0.01 else \
		"the pod slowed the ship: it is at %s" % sim.ships[0].position


func test_ships_side_by_side_at_the_start_do_not_touch() -> String:
	var problem: Array[String] = []
	var header: Replay = CoopStart.header(ServerMain.header_for(2392, 1, problem), 4)
	if header == null:
		return "no co-op header: %s" % [problem]
	var sim: Sim = header.run()
	var starts: Array[Vector3] = []
	for ship: ShipState in sim.ships:
		starts.append(ship.position)
	for tick: int in 30:
		idle(sim)
		if not hits(sim).is_empty():
			return "ship %d was hit at the start" % hits(sim)[0].ship
	for i: int in 4:
		if sim.ships[i].position != starts[i]:
			return "ship %d was moved from its start" % i
	return ""


## A towed pod brings its ship back at the repair point, wherever the tower is:
## here on the very same spot, and a little off it.
func test_a_ship_restored_on_top_of_another_is_pushed_clear() -> String:
	for offset: Vector3 in [Vector3.ZERO, Vector3(0.2, 0.0, 0.1)]:
		var sim: Sim = sim_of([offset, Vector3(50, 0, 0)], [Vector3.ZERO, Vector3.ZERO])
		EscapePods.install(sim, EscapePodRules.parse_json(FileAccess.get_file_as_string(POD_RULES)), Vector3.ZERO)
		sim.ships[1].hull = 0.0
		sim.pods.ejected[1] = true
		var pod: EscapePod = EscapePod.new(1, Vector3.ZERO)
		pod.towed_by = 0
		sim.pods.pods.append(pod)
		idle(sim)
		if sim.ships[1].is_destroyed():
			return "the ship was not restored"
		idle(sim)
		if gap(sim, 0, 1) < -SLACK:
			return "still %f m inside each other a tick after the restore" % -gap(sim, 0, 1)
		if damage(sim.ships[0]) != 0.0:
			return "the restore hurt the ship that towed the pod"
	return ""


func test_a_ship_lost_to_a_bump_leaves_its_pod() -> String:
	var sim: Sim = sim_of([Vector3.ZERO, Vector3(2.1, 0, 0)], [Vector3(15, 0, 0), Vector3.ZERO])
	EscapePods.install(sim, EscapePodRules.parse_json(FileAccess.get_file_as_string(POD_RULES)))
	sim.ships[1].shield = 0.0
	sim.ships[1].hull = 1.0
	idle(sim)
	var kinds: Array[SimEvent.Kind] = []
	for event: SimEvent in sim.last_events:
		if event.ship == 1:
			kinds.append(event.kind)
	return "" if kinds == [SimEvent.Kind.WALL_IMPACT, SimEvent.Kind.SHIP_DESTROYED, SimEvent.Kind.POD_EJECTED] \
		else "ship 1's events: %s" % [kinds]
