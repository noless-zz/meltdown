extends RefCounted

## Where the watching camera stands and how it follows (#3195, MP-10, CMF-8), in
## rooms built by hand. `test_watch_camera_levels.gd` flies generated levels.

const TICK: float = ShipState.TICK_DT
const BEHIND: String = WatchCameraLook.BEHIND
const SEAT: String = WatchCameraLook.SEAT
const AHEAD: String = WatchCameraLook.AHEAD


static func _box(low: Vector3, high: Vector3) -> BoxBounds:
	return BoxBounds.new(low, high)


static func _hall() -> BoxUnion:
	return BoxUnion.new([_box(Vector3.ONE * -40.0, Vector3.ONE * 40.0)] as Array[BoxBounds])


## A ship at `at` whose nose is turned by these degrees; 0, 0, 0 is along -z.
static func _pose(at: Vector3, pitch: float = 0.0, yaw: float = 0.0, roll: float = 0.0) -> Transform3D:
	return Transform3D(Basis.from_euler(Vector3(deg_to_rad(pitch), deg_to_rad(yaw), deg_to_rad(roll))), at)


static func _apart_deg(one: Transform3D, other: Transform3D) -> float:
	return rad_to_deg(one.basis.get_rotation_quaternion().angle_to(other.basis.get_rotation_quaternion()))


## Degrees between where `eye` looks and the ship at `ship`.
static func _off_centre_deg(eye: Transform3D, ship: Vector3) -> float:
	return rad_to_deg((-eye.basis.z).angle_to(ship - eye.origin))


func test_each_view_stands_where_it_says_and_sees_the_ship() -> String:
	var room: WatchCameraRoom = WatchCameraRoom.new(_hall())
	var pose: Transform3D = _pose(Vector3(3.0, 1.0, -2.0), 20.0, 70.0, 35.0)
	var nose: Vector3 = -pose.basis.z
	var camera: WatchCamera = WatchCamera.new()
	var behind: Transform3D = camera.follow(room, 0, pose, BEHIND, TICK)
	var from_ship: Vector3 = behind.origin - pose.origin
	# Above the line of the nose, not merely higher than a ship that climbs.
	if from_ship.dot(nose) > -4.0 or from_ship.slide(nose).y < 1.0:
		return "behind stands at %s from a nose along %s" % [from_ship, nose]
	if _off_centre_deg(behind, pose.origin) > 15.0:
		return "behind sees the ship %.1f degrees off" % _off_centre_deg(behind, pose.origin)
	var ahead: Transform3D = camera.follow(room, 0, pose, AHEAD, TICK)
	if (ahead.origin - pose.origin).dot(nose) < 4.0 or _off_centre_deg(ahead, pose.origin) > 15.0:
		return "ahead stands at %s, the ship %.1f degrees off" % [ahead.origin - pose.origin,
				_off_centre_deg(ahead, pose.origin)]
	var seat: Transform3D = camera.follow(room, 0, pose, SEAT, TICK)
	if not seat.is_equal_approx(pose):
		return "the seat is at %s, the ship at %s" % [seat, pose]
	return ""


func test_the_outside_views_do_not_roll_with_the_ship() -> String:
	var room: WatchCameraRoom = WatchCameraRoom.new(_hall())
	for view: String in [BEHIND, AHEAD]:
		var camera: WatchCamera = WatchCamera.new()
		var first: Transform3D = camera.follow(room, 0, _pose(Vector3.ZERO, 15.0, 40.0), view, TICK)
		if absf(first.basis.x.y) > 1e-4:
			return "%s has a tilted horizon" % view
		for step: int in 120:
			var eye: Transform3D = camera.follow(room, 0, _pose(Vector3.ZERO, 15.0, 40.0, step * 3.0), view, TICK)
			if _apart_deg(first, eye) > 0.1 or eye.origin.distance_to(first.origin) > 0.01:
				return "%s moved as the ship rolled %d degrees" % [view, step * 3]
	return ""


func test_it_turns_after_the_ship_smoothly_and_never_over_the_rate() -> String:
	var room: WatchCameraRoom = WatchCameraRoom.new(_hall())
	var camera: WatchCamera = WatchCamera.new()
	var most_deg: float = float(camera.look["turn_deg_per_s"]) * TICK
	var last: Transform3D = camera.follow(room, 0, _pose(Vector3.ZERO), BEHIND, TICK)
	var steps: Array[float] = []
	for tick: int in 180:
		var eye: Transform3D = camera.follow(room, 0, _pose(Vector3.ZERO, 0.0, 170.0), BEHIND, TICK)
		steps.append(_apart_deg(last, eye))
		last = eye
	if absf(steps[0] - most_deg) > 0.1 or steps.max() > most_deg + 0.1:
		return "a snap of the ship turns it %.2f, at most %.2f degrees a tick; the rate is %.2f" % [
				steps[0], steps.max(), most_deg]
	# It slows down as it arrives and does not stop dead.
	var slower: int = steps.filter(func(step: float) -> bool: return step > 0.1 and step < most_deg * 0.8).size()
	var settled: Transform3D = WatchCamera.new().follow(room, 0, _pose(Vector3.ZERO, 0.0, 170.0), BEHIND, TICK)
	if slower < 5 or _apart_deg(last, settled) > 0.2:
		return "%d slower ticks at the end, %.2f degrees left after three seconds" % [slower, _apart_deg(last, settled)]
	return ""


## Straight up has no horizon: a loop is where a level camera would spin round.
func test_a_loop_and_a_steep_shaft_keep_the_rate_too() -> String:
	var room: WatchCameraRoom = WatchCameraRoom.new(_hall())
	for yaw: float in [0.0, 130.0]:
		var camera: WatchCamera = WatchCamera.new()
		var most_deg: float = float(camera.look["turn_deg_per_s"]) * TICK + 0.1
		var last: Transform3D = camera.follow(room, 0, _pose(Vector3.ZERO, 0.0, yaw), BEHIND, TICK)
		for tick: int in 720:
			# Two loops, slow enough to stay behind, that end nose up for a second.
			var up: float = minf(tick * 1.5, 810.0)
			var turn: Basis = Basis(Vector3.UP, deg_to_rad(yaw)) * Basis(Vector3.RIGHT, deg_to_rad(up))
			var eye: Transform3D = camera.follow(room, 0, Transform3D(turn, Vector3.ZERO), BEHIND, TICK)
			if not eye.is_finite() or _apart_deg(last, eye) > most_deg:
				return "at %.0f degrees up it turned %.2f degrees in a tick" % [up, _apart_deg(last, eye)]
			last = eye
		if last.origin.y > -4.0:
			return "with the nose straight up it stands at %s" % last.origin
	return ""


func test_a_camera_that_starts_on_a_steep_ship_looks_along_its_nose() -> String:
	var room: WatchCameraRoom = WatchCameraRoom.new(_hall())
	for pitch: float in [90.0, -90.0]:
		var eye: Transform3D = WatchCamera.new().follow(room, 0, _pose(Vector3.ZERO, pitch), BEHIND, TICK)
		if not eye.is_finite() or _off_centre_deg(eye, Vector3.ZERO) > 15.0 or signf(eye.origin.y) != -signf(pitch):
			return "at %.0f degrees it stands at %s" % [pitch, eye.origin]
	return ""


func test_another_ship_or_view_cuts() -> String:
	var room: WatchCameraRoom = WatchCameraRoom.new(_hall())
	var there: Transform3D = _pose(Vector3(9.0, 0.0, 9.0), 0.0, 120.0)
	var settled: Transform3D = WatchCamera.new().follow(room, 1, there, BEHIND, TICK)
	var camera: WatchCamera = WatchCamera.new()
	camera.follow(room, 0, _pose(Vector3.ZERO), BEHIND, TICK)
	if not camera.follow(room, 1, there, BEHIND, TICK).is_equal_approx(settled):
		return "another ship did not cut"
	camera.follow(room, 1, _pose(Vector3.ZERO), SEAT, TICK)
	if not camera.follow(room, 1, there, BEHIND, TICK).is_equal_approx(settled):
		return "another view did not cut"
	return ""


func test_a_wall_behind_brings_it_in_at_once_and_lets_it_out_slowly() -> String:
	var room: WatchCameraRoom = WatchCameraRoom.new(_hall())
	var camera: WatchCamera = WatchCamera.new()
	camera.follow(room, 0, _pose(Vector3.ZERO), BEHIND, TICK)
	var full: float = camera.distance()
	var eye: Transform3D = camera.follow(room, 0, _pose(Vector3(0.0, 0.0, 38.0)), BEHIND, TICK)
	if eye.origin.z > 39.8 or camera.distance() > 2.5:
		return "two metres from the wall it stands at %s" % eye.origin
	var close: float = camera.distance()
	camera.follow(room, 0, _pose(Vector3.ZERO), BEHIND, TICK)
	var out: float = camera.distance() - close
	if absf(out - float(camera.look["back_out_m_per_s"]) * TICK) > 0.001:
		return "it moved out %.3f m in one tick" % out
	for tick: int in 120:
		camera.follow(room, 0, _pose(Vector3.ZERO), BEHIND, TICK)
	return "" if is_equal_approx(camera.distance(), full) else "it stays at %.2f of %.2f m" % [camera.distance(), full]


## A repair or a rejoin: the ship is in another room from one tick to the next.
func test_a_ship_that_jumps_takes_the_camera_along() -> String:
	var walls: BoxUnion = BoxUnion.new([
		_box(Vector3(-10.0, -5.0, -10.0), Vector3(10.0, 5.0, 10.0)),
		_box(Vector3(90.0, -5.0, -10.0), Vector3(110.0, 5.0, 10.0)),
	] as Array[BoxBounds])
	var room: WatchCameraRoom = WatchCameraRoom.new(walls)
	for view: String in WatchCameraLook.VIEWS:
		var camera: WatchCamera = WatchCamera.new()
		camera.follow(room, 0, _pose(Vector3.ZERO), view, TICK)
		var ship: Vector3 = Vector3(100.0, 0.0, 6.0)
		for tick: int in 90:
			var eye: Transform3D = camera.follow(room, 0, _pose(ship, 0.0, 90.0), view, TICK)
			if not walls.holds(eye.origin, 0.2) or not LineOfSight.clear(walls, ship, eye.origin):
				return "%s is at %s, %d ticks after the jump" % [view, eye.origin, tick]
	return ""


func test_fallen_debris_the_reactor_and_lips_count_as_walls() -> String:
	var ship: Vector3 = Vector3.ZERO
	var tail: Vector3 = Vector3(0.0, 0.0, 6.0)
	for entry: String in ["\"radius\": 1.0", "\"size\": [6, 6, 0.5]"]:
		var debris: MeltdownDebris = MeltdownDebris.parse_json("[{\"position\": [0, 0, 4], %s, \"after_seconds\": 1}]" % entry)
		if debris.error != "":
			return debris.error
		var room: WatchCameraRoom = WatchCameraRoom.new(_hall(), null, debris)
		if room.reach(ship, tail) != 1.0:
			return "debris of %s counts before it falls" % entry
		debris.elapsed_ticks = debris.after_ticks[0]
		var at: Vector3 = tail * room.reach(ship, tail)
		if absf(at.z - (2.75 if entry.contains("radius") else 3.5)) > 0.01:
			return "with debris of %s the camera reaches %s" % [entry, at]
	var reactor: ReactorState = ReactorState.parse_json("{\"position\": [0, 0, 5], \"radius\": 2, \"hull\": 40, \"meltdown_seconds\": 60}")
	if reactor.error != "":
		return reactor.error
	var by_reactor: WatchCameraRoom = WatchCameraRoom.new(_hall(), null, null, reactor)
	if absf(by_reactor.reach(ship, tail) * 6.0 - 2.75) > 0.01:
		return "the reactor lets it reach %.2f m" % (by_reactor.reach(ship, tail) * 6.0)
	reactor.destroyed = true
	if by_reactor.reach(ship, tail) != 1.0:
		return "a destroyed reactor still holds it"
	# A line that slips past a doorway's edge: clear of the walls, not of the lip.
	var walls: BoxUnion = BoxUnion.new([
		_box(Vector3(-10.0, -5.0, -10.0), Vector3(10.0, 5.0, 10.0)),
		_box(Vector3(-3.0, -3.0, 6.0), Vector3(3.0, 3.0, 30.0)),
	] as Array[BoxBounds])
	var lips: LevelLips = LevelLips.build(walls)
	var from: Vector3 = Vector3(2.7, 0.0, 8.0)
	var to: Vector3 = Vector3(2.7, 0.0, 14.0)
	if lips.size() == 0 or WatchCameraRoom.new(walls).reach(from, to) != 1.0:
		return "the doorway is not as the test needs it"
	var at_lip: float = WatchCameraRoom.new(walls, lips).reach(from, to)
	return "" if at_lip < 0.5 else "the lip lets it reach %.2f of the way" % at_lip


## Up a shaft the nose wanders round straight up; the horizon must not spin with it.
func test_a_nose_circling_straight_up_does_not_spin_the_camera() -> String:
	var room: WatchCameraRoom = WatchCameraRoom.new(_hall())
	var camera: WatchCamera = WatchCamera.new()
	var last: Transform3D = camera.follow(room, 0, _pose(Vector3.ZERO, 90.0), BEHIND, TICK)
	for tick: int in 240:
		var round_deg: float = tick * 3.0
		var turn: Basis = Basis(Vector3.UP, deg_to_rad(round_deg)) * Basis(Vector3.RIGHT, deg_to_rad(87.0))
		var eye: Transform3D = camera.follow(room, 0, Transform3D(turn, Vector3.ZERO), BEHIND, TICK)
		if _apart_deg(last, eye) > 0.6:
			return "it turned %.2f degrees in a tick" % _apart_deg(last, eye)
		last = eye
	return ""
