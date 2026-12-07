extends RefCounted

## The bot's route past the solid lips (#1894, FLT-3, CMB-3, ARC-1): straight
## lines must miss the lips, openings are crossed square-on, and a bot flying a
## level's route never touches a lip.

const LEVEL_FILE: String = "res://data/levels/g2_level.json"
const TICK_LIMIT: int = 3600
const ARRIVED_M: float = 1.0


## A 10 m room with a 4 m square tunnel joining its x = 0 wall, overlapping it
## by 3 m: the hole is y 2..6, z 3..7, so the lips are x -0.6..0 and 0.3 m
## into the hole (as in `test_level_lips.gd`).
func _room_and_tunnel() -> BoxUnion:
	var boxes: Array[BoxBounds] = [BoxBounds.new(Vector3.ZERO, Vector3(10, 8, 10)),
		BoxBounds.new(Vector3(-6, 2, 3), Vector3(3, 6, 7))]
	return BoxUnion.new(boxes)


func _room_level() -> LevelDef:
	var text: String = JSON.stringify({"boxes": [
		{"min": [0, 0, 0], "max": [10, 8, 10]},
		{"min": [-6, 2, 3], "max": [3, 6, 7]}],
		"start": {"position": [8, 4, 9], "facing": [-1, 0, 0]}, "robots": []})
	return LevelDef.parse_json(text)


## How far a sphere of `radius` at `point` is from the nearest lip; negative
## when it overlaps one.
static func _clearance(lips: LevelLips, point: Vector3, radius: float) -> float:
	var nearest: float = INF
	for index: int in lips.size():
		var local: Vector3 = point - lips.centre(index)
		var half: Vector3 = lips.half_size(index)
		nearest = minf(nearest, (local - local.clamp(-half, half)).length() - radius)
	return nearest


func test_a_line_through_the_middle_misses_the_lips_and_one_at_a_slant_does_not() -> String:
	var lips: LevelLips = LevelLips.build(_room_and_tunnel())
	if LipPassage.meets(lips, Vector3(5, 4, 5), Vector3(-5, 4, 5), 1.0):
		return "a line through the middle of the opening meets a lip"
	if not LipPassage.meets(lips, Vector3(8, 4, 9), Vector3(-5, 4, 5), 1.0):
		return "a slanted line across the lip's corner misses it"
	if LipPassage.meets(null, Vector3(8, 4, 9), Vector3(-5, 4, 5), 1.0):
		return "no lips met something"
	return ""


## In front of the opening, its centre, behind it: on the crossing axis, past
## the lip's depth, and each leg clear of the lips for a ship.
func test_an_opening_is_crossed_square_on() -> String:
	var union: BoxUnion = _room_and_tunnel()
	var lips: LevelLips = LevelLips.build(union)
	var points: Array[Vector3] = LipPassage.opening_points(union.boxes[0], union.boxes[1], 1.0)
	if points.size() != 3 or not points[1].is_equal_approx(Vector3(1.5, 4, 5)):
		return "points %s" % [points]
	if points[0].x < 4.0 or points[2].x > -1.6 or points[0].y != 4.0 or points[2].z != 5.0:
		return "front %s and back %s do not clear the lips on the axis" % [points[0], points[2]]
	for i: int in 2:
		if LipPassage.meets(lips, points[i], points[i + 1], 1.0):
			return "leg %d meets a lip" % i
	var back: Array[Vector3] = LipPassage.opening_points(union.boxes[1], union.boxes[0], 1.0)
	if not back[0].is_equal_approx(points[2]) or not back[2].is_equal_approx(points[0]):
		return "the way back is not the way in reversed: %s" % [back]
	return ""


func test_pull_skips_ahead_only_while_the_line_is_clear() -> String:
	var points: Array[Vector3] = [Vector3(1, 0, 0), Vector3(2, 0, 0), Vector3(3, 0, 0), Vector3(4, 0, 0)]
	var clear: Callable = func(_from: Vector3, to: Vector3) -> bool: return to.x != 3.0
	var pulled: Array[Vector3] = LipPassage.pull(Vector3.ZERO, points, clear)
	if pulled.size() != 3 or pulled[0] != Vector3(2, 0, 0):
		return "pulled %s" % [pulled]
	var none: Callable = func(_from: Vector3, _to: Vector3) -> bool: return false
	if LipPassage.pull(Vector3.ZERO, points, none).size() != 4:
		return "a blocked line skipped the first point"
	return ""


## From a room corner into the tunnel: the route's legs, flown from the start,
## never touch a lip, where the old route through the centre alone did.
func test_the_route_into_a_tunnel_misses_the_lips() -> String:
	var level: LevelDef = _room_level()
	if level.error != "":
		return level.error
	var route: LevelRoute = LevelRoute.new(level)
	var lips: LevelLips = LevelLips.build(level.union)
	var from: Vector3 = Vector3(8, 4, 9)
	var to: Vector3 = Vector3(-5, 4, 5)
	var points: Array[Vector3] = route.waypoints(from, to, 1.0)
	var at: Vector3 = from
	for point: Vector3 in points:
		if LipPassage.meets(lips, at, point, 1.0):
			return "leg %s to %s meets a lip; route %s" % [at, point, points]
		at = point
	if not LipPassage.meets(lips, from, to, 1.0):
		return "the test no longer needs the square-on crossing"
	if points.size() < 2:
		return "the route went straight: %s" % [points]
	return ""


## The bot flies the shipped G2 level from its start to its farthest box with
## nothing but its own route keeping it off rock and lips: no tick ends with the
## ship in a lip (AC 2).
func test_the_bot_flies_the_g2_level_without_touching_a_lip() -> String:
	var level: LevelDef = LevelDef.parse_json(FileAccess.get_file_as_string(LEVEL_FILE))
	var lips: LevelLips = LevelLips.build(level.union)
	var goal: Vector3 = level.start_position()
	for box: BoxBounds in level.union.boxes:
		var centre: Vector3 = (box.min_corner + box.max_corner) * 0.5
		if level.start_position().distance_to(centre) > level.start_position().distance_to(goal):
			goal = centre
	var sim: Sim = Sim.new(5, 1)
	sim.set_start_pose(0, level.start_position(), Basis.looking_at(level.start_facing(), Vector3.UP))
	var bot: BotPilot = BotPilot.new(sim, 0, level)
	bot.set_goal(goal)
	var ship: ShipState = sim.ships[0]
	while ship.position.distance_to(goal) > ARRIVED_M:
		if sim.tick >= TICK_LIMIT:
			return "not arrived after %d ticks, at %s" % [sim.tick, ship.position]
		var inputs: Array[ShipInput] = [bot.next_input(sim.tick)]
		sim.step(inputs)
		if _clearance(lips, ship.position, ship.radius) < -0.001:
			return "tick %d: ship at %s is in a lip" % [sim.tick, ship.position]
	return ""
