extends RefCounted

## The secondaries' sight with only a Lumen Dart to fire (#3339, CMB-1, CMB-5,
## CMB-6): the dart is a flare and flies through robots, the reactor and ships, so
## the sight stands where it sticks. With any other secondary loaded too it is as
## `test_secondary_sight.gd` and `test_secondary_sight_teammate.gd` have it.

const Sight := preload("res://tests/test_secondary_sight.gd")
const Mate := preload("res://tests/test_secondary_sight_teammate.gd")
const Weapons := preload("res://tests/test_secondary_weapons.gd")
const Flow := preload("res://tests/test_coop_flow_ship_sounds.gd")
const DART: String = "lumen_dart"
const OTHER: String = "breaker_charge"
const KINDS: Array[String] = ["robot", "reactor", "teammate"]
const EPSILON: float = 1e-3
## More ticks than a dart flies.
const FLIGHT_TICKS: int = 200


## Fires the secondaries on every tick from `FROM_TICK` on.
class Firing extends ShipInputSource:
	const FROM_TICK: int = 5

	func next_input(tick: int) -> ShipInput:
		return Weapons._input(tick >= FROM_TICK)


## Two ships in the room, friendly fire on, `ids` in the slots of the first and
## one thing of `kind` in the way of its nose; the wall is behind it.
static func _sim(ids: Array[String], kind: String) -> Sim:
	var aside: float = Mate.ASIDE_M if kind == "teammate" else 20.0
	var sim: Sim = Mate._sim(ids[0], true, aside)
	var ship: ShipState = sim.ships[0]
	if ids.size() > 1:
		ship.secondary_slots[1] = Weapons._weapon(ids[1])
		ship.secondary.fill(ship.secondary_slots)
	if kind != "teammate":
		Sight._add_target(sim, kind)
	return sim


## Fires once and returns how far from the ship's start the flare burns, or -1.
static func _burns_at(sim: Sim) -> float:
	for tick: int in FLIGHT_TICKS:
		sim.step([Weapons._input(tick == 0), ShipInput.new()] as Array[ShipInput])
		if not sim.flares.is_empty():
			return sim.flares[0].position.length()
	return -1.0


func test_it_stands_where_the_flare_burns_behind_each_target() -> String:
	for kind: String in KINDS:
		var sim: Sim = _sim([DART] as Array[String], kind)
		var at: float = Mate._shown_m(sim)
		var burns: float = _burns_at(sim)
		if burns < Sight.TARGET_M + 5.0 or absf(at - burns) > EPSILON:
			return "%s: the sight at %.3f m, the flare burns at %.3f" % [kind, at, burns]
	return ""


## Solid debris stops a flare, with a robot in front of it that does not.
func test_debris_still_holds_it() -> String:
	var sim: Sim = _sim([DART] as Array[String], "debris")
	sim.spawn_robot(Weapons._drone(), Sight.NOSE.normalized() * 15.0, Basis.IDENTITY)
	var at: float = Mate._shown_m(sim)
	var burns: float = _burns_at(sim)
	if at < 20.0 or at > Sight.TARGET_M or absf(at - burns) > EPSILON:
		return "the sight at %.3f m, the flare burns at %.3f" % [at, burns]
	return ""


## In either slot, and the dart's own rounds make no difference to the other's.
func test_any_other_secondary_with_a_round_keeps_it_on_the_target() -> String:
	for kind: String in KINDS:
		for ids: Array[String] in [[DART, OTHER] as Array[String], [OTHER, DART] as Array[String]]:
			var sim: Sim = _sim(ids, kind)
			var ship: ShipState = sim.ships[0]
			var both: float = Mate._shown_m(sim)
			ship.secondary.ammo[ids.find(DART)] = 0
			var other: float = Mate._shown_m(sim)
			ship.secondary.ammo = [1, 1]
			ship.secondary.ammo[ids.find(OTHER)] = 0
			var dart: float = Mate._shown_m(sim)
			if both < 0.0 or both > Sight.TARGET_M or absf(other - both) > EPSILON or dart < Sight.TARGET_M + 5.0:
				return "%s with %s: both %.2f m, no dart %.2f, only the dart %.2f" % [kind, ids, both, other, dart]
	return ""


## With a robot in range and no wall, a flare has nothing to stick to.
func test_it_is_dimmed_when_only_a_robot_is_in_range() -> String:
	var sim: Sim = Sight._sim([DART] as Array[String], 500.0)
	Sight._add_target(sim, "robot")
	var sight: SecondarySight = Sight._shown(sim)
	var good: bool = sight.visible and not sight.strikes
	sight.free()
	return "" if good else "the sight stands on the robot"


## Through `CombatSights.feed`, in flight: on the frame that shows the other
## weapon's last round gone the sight is on the wall, and never before.
func test_it_changes_on_the_frame_the_last_other_round_is_gone() -> String:
	var header: Replay = Flow._header()
	header.set_start_pose(0, Vector3.ZERO, Vector3.FORWARD)
	header.set_start_pose(Mate.MATE, Vector3(0, 0, -10), Vector3.FORWARD)
	header.friendly_fire = Mate._rule()
	var session: LocalSession = LocalSession.new(0, Firing.new())
	var problem: String = session.fly_ships(header, [ShipInputSource.new()] as Array[ShipInputSource])
	if problem != "":
		return problem
	var ship: ShipState = session.sim.ships[0]
	ship.secondary_slots[0] = Weapons._weapon(OTHER)
	ship.secondary_slots[1] = Weapons._weapon(DART)
	ship.secondary.fill(ship.secondary_slots)
	ship.secondary.ammo[0] = 1
	session.reset_ship_snapshots()
	var surface: float = 10.0 - session.sim.ships[Mate.MATE].radius
	var loaded_frames: int = 0
	for frame: int in Firing.FROM_TICK + 5:
		var loaded: bool = session.current_ship().secondary.ammo[0] > 0
		var at: float = Mate._fed(session, AimReticle.new())[1]
		if loaded != (absf(at - surface) < EPSILON):
			return "frame %d, a round left %s: the sight at %.2f m, the teammate at %.2f" % [frame, loaded, at, surface]
		if not loaded:
			return "" if loaded_frames > 1 and at > 11.0 else "after %d frames it stands at %.2f m" % [loaded_frames, at]
		loaded_frames += 1
		session.advance(ShipState.TICK_DT)
	return "the last round was never fired"
