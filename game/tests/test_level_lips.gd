extends RefCounted

## Solid lips around the openings (#1859, FLT-3, GFX-2, MP-2, ARC-1, ARC-2): the
## lip the view draws is a core box, built from the same plan and the same
## sizes; a ship bounces off it as off a wall and a shot stops on it. The
## simulation's tick uses them too (#1894, `test_lips_in_tick.gd`).

const SeedSweep := preload("res://tests/seed_sweep.gd")

const SEEDS: Array[int] = [1, 12345]
const EPSILON: float = 1e-3


## A 10 m room with a 4 m square tunnel joining its x = 0 wall, overlapping it
## by 3 m so a ship can cross: the hole is y 2..6, z 3..7, so the lips are
## x -0.6..0 and 0.3 m into the hole.
func _room_and_tunnel() -> BoxUnion:
	var boxes: Array[BoxBounds] = [BoxBounds.new(Vector3.ZERO, Vector3(10, 8, 10)),
		BoxBounds.new(Vector3(-6, 2, 3), Vector3(3, 6, 7))]
	return BoxUnion.new(boxes)


## Moves `ship` one tick of 60 at its velocity and keeps it out of `lips`, as
## the simulation keeps it out of debris; returns the impact.
func _tick(lips: LevelLips, ship: ShipState) -> Vector3:
	ship.position += ship.velocity / 60.0
	return lips.contain_impact(ship)


## Where a shot from `from` at 120 m/s along `direction` ends within 8 ticks:
## on the first lip it meets, else where it flew to.
func _shot_end(lips: LevelLips, from: Vector3, direction: Vector3) -> Vector3:
	var at: Vector3 = from
	for i: int in 8:
		var next: Vector3 = at + direction * 2.0
		var t: float = lips.segment_entry(at, next)
		if t >= 0.0:
			return at.lerp(next, t)
		at = next
	return at


## How far the ship's surface is from the nearest lip; negative when it overlaps.
func _clearance(lips: LevelLips, ship: ShipState) -> float:
	var nearest: float = INF
	for index: int in lips.size():
		var local: Vector3 = ship.position - lips.centre(index)
		var half: Vector3 = lips.half_size(index)
		nearest = minf(nearest, (local - local.clamp(-half, half)).length() - ship.radius)
	return nearest


func _on_box(point: Vector3, low: Vector3, high: Vector3) -> bool:
	return (point.clamp(low, high) - point).length() < EPSILON


func test_a_doorway_gets_four_lips_the_wall_deep_and_the_lip_wide() -> String:
	var lips: LevelLips = LevelLips.build(_room_and_tunnel())
	if lips.size() != 4:
		return "%d lips" % lips.size()
	var expected: Array[Array] = [
		[Vector3(-0.6, 2, 3), Vector3(0, 2.3, 7)], [Vector3(-0.6, 5.7, 3), Vector3(0, 6, 7)],
		[Vector3(-0.6, 2, 3), Vector3(0, 6, 3.3)], [Vector3(-0.6, 2, 6.7), Vector3(0, 6, 7)]]
	for pair: Array in expected:
		var found: bool = false
		for index: int in lips.size():
			found = found or (lips.lows[index].is_equal_approx(pair[0]) and lips.highs[index].is_equal_approx(pair[1]))
		if not found:
			return "no lip %s..%s in %s / %s" % [pair[0], pair[1], lips.lows, lips.highs]
	if not LevelLips.build(BoxUnion.new([BoxBounds.new(Vector3.ZERO, Vector3.ONE * 10)])).size() == 0:
		return "a single box got lips"
	return ""


## The drawn frame and the solid lip come from one plan (AC 1): every quad the
## view draws lies on a solid lip, and every solid lip is drawn.
func test_every_drawn_frame_quad_lies_on_a_solid_lip_and_every_lip_is_drawn() -> String:
	var unions: Array[BoxUnion] = [_room_and_tunnel()]
	var modules: Array[ModuleDef] = SeedSweep.load_modules()
	for level_seed: int in SEEDS:
		unions.append(MineGenerator.generate(level_seed, modules, SeedSweep.MODULE_COUNT).union)
	for union: BoxUnion in unions:
		var lips: LevelLips = LevelLips.build(union)
		var frames: Array[Dictionary] = LevelFrames.quads(union, LevelLips.DEPTH_M, LevelLips.WIDTH_M)
		if lips.size() == 0 or frames.is_empty():
			return "a level of %d boxes has %d lips and %d frame quads" % [union.boxes.size(), lips.size(), frames.size()]
		var drawn: Array[bool] = []
		drawn.resize(lips.size())
		drawn.fill(false)
		for quad: Dictionary in frames:
			var middle: Vector3 = ((quad["min"] as Vector3) + (quad["max"] as Vector3)) * 0.5
			var on_one: bool = false
			for index: int in lips.size():
				if _on_box(middle, lips.lows[index], lips.highs[index]):
					on_one = true
					drawn[index] = true
			if not on_one:
				return "a frame quad at %s lies on no solid lip" % middle
		var undrawn: int = drawn.count(false)
		if undrawn > 0:
			return "%d of %d solid lips are not drawn" % [undrawn, lips.size()]
	return ""


## A shot into the lip stops on its face; one through the middle of the
## opening flies on into the tunnel (AC 2). Ship and robot shots alike: both
## end on the first lip their segment enters.
func test_a_shot_at_the_lip_is_stopped_and_one_through_the_opening_is_not() -> String:
	var lips: LevelLips = LevelLips.build(_room_and_tunnel())
	for aim: Vector3 in [Vector3(5, 2.15, 5), Vector3(5, 4, 3.1), Vector3(5, 5.9, 4)]:
		var end: Vector3 = _shot_end(lips, aim, Vector3.LEFT)
		if absf(end.x) > EPSILON:
			return "a shot at the lip from %s ended at %s, not on its face" % [aim, end]
	var through: Vector3 = _shot_end(lips, Vector3(5, 4, 5), Vector3.LEFT)
	if through.x > -6.0:
		return "a shot through the middle of the opening ended at %s" % through
	var back: Vector3 = _shot_end(lips, Vector3(-4, 4, 3.1), Vector3.RIGHT)
	if absf(back.x + 0.6) > EPSILON:
		return "a shot from the tunnel at the lip's back ended at %s" % back
	return ""


## A ship that fits the bare tunnel but not past the lip strikes the lip's
## edge: an impact, wall damage, knocked back and aside, never inside (AC 2).
## One through the middle flies on unhurt.
func test_a_ship_flown_into_the_lip_strikes_it_and_one_through_the_middle_does_not() -> String:
	var lips: LevelLips = LevelLips.build(_room_and_tunnel())
	var ship: ShipState = ShipState.new()
	ship.position = Vector3(3, 4, 4.1)
	ship.velocity = Vector3(-20, 0, 0)
	var after_hit: Vector3 = Vector3.ZERO
	for i: int in 20:
		var impact: Vector3 = _tick(lips, ship)
		if _clearance(lips, ship) < -0.0001:
			return "inside a lip on tick %d at %s" % [i, ship.position]
		if impact != Vector3.ZERO and after_hit == Vector3.ZERO:
			after_hit = ship.velocity
	if after_hit == Vector3.ZERO or after_hit.x < -18.0 or after_hit.z <= 0.0:
		return "the lip's edge did not knock the ship back and aside: %s" % after_hit
	if ship.shield >= ship.max_shield:
		return "a 20 m/s hit on the lip dealt no damage"
	var clear: ShipState = ShipState.new()
	clear.position = Vector3(3, 4, 5)
	clear.velocity = Vector3(-20, 0, 0)
	for i: int in 20:
		if _tick(lips, clear) != Vector3.ZERO:
			return "a ship through the middle hit a lip at %s" % clear.position
	if clear.position.x > -2.0 or clear.shield < clear.max_shield:
		return "a ship through the middle stopped at %s" % clear.position
	return ""


## Head on, a lip's face is a wall (AC 2): a ship meeting it ends where it would
## off a wall in the same plane, with the same velocity and the same damage.
## A lip 1 m wide makes the face wide enough for a ship to meet it square.
func test_a_lip_face_matches_a_wall() -> String:
	var lips: LevelLips = LevelLips.build(_room_and_tunnel(), 0.6, 1.0)
	var against_lip: ShipState = ShipState.new()
	var against_wall: ShipState = ShipState.new()
	var wall: BoxBounds = BoxBounds.new(Vector3(0, -10, -10), Vector3(20, 20, 20))
	for ship: ShipState in [against_lip, against_wall]:
		ship.position = Vector3(0.9, 4, 3.5)
		ship.velocity = Vector3(-20, 1, 0.5)
	var lip_impact: Vector3 = lips.contain_impact(against_lip)
	var wall_impact: Vector3 = wall.contain_impact(against_wall)
	if lip_impact == Vector3.ZERO or not lip_impact.is_equal_approx(wall_impact):
		return "impact %s off the lip, %s off the wall" % [lip_impact, wall_impact]
	if not against_lip.position.is_equal_approx(against_wall.position) \
			or not against_lip.velocity.is_equal_approx(against_wall.velocity):
		return "lip %s %s, wall %s %s" % [against_lip.position, against_lip.velocity,
			against_wall.position, against_wall.velocity]
	if not is_equal_approx(against_lip.shield, against_wall.shield) or against_lip.shield >= against_lip.max_shield:
		return "shield %s off the lip, %s off the wall" % [against_lip.shield, against_wall.shield]
	return ""


## Same walls, same lips, in the same order (ARC-2): nothing depends on
## anything but the boxes.
func test_the_same_walls_give_the_same_lips() -> String:
	var union: BoxUnion = MineGenerator.generate(SEEDS[0], SeedSweep.load_modules(), SeedSweep.MODULE_COUNT).union
	var first: LevelLips = LevelLips.build(union)
	var second: LevelLips = LevelLips.build(union)
	if first.lows != second.lows or first.highs != second.highs:
		return "two builds of one level differ"
	return ""


## The grid only narrows the search: what `near` finds for a box is every lip
## that box touches.
func test_the_grid_finds_every_lip_a_box_touches() -> String:
	var union: BoxUnion = MineGenerator.generate(SEEDS[1], SeedSweep.load_modules(), SeedSweep.MODULE_COUNT).union
	var lips: LevelLips = LevelLips.build(union)
	for index: int in lips.size():
		var low: Vector3 = lips.lows[index] - Vector3.ONE * 0.5
		var high: Vector3 = lips.highs[index] + Vector3.ONE * 0.5
		var found: PackedInt32Array = lips.near(low, high)
		if not found.has(index):
			return "lip %d not found near itself" % index
		for other: int in lips.size():
			var touches: bool = (lips.lows[other] - Vector3.ONE * EPSILON).x <= high.x and lips.highs[other].x >= low.x \
				and lips.lows[other].y <= high.y and lips.highs[other].y >= low.y \
				and lips.lows[other].z <= high.z and lips.highs[other].z >= low.z
			if touches and not found.has(other):
				return "lip %d touches the box round lip %d but was not found" % [other, index]
	return ""
