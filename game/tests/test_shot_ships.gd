extends RefCounted

## Every pilot's bolts start at their own ship's guns, in co-op as in solo
## (#2402, CMB-1, MP-10, from the first co-op headset run). The bolt view
## finds a bolt's muzzles by the number of the ship that fired it, so it must
## get every ship's pose at that ship's number; a co-op player who was not
## ship 0 used to see their bolts fly out of their own eye.

const LEVEL_SEED: int = 2402
const TIME_LIMIT_MSEC: int = 30000
const FRAME_SECONDS: float = 1.0 / 72.0


## Fires the primary on every tick and holds still.
class Gunner:
	extends ShipInputSource

	func next_input(_tick: int) -> ShipInput:
		return ShipInput.new(Vector3i.ZERO, Vector3i.ZERO, false, false, true)


func _ship(at: Vector3) -> ShipState:
	var ship: ShipState = ShipState.new()
	ship.position = at
	return ship


func test_a_solo_flight_gives_the_one_ship_at_number_0() -> String:
	var pose: Transform3D = Transform3D(Basis.IDENTITY, Vector3(1.0, 2.0, 3.0))
	var own: ShipState = _ship(pose.origin)
	var none: Array[ShipState] = []
	var shooters: ShotShips = ShotShips.build(0, pose, own, [] as Array[int], none, none, 0.5)
	if shooters.poses.size() != 1 or shooters.ships.size() != 1:
		return "solo gave %d poses and %d ships" % [shooters.poses.size(), shooters.ships.size()]
	if shooters.poses[0] != pose or shooters.ships[0] != own:
		return "solo's ship 0 is not the local ship"
	return ""


func test_each_ship_sits_at_its_own_number() -> String:
	var pose: Transform3D = Transform3D(Basis(Vector3.UP, 0.5), Vector3(0.0, 0.0, -4.0))
	var own: ShipState = _ship(pose.origin)
	var before: Array[ShipState] = [_ship(Vector3(10.0, 0.0, 0.0)), _ship(Vector3(20.0, 0.0, 0.0))]
	var after: Array[ShipState] = [_ship(Vector3(12.0, 0.0, 0.0)), _ship(Vector3(22.0, 0.0, 0.0))]
	var shooters: ShotShips = ShotShips.build(1, pose, own, [0, 2] as Array[int], before, after, 0.5)
	if shooters.poses.size() != 3 or shooters.ships.size() != 3:
		return "three ships gave %d poses and %d ships" % [shooters.poses.size(), shooters.ships.size()]
	if shooters.poses[1] != pose or shooters.ships[1] != own:
		return "the local player, ship 1, is not at number 1"
	if not shooters.poses[0].origin.is_equal_approx(Vector3(11.0, 0.0, 0.0)) or shooters.ships[0] != after[0]:
		return "ship 0 is at %s, not blended halfway to its latest copy" % shooters.poses[0].origin
	if not shooters.poses[2].origin.is_equal_approx(Vector3(21.0, 0.0, 0.0)) or shooters.ships[2] != after[1]:
		return "ship 2 is at %s, not blended halfway to its latest copy" % shooters.poses[2].origin
	return ""


## Before a co-op game's first agreed tick no other ship is copied yet: the
## numbers below the local one hold the local ship, never a hole.
func test_a_number_with_no_copy_yet_holds_the_local_ship() -> String:
	var pose: Transform3D = Transform3D(Basis.IDENTITY, Vector3(0.0, 5.0, 0.0))
	var own: ShipState = _ship(pose.origin)
	var none: Array[ShipState] = []
	var shooters: ShotShips = ShotShips.build(2, pose, own, [] as Array[int], none, none, 0.0)
	if shooters.poses.size() != 3:
		return "the local player is ship 2 but %d poses were given" % shooters.poses.size()
	for number: int in 3:
		if shooters.poses[number] != pose or shooters.ships[number] != own:
			return "number %d holds no ship" % number
	return ""


## The bolt view draws a bolt from ship 1 at ship 1's right muzzle once it
## gets ship 1's pose at number 1, and a bolt from ship 0 at ship 0's.
func test_a_bolt_from_ship_1_starts_at_ship_1s_muzzle() -> String:
	var own_pose: Transform3D = Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(5.0, 1.0, -3.0))
	var other_pose: Transform3D = Transform3D(Basis.IDENTITY, Vector3(-8.0, 0.0, 0.0))
	var other: ShipState = _ship(other_pose.origin)
	var shooters: ShotShips = ShotShips.build(1, own_pose, _ship(own_pose.origin), [0] as Array[int],
		[other] as Array[ShipState], [other] as Array[ShipState], 1.0)
	var mine: Projectile = Projectile.new(own_pose.origin, -own_pose.basis.z * 120.0, 1, 60, 8.0)
	var theirs: Projectile = Projectile.new(other_pose.origin, Vector3.FORWARD * 120.0, 0, 60, 8.0)
	var view: ProjectileView = ProjectileView.new()
	view.set_scene(shooters.ships, [] as Array[RobotState], null)
	view.show_projectiles([mine, theirs] as Array[Projectile], 0.0, shooters.poses)
	var right: Vector3 = view.muzzles.for_slot(0)
	var drawn_mine: Vector3 = view.bolt(0).position
	var drawn_theirs: Vector3 = view.bolt(1).position
	view.free()
	if not drawn_mine.is_equal_approx(own_pose * right):
		return "ship 1's bolt drawn at %s, its right muzzle is at %s" % [drawn_mine, own_pose * right]
	if not drawn_theirs.is_equal_approx(other_pose * right):
		return "ship 0's bolt drawn at %s, its right muzzle is at %s" % [drawn_theirs, other_pose * right]
	return ""


## End to end: a player who joins a hosted game flies ship 1, and the session
## hands the bolt view that player's pose at number 1, so the bolts they fire
## are drawn away from their eye from the first frame.
func test_a_joiners_bolts_leave_their_guns() -> String:
	var problem: Array[String] = []
	var header: Replay = CoopStart.header(ServerMain.header_for(LEVEL_SEED, 1, problem), 2)
	if header == null:
		return "no co-op header: %s" % [problem]
	var host: HostedCoop = HostedCoop.new()
	var joiner: HostedCoop = HostedCoop.new()
	var why: String = host.open(header, ShipInputSource.new(), "127.0.0.1")
	if why == "":
		why = joiner.join(header, Gunner.new(), "127.0.0.1", host.port())
	if why == "":
		why = _fly(host, joiner)
	joiner.stop()
	host.stop()
	return why


func _fly(host: HostedCoop, joiner: HostedCoop) -> String:
	var deadline: int = Time.get_ticks_msec() + TIME_LIMIT_MSEC
	while joiner.client.own_ship < 0 or joiner.waiting():
		if Time.get_ticks_msec() > deadline:
			return "the joiner never got into the game: %s" % joiner.join_problem()
		host.tick()
		joiner.tick()
		OS.delay_msec(1)
	var session: LocalSession = LocalSession.new()
	session.fly_hosted(joiner)
	if session.own_ship != 1:
		return "the joiner flies ship %d, the test needs ship 1" % session.own_ship
	var view: ProjectileView = ProjectileView.new()
	var result: String = "the joiner's bolts were never drawn"
	var seen: Dictionary[Projectile, bool] = {}
	var fresh_bolts: int = 0
	while Time.get_ticks_msec() < deadline:
		host.tick()
		session.advance(FRAME_SECONDS)
		OS.delay_msec(1)
		var pose: Transform3D = ComfortWiring.interpolated_pose(session.previous_ship(),
			session.current_ship(), session.interpolation_fraction)
		var shooters: ShotShips = ShotShips.of(session, pose)
		if shooters.poses.size() != 2 or shooters.poses[1] != pose:
			result = "the joiner's pose is not at number 1 among %d poses" % shooters.poses.size()
			break
		var shots: Array[Projectile] = session.current_projectiles()
		view.set_scene(shooters.ships, session.previous_robots(), session.sim.walls)
		view.show_projectiles(shots, session.interpolation_fraction, shooters.poses)
		var fresh: Array[int] = []
		for index: int in shots.size():
			var shot: Projectile = shots[index]
			if shot != null and shot.owner_index == 1 and not seen.has(shot):
				seen[shot] = true
				fresh.append(index)
		fresh_bolts += fresh.size()
		var near_eye: int = _bolts_at_the_eye(view, fresh, pose)
		if near_eye > 0:
			result = "%d of the joiner's new bolts were drawn at the eye" % near_eye
			break
		if fresh_bolts >= 3:
			result = ""
			break
	view.free()
	return result if joiner.problems() == "" else joiner.problems()


## How many of the bolts at `fresh`, each drawn for the first time, sit at
## the ship's centre, where the sim fires them, rather than at a muzzle.
func _bolts_at_the_eye(view: ProjectileView, fresh: Array[int], pose: Transform3D) -> int:
	var count: int = 0
	for index: int in fresh:
		if view.bolt(index).position.distance_to(pose.origin) < 0.05:
			count += 1
	return count
