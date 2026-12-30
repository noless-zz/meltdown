extends RefCounted

## The secondaries' sight with a teammate on the nose's line (#3212, CMB-1, MP-1,
## MP-2, decision records 0021 and 0023): with friendly fire on it stands on their
## ship, where it is drawn and where a real shot ends; with it off, or alone, it is
## as `test_secondary_sight.gd` has it. Also that `CombatSights.feed` hides it with the ring.

const Sight := preload("res://tests/test_secondary_sight.gd")
const Weapons := preload("res://tests/test_secondary_weapons.gd")
const Flow := preload("res://tests/test_coop_flow_ship_sounds.gd")
## Those whose shot strikes ships. A Lumen Dart is a flare and strikes no ship and
## no robot; the sight stands on both for it all the same, as it always has.
const STRIKERS: Array[String] = ["breaker_charge", "wisp_seeker"]
const MATE: int = 1
const MATE_M: float = 30.0
## Off the middle of the line by this much, so the surface is not simply a radius nearer.
const ASIDE_M: float = 0.6
const EPSILON: float = 1e-3
const FLOWN_TICKS: int = 40


## Full thrust ahead and nothing else.
class Ahead extends ShipInputSource:
	func next_input(_tick: int) -> ShipInput:
		return ShipInput.new(Vector3i(0, 0, -1000))


## A ring that is not shown, as `feed` leaves it.
class HiddenRing extends AimReticle:
	func show_aim(pose: Transform3D, gun_direction: Vector3, robots: Array[RobotState] = [],
			weapon_range: float = 0.0) -> void:
		super(pose, gun_direction, robots, weapon_range)
		visible = false


## The room of `test_secondary_sight.gd` with a second ship `aside` off the nose's
## line, `MATE_M` ahead, and friendly fire `on`.
static func _sim(id: String, on: bool, aside: float = ASIDE_M) -> Sim:
	var sim: Sim = Sim.new(3, 2)
	sim.set_walls(BoxUnion.new([BoxBounds.new(Vector3.ONE * -60.0, Vector3.ONE * 60.0)] as Array[BoxBounds]))
	var nose: Vector3 = Sight.NOSE.normalized()
	var ship: ShipState = sim.ships[0]
	ship.position = Vector3.ZERO
	ship.orientation = Basis.looking_at(nose, Vector3.UP)
	ship.secondary_slots[0] = Weapons._weapon(id)
	ship.secondary.fill(ship.secondary_slots)
	sim.ships[MATE].position = nose * MATE_M + nose.cross(Vector3.UP).normalized() * aside
	if on:
		FriendlyFire.install(sim, _rule())
	return sim


static func _rule() -> FriendlyFire:
	return FriendlyFire.parse_json("{\"damage_factor\": 1.0}")


static func _surface_m(radius: float, aside: float = ASIDE_M) -> float:
	return MATE_M - sqrt(radius * radius - aside * aside)


static func _shown(sim: Sim) -> SecondarySight:
	var sight: SecondarySight = SecondarySight.new()
	var mates: Array[ShipState] = [sim.ships[MATE]]
	sight.show_sight(Sight._pose(sim), sim.ships[0], sim, sim.robots, true,
		SecondarySightLine.teammates_in_play(sim, mates, mates, 1.0))
	return sight


static func _shown_m(sim: Sim) -> float:
	var sight: SecondarySight = _shown(sim)
	var at: float = sight.shown_distance if sight.visible and sight.strikes else -1.0
	sight.free()
	return at


## Fires one shot and follows it to its end: the two distances its last tick ran
## between and whether it struck the teammate directly.
static func _fire(sim: Sim) -> Array:
	var inputs: Array[ShipInput] = [Weapons._input(true), ShipInput.new()]
	sim.step(inputs)
	inputs[0] = Weapons._input(false)
	var shot: Projectile = sim.projectiles[0]
	var from: float = 0.0
	while sim.projectiles.has(shot):
		from = shot.position.length()
		sim.step(inputs)
	var struck: bool = sim.last_events.any(func(event: SimEvent) -> bool:
		return event.kind == SimEvent.Kind.SHIP_HIT and event.ship == MATE)
	return [from, from + shot.velocity.length() * ShipState.TICK_DT, struck]


func test_the_shot_ends_where_the_sight_stood_in_both_settings() -> String:
	for id: String in STRIKERS:
		for on: bool in [true, false]:
			var sim: Sim = _sim(id, on)
			var at: float = _shown_m(sim)
			var surface: float = _surface_m(sim.ships[MATE].radius)
			var ended: Array = _fire(sim)
			var state: String = "%s, friendly fire %s: the sight at %.2f m, the shot ended in %.2f..%.2f m, struck %s" % [
				id, on, at, ended[0], ended[1], ended[2]]
			if ended[2] != on or at < float(ended[0]) - EPSILON or at > float(ended[1]) + EPSILON:
				return state
			if on and absf(at - surface) > EPSILON:
				return "%s; the ship's surface is at %.2f m" % [state, surface]
			if not on and at < MATE_M + 5.0:
				return state
	return ""


func test_a_ship_beside_the_line_lost_or_out_does_not_hold_it() -> String:
	var beside: Sim = _sim("breaker_charge", true, 1.2)
	var lost: Sim = _sim("breaker_charge", true)
	lost.ships[MATE].hull = 0.0
	var out: Sim = _sim("breaker_charge", true)
	out.ships[MATE].escaped = true
	var cases: Dictionary[String, Sim] = {"beside": beside, "lost": lost, "out": out}
	for case: String in cases:
		var at: float = _shown_m(cases[case])
		if at < MATE_M + 5.0:
			return "%s: the sight stands at %.2f m" % [case, at]
	return ""


func test_the_nearest_thing_on_the_line_holds_it() -> String:
	var near: Sim = _sim("breaker_charge", true)
	near.set_walls(BoxUnion.new([BoxBounds.new(Vector3.ONE * -15.0, Vector3.ONE * 15.0)] as Array[BoxBounds]))
	var at_wall: float = _shown_m(near)
	var behind: Sim = _sim("breaker_charge", true)
	behind.ships[MATE].position *= 0.5
	Sight._add_target(behind, "robot")
	var at_mate: float = _shown_m(behind)
	behind.ships[MATE].position *= 3.0
	var at_robot: float = _shown_m(behind)
	if at_wall > 20.0 or at_mate > 16.0 or at_mate < 13.0 or at_robot < 25.0 or at_robot > Sight.TARGET_M:
		return "a wall in front %.2f m, a robot behind %.2f, a robot in front %.2f" % [at_wall, at_mate, at_robot]
	return ""


## In flight, between two ticks, on a teammate who flies away along the line.
func test_it_follows_the_ship_as_it_is_drawn() -> String:
	var header: Replay = Flow._header()
	header.set_start_pose(0, Vector3.ZERO, Vector3.FORWARD)
	header.set_start_pose(MATE, Vector3(0, 0, -10), Vector3.FORWARD)
	header.friendly_fire = _rule()
	var session: LocalSession = LocalSession.new()
	var problem: String = session.fly_ships(header, [Ahead.new()] as Array[ShipInputSource])
	if problem != "":
		return problem
	_arm(session)
	for tick: int in FLOWN_TICKS:
		session.advance(ShipState.TICK_DT)
	session.advance(ShipState.TICK_DT * 0.5)
	var view: OtherShipsView = OtherShipsView.new()
	view.show_ships(session.previous_others(), session.current_others(), session.interpolation_fraction)
	var drawn: Vector3 = view.models()[0].position
	view.free()
	var ship: ShipState = session.sim.ships[MATE]
	if drawn.distance_to(ship.position) < 0.05:
		return "the ship is drawn where the last tick left it, so this proves nothing"
	var at: float = _fed(session, AimReticle.new())[1]
	var want: float = drawn.length() - ship.radius
	return "" if absf(at - want) < 0.01 else "the sight stands at %.3f m, the drawn ship's surface at %.3f" % [at, want]


func test_the_sight_is_hidden_when_the_ring_is() -> String:
	var session: LocalSession = LevelStart.tunnel_session(LatestInputSource.new())
	_arm(session)
	session.advance(ShipState.TICK_DT)
	var shown: bool = _fed(session, AimReticle.new())[0]
	var hidden: bool = not _fed(session, HiddenRing.new())[0]
	return "" if shown and hidden else "with the ring: shown %s; without it: hidden %s" % [shown, hidden]


static func _arm(session: LocalSession) -> void:
	var ship: ShipState = session.sim.ships[0]
	ship.secondary_slots[0] = Weapons._weapon("breaker_charge")
	ship.secondary.fill(ship.secondary_slots)


## Feeds a pair of sights with `ring` once: whether the sight shows, and its distance.
static func _fed(session: LocalSession, ring: AimReticle) -> Array:
	var world: Node3D = Node3D.new()
	var sights: CombatSights = CombatSights.new()
	sights.attach(world)
	sights.aim_reticle.free()
	sights.aim_reticle = ring
	world.add_child(ring)
	sights.feed(session, ComfortWiring.interpolated_pose(session.previous_ship(), session.current_ship(),
		session.interpolation_fraction))
	var result: Array = [sights.secondary_sight.visible, sights.secondary_sight.shown_distance]
	world.free()
	return result
