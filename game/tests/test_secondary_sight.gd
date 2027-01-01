extends RefCounted

## The secondaries' own sight (#3157, CMB-1, CMB-6, MP-2): shown only with a
## round to fire, on the nose where a real shot passes, never with the guns or
## the head. Its look and its drawing: `test_secondary_sight_look.gd`.

const Weapons := preload("res://tests/test_secondary_weapons.gd")
const SECONDARIES: Array[String] = ["breaker_charge", "wisp_seeker", "lumen_dart"]
const EPSILON: float = 1e-3
## The robot, reactor and debris stand here, off every axis.
const NOSE: Vector3 = Vector3(0.3, 0.2, -1.0)
const TARGET_M: float = 30.0


## A sim in one wide room with `ids` in the secondary slots and the ship
## turned so no wall is square to its nose.
static func _sim(ids: Array[String], half_m: float = 60.0) -> Sim:
	var sim: Sim = Weapons._armed(Weapons._weapon(ids[0]), Weapons._weapon(ids[1]) if ids.size() > 1 else null)
	sim.set_walls(BoxUnion.new([BoxBounds.new(Vector3.ONE * -half_m, Vector3.ONE * half_m)] as Array[BoxBounds]))
	sim.ships[0].orientation = Basis.looking_at(NOSE.normalized(), Vector3.UP)
	return sim


static func _pose(sim: Sim) -> Transform3D:
	return Transform3D(sim.ships[0].orientation, sim.ships[0].position)


static func _shown(sim: Sim) -> SecondarySight:
	var sight: SecondarySight = SecondarySight.new()
	sight.show_sight(_pose(sim), sim.ships[0], sim, sim.robots)
	return sight


static func _add_target(sim: Sim, kind: String) -> void:
	var at: Vector3 = NOSE.normalized() * TARGET_M
	var place: String = "[%.3f, %.3f, %.3f]" % [at.x, at.y, at.z]
	match kind:
		"robot":
			var still: RobotDef = Weapons._drone()
			still.max_speed = 0.0
			still.acceleration = 0.0
			sim.spawn_robot(still, at, Basis.IDENTITY)
		"reactor":
			sim.reactor = ReactorState.parse_json(
				"{\"position\": %s, \"radius\": 2, \"hull\": 400, \"meltdown_seconds\": 60}" % place)
		"debris":
			sim.debris = MeltdownDebris.parse_json("[{\"position\": %s, \"radius\": 1.5, \"after_seconds\": 1}]" % place)
			sim.debris.elapsed_ticks = MeltdownDebris.TICKS_PER_SECOND


## Fires one shot and returns how near its flight comes to `place`, metres.
static func _passes_within(sim: Sim, place: Vector3) -> float:
	Weapons._step(sim, true)
	var shot: Projectile = sim.projectiles[0]
	var best: float = shot.position.distance_to(place)
	var guard: int = shot.ticks_left + 1
	while sim.projectiles.has(shot) and guard > 0:
		var from: Vector3 = shot.position
		Weapons._step(sim, false)
		best = minf(best, Geometry3D.get_closest_point_to_segment(place, from, shot.position).distance_to(place))
		guard -= 1
	return best


func test_each_secondary_passes_the_sight_on_every_still_target() -> String:
	var view: ProjectileView = ProjectileView.new()
	var radii: Dictionary[String, float] = {}
	for id: String in SECONDARIES:
		radii[id] = view.meshes.look(id)["bolt_radius_m"]
	view.free()
	for id: String in SECONDARIES:
		for kind: String in ["wall", "debris", "reactor", "robot"]:
			var sim: Sim = _sim([id] as Array[String])
			_add_target(sim, kind)
			var sight: SecondarySight = _shown(sim)
			var place: Vector3 = sight.position
			var state: String = "%s at a %s: shown %s, strikes %s, %.2f m" % [id, kind, sight.visible, sight.strikes,
				sight.shown_distance]
			var near: bool = sight.shown_distance < TARGET_M
			# A Lumen Dart is a flare: only debris holds it before the wall (#3339).
			var held: bool = kind == "debris" or (kind != "wall" and id != "lumen_dart")
			var good: bool = sight.visible and sight.strikes and near == held
			sight.free()
			if not good:
				return state
			var off: float = _passes_within(sim, place)
			if off > radii[id]:
				return "%s; the shot passes %.3f m away, its radius is %.3f" % [state, off, radii[id]]
	return ""


func test_there_is_none_without_a_round_to_fire() -> String:
	var sim: Sim = _sim(["breaker_charge"] as Array[String])
	var sight: SecondarySight = _shown(sim)
	var full: bool = sight.visible
	sim.ships[0].secondary.ammo[0] = 0
	sight.show_sight(_pose(sim), sim.ships[0], sim, sim.robots)
	var empty: bool = sight.visible
	sim.ships[0].secondary.ammo[0] = 1
	sight.show_sight(_pose(sim), sim.ships[0], sim, sim.robots, false)
	var ring_hidden: bool = sight.visible
	sim.ships[0].secondary_slots[0] = null
	sight.show_sight(_pose(sim), sim.ships[0], sim, sim.robots)
	var bare: bool = sight.visible
	sight.free()
	if not full or empty or bare or ring_hidden:
		return "shown with rounds %s, empty %s, no weapon %s, ring hidden %s" % [full, empty, bare, ring_hidden]
	return ""


func test_the_longer_range_counts_of_the_slots_that_can_fire() -> String:
	var sim: Sim = _sim(["breaker_charge", "wisp_seeker"] as Array[String])
	var ship: ShipState = sim.ships[0]
	var both: float = SecondarySightLine.reach_of(ship)
	ship.secondary.ammo[1] = 0
	var first: float = SecondarySightLine.reach_of(ship)
	if absf(both - 180.0) > EPSILON or absf(first - 150.0) > EPSILON:
		return "both reach %.2f m, the Breaker Charge alone %.2f" % [both, first]
	return ""


func test_with_nothing_in_range_it_is_dimmed_at_the_look_distance() -> String:
	var sim: Sim = _sim(["breaker_charge"] as Array[String], 500.0)
	var sight: SecondarySight = _shown(sim)
	var problem: String = ""
	if not sight.visible or sight.strikes or sight.shown_distance != float(sight.look["distance_m"]):
		problem = "shown %s, strikes %s at %.1f m" % [sight.visible, sight.strikes, sight.shown_distance]
	elif sight.shown_color() != sight.dimmed_color():
		problem = "not dimmed: %s" % sight.shown_color()
	_add_target(sim, "reactor")
	sight.show_sight(_pose(sim), sim.ships[0], sim, sim.robots)
	if problem == "" and sight.shown_color() != sight.look["color"]:
		problem = "still %s on the reactor" % sight.shown_color()
	sight.free()
	return problem


## Debris still to fall, a burning fire, a dead reactor and a dead robot stop no shot.
func test_what_a_shot_flies_through_does_not_hold_it() -> String:
	var sim: Sim = _sim(["breaker_charge"] as Array[String])
	for kind: String in ["robot", "reactor", "debris"]:
		_add_target(sim, kind)
	sim.robots[0].hull = 0.0
	sim.reactor.destroyed = true
	sim.debris.elapsed_ticks = 0
	var sight: SecondarySight = _shown(sim)
	var at: float = sight.shown_distance
	sight.free()
	return "" if at > TARGET_M + 5.0 else "it stands at %.2f m" % at


## In a generated-like level with lips, many directions: the sight agrees with
## asking the core's queries for the whole line at once.
func test_it_agrees_with_the_core_past_the_lips_of_openings() -> String:
	var sim: Sim = _sim(["wisp_seeker"] as Array[String])
	sim.set_walls(BoxUnion.new([BoxBounds.new(Vector3(-12, -12, -30), Vector3(12, 12, 12)),
		BoxBounds.new(Vector3(-3, -3, -70), Vector3(3, 3, -28)),
		BoxBounds.new(Vector3(-15, -15, -110), Vector3(15, 15, -68))] as Array[BoxBounds]))
	if sim.lips.size() == 0:
		return "the level has no lips"
	var on_lip: int = 0
	for step: int in 400:
		var along: Vector3 = Vector3(sin(step * 0.7) * 0.0011 * step, cos(step * 0.7) * 0.0011 * step, -1.0).normalized()
		var to: Vector3 = along * 180.0
		var lip: float = sim.lips.segment_entry(Vector3.ZERO, to)
		var wall: float = LineOfSight.exit_fraction(sim.walls, Vector3.ZERO, to)
		var want: float = 180.0 * (lip if lip >= 0.0 and lip < wall else wall)
		on_lip += 1 if lip >= 0.0 and lip < wall else 0
		var got: float = SecondarySightLine.strike_distance(sim, sim.robots, Vector3.ZERO, along, 180.0)
		if absf(got - want) > EPSILON:
			return "along %s it stands at %.3f m, the core says %.3f" % [along, got, want]
	return "" if on_lip > 0 else "no line met a lip"


func test_look_aim_moves_the_ring_and_not_the_sight() -> String:
	for number: int in [1, 2]:
		var source: LatestInputSource = LatestInputSource.new()
		var session: LocalSession = LevelStart.tunnel_session(source)
		var ship: ShipState = session.sim.ships[0]
		ship.secondary_slots[0] = Weapons._weapon("breaker_charge")
		ship.secondary.fill(ship.secondary_slots)
		var rig: Node3D = Node3D.new()
		var camera: Node3D = Node3D.new()
		camera.name = "Camera"
		rig.add_child(camera)
		var comfort: ComfortWiring = ComfortWiring.new(source, ThumbstickMapping.new())
		comfort.attach_cockpit_frame(rig, HeadRecentre.new())
		comfort.look_aim.head_trusted = func() -> bool: return true
		comfort.set_preset(number)
		var world: Node3D = Node3D.new()
		var combat: CombatWiring = CombatWiring.new()
		combat.attach(world)
		var places: Array[Array] = []
		for yaw: float in [0.0, -20.0]:
			camera.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(yaw)), Vector3(0.0, 1.2, 0.0))
			for tick: int in 30:
				comfort.hand_input(ShipInput.new(), Basis.IDENTITY, false)
				session.advance(ShipState.TICK_DT)
			combat.update(session, null, null, 0.0)
			places.append([combat.aim_reticle.position, combat.sights.secondary_sight.transform,
				combat.sights.secondary_sight.visible])
		rig.free()
		world.free()
		if not places[0][2] or not places[1][2]:
			return "preset %d: the sight is not shown" % number
		if (places[0][0] as Vector3).distance_to(places[1][0]) < 5.0:
			return "preset %d: the ring only went from %s to %s" % [number, places[0][0], places[1][0]]
		if not (places[0][1] as Transform3D).is_equal_approx(places[1][1]):
			return "preset %d: the sight went from %s to %s" % [number, places[0][1], places[1][1]]
	return ""


func test_showing_it_changes_no_state() -> String:
	var sim: Sim = _sim(["breaker_charge", "lumen_dart"] as Array[String])
	for kind: String in ["robot", "reactor", "debris"]:
		_add_target(sim, kind)
	var before: int = sim.state_hash()
	_shown(sim).free()
	return "" if sim.state_hash() == before else "the hash changed"
