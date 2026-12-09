extends RefCounted

## The route checks count the solid lips with the debris (#1952, FLT-3, RUN-4,
## MAP-2, ARC-1, ARC-2): an opening (or a box) that a rock alone and the lips
## alone leave open, but both together close, is closed for `KnownRoute`, the
## guard in the tick (`DebrisRouteGuard`) and the generator's `OpeningGraph`.
##
## The level is `test_opening_graph_split.gd`'s room and 4 m tunnel. The room's
## lips narrow the opening to 3.4 m, which a 1 m ship's 2 m still passes; a
## 0.2 m rock in the middle of the opening leaves the bare 4 m opening's corners
## free but covers all of the 3.4 m one.

const SeedLevelCache := preload("res://tests/seed_level_cache.gd")

const SHIP_RADIUS: float = 1.0
## Generated levels whose openings the shortcut comparison walks.
const EQUAL_SEEDS: Array[int] = [0, 1, 2, 3, 4, 5, 6, 7]
const ENDS: String = """
	"start": {"position": [0.0, 0.0, -2.0], "facing": [0.0, 0.0, -1.0]},
	"robots": [],
	"reactor": {"position": [0, 0, -40], "radius": 1, "hull": 40, "meltdown_seconds": 60},
"""
const ROOM: String = '{"min": [-10, -5, -10], "max": [10, 5, 0]}'
const TUNNEL: String = '{"min": [-2, -2, -70], "max": [2, 2, -8]}'
## In the middle of the opening (z -10..-8).
const ROCK: String = '{"position": [0, 0, -9], "radius": 0.2, "after_seconds": 0.05}'
## The same rock off to one corner: a ship passes it, lips or not.
const ASIDE: String = '{"position": [0.6, 0.6, -9], "radius": 0.2, "after_seconds": 0.05}'
## A thin slab across the lower part of the tunnel just behind the room's
## lips: 1.8 m above it, which a ship fits only where the lips are not.
const LOW_SLAB: String = '{"position": [0, -1.1, -10.3], "size": [4, 1.8, 0.2], "after_seconds": 0.05}'


func _level(debris: String) -> LevelDef:
	var level: LevelDef = LevelDef.parse_json('{"boxes": [%s, %s], %s "debris": [%s]}'
			% [ROOM, TUNNEL, ENDS, debris])
	if level.debris == null:
		level.debris = MeltdownDebris.new()
	level.debris.elapsed_ticks = 600
	return level


func _route(level: LevelDef, lips: LevelLips) -> KnownRoute:
	return KnownRoute.find(level.union, [0, 1], level.reactor.position(),
		ExitIrisPoint.of_level(level), level.debris, SHIP_RADIUS, lips)


func _mm(point: Vector3) -> Vector3i:
	return EscapePath.to_mm(point)


func _closes(level: LevelDef, lips: LevelLips, radius_mm: int = 1000) -> bool:
	var boxes: Array[BoxBounds] = level.union.boxes
	return OpeningClearance.debris_closes(_mm(boxes[0].min_corner), _mm(boxes[0].max_corner),
		_mm(boxes[1].min_corner), _mm(boxes[1].max_corner), level.debris, radius_mm, lips)


func test_the_rock_and_the_lips_close_the_opening_only_together() -> String:
	var level: LevelDef = _level(ROCK)
	var lips: LevelLips = LevelLips.build(level.union)
	if lips.size() == 0:
		return "the level has no lips, the test proves nothing"
	if _closes(level, null):
		return "the rock alone closed the opening"
	if not _closes(level, lips):
		return "the rock and the lips together left a ship a way through"
	var bare: LevelDef = _level("")
	if _closes(bare, lips):
		return "the lips alone, with no debris, closed the opening"
	if _closes(_level(ASIDE), lips):
		return "a rock off to one side closed the opening with the lips"
	return ""


## An opening the lips alone already close was not closed by debris: the
## validator never lets one through, and it is not marked as blocked. 1 m lips
## leave 2 m of the 4 m opening, too little for a 1.1 m ship.
func test_an_opening_the_lips_alone_close_is_not_called_closed_by_debris() -> String:
	var level: LevelDef = _level(ROCK)
	var wide: LevelLips = LevelLips.build(level.union, 0.6, 1.0)
	var boxes: Array[BoxBounds] = level.union.boxes
	if not OpeningClearance.blocked(_mm(boxes[0].min_corner), _mm(boxes[0].max_corner),
			_mm(boxes[1].min_corner), _mm(boxes[1].max_corner), null, 1100, wide):
		return "1 m lips left a 1.1 m ship room, the test proves nothing"
	if not OpeningClearance.blocked(_mm(boxes[0].min_corner), _mm(boxes[0].max_corner),
			_mm(boxes[1].min_corner), _mm(boxes[1].max_corner), level.debris, 1100, wide):
		return "the rock and the lips left a 1.1 m ship room"
	if _closes(level, wide, 1100):
		return "the rock was said to close an opening the lips alone close"
	return ""


func test_known_route_counts_the_lips_with_the_debris() -> String:
	var level: LevelDef = _level(ROCK)
	var lips: LevelLips = LevelLips.build(level.union)
	var without: KnownRoute = _route(level, null)
	if without.length_mm == EscapePath.UNREACHABLE or not without.blocked_openings.is_empty():
		return "without the lips the rock closed the tunnel"
	var with: KnownRoute = _route(level, lips)
	if with.length_mm != EscapePath.UNREACHABLE:
		return "with the lips a route of %d mm passed the rock" % with.length_mm
	if with.blocked_openings != [0] or with.blocked_centres_mm != [Vector3i(0, 0, -9000)]:
		return "blocked %s at %s, expected opening 0 at (0, 0, -9000)" \
				% [with.blocked_openings, with.blocked_centres_mm]
	# No debris, or debris not yet fallen: the lips alone change nothing.
	var clear: KnownRoute = _route(_level(""), lips)
	var plain: KnownRoute = _route(_level(""), null)
	if clear.length_mm != plain.length_mm or clear.points_mm != plain.points_mm:
		return "the lips alone changed the route: %d against %d" % [clear.length_mm, plain.length_mm]
	level.debris.elapsed_ticks = 0
	if _route(level, lips).length_mm != plain.length_mm:
		return "a rock still up closed the opening with the lips"
	return ""


## `BoxSplit` counts the lips too: a slab that leaves the tunnel 1.8 m above it
## splits the tunnel only with the room's lips beside it.
func test_a_box_split_counts_the_lips() -> String:
	var level: LevelDef = _level(LOW_SLAB)
	var lips: LevelLips = LevelLips.build(level.union)
	var tunnel: BoxBounds = level.union.boxes[1]
	var low: Vector3i = _mm(tunnel.min_corner)
	var high: Vector3i = _mm(tunnel.max_corner)
	if not BoxSplit.splits(low, high, level.debris, 1000).is_empty():
		return "the slab alone split the tunnel"
	var cuts: Array[Vector3i] = BoxSplit.splits(low, high, level.debris, 1000, lips)
	if cuts != [Vector3i(0, 2, -10300)]:
		return "with the lips the tunnel split at %s, expected [(0, 2, -10300)]" % [cuts]
	if _route(level, null).length_mm == EscapePath.UNREACHABLE:
		return "without the lips the slab closed the route"
	if _route(level, lips).length_mm != EscapePath.UNREACHABLE:
		return "with the lips a route passed the slab"
	return ""


## The generator's graph agrees with `KnownRoute` given the lips, which it
## builds from the level's walls itself.
func test_the_opening_graph_counts_the_lips() -> String:
	for debris: String in [ROCK, ASIDE, LOW_SLAB, ""]:
		var level: LevelDef = _level(debris)
		var graph: OpeningGraph = OpeningGraph.new(level, SHIP_RADIUS)
		if graph.lips == null or graph.lips.size() != LevelLips.build(level.union).size():
			return "the graph did not build the level's lips"
		var closed: Array[bool] = []
		for k: int in graph.opening_count():
			closed.append(graph.blocks(k, level.debris))
		var splits: Array[Vector4i] = []
		for index: int in level.debris.size():
			splits.append_array(graph.splits_by(level.debris, index))
		var graph_route: bool = graph.connected(closed, splits)
		var known: bool = _route(level, graph.lips).length_mm != EscapePath.UNREACHABLE
		if graph_route != known:
			return "with debris [%s] the graph says %s, KnownRoute %s" % [debris, graph_route, known]
		var expected: bool = debris == ASIDE or debris == ""
		if graph_route != expected:
			return "with debris [%s] the graph found a route: %s" % [debris, graph_route]
	return ""


## The tick's guard holds back a rock that closes the ship's last route only
## with the lips beside it, and lets the one off to the side fall.
func test_the_guard_holds_back_a_rock_that_closes_the_tunnel_with_the_lips() -> String:
	var held: Sim = _guard_sim(ROCK)
	if not held.debris.is_skipped(0) or held.debris.is_solid(0):
		return "the rock that closes the tunnel with the lips was let fall"
	var fell: Sim = _guard_sim(ASIDE)
	if fell.debris.is_skipped(0) or not fell.debris.is_solid(0):
		return "the rock off to the side was held back"
	# Replays the same: the guard reads only the walls, the lips built from them
	# and the debris.
	if _guard_sim(ROCK).state_hash() != held.state_hash():
		return "the same run gave two hashes"
	return ""


## A ship parked deep in the tunnel, the reactor dead, `debris_text` falling
## a moment later; stepped until it is due.
func _guard_sim(debris_text: String) -> Sim:
	var sim: Sim = Sim.new(1952, 1)
	var level: LevelDef = _level("")
	sim.set_walls(level.union)
	sim.set_start_pose(0, Vector3(0, 0, -2), Basis())
	sim.set_reactor(ReactorState.parse_json('{"position": [0, 0, -60], "radius": 0.5,'
		+ ' "hull": 1, "meltdown_seconds": 60, "exit_radius": 1}'))
	sim.set_debris(MeltdownDebris.parse_json('[%s]' % debris_text))
	sim.step([ShipInput.new()])
	sim.ships[0].position = Vector3(0, 0, -40)
	sim.reactor.apply_damage(1.0)
	for i: int in 30:
		sim.step([ShipInput.new()])
		sim.ships[0].position = Vector3(0, 0, -40)
		sim.ships[0].velocity = Vector3.ZERO
	return sim


## `LipClearance`'s shortcuts (bands narrowing the rectangle, shapes dropped,
## answers remembered) give the plain test's answer: each lip near an opening
## rebuilt as a solid box entry, tested with no lips. Over generated openings,
## three ship sizes, rocks of several sizes in and around each opening, and the
## level's own debris all fallen.
func test_the_lip_shortcuts_give_the_plain_answer_on_generated_openings() -> String:
	var compared: int = 0
	var closed: int = 0
	for level_seed: int in EQUAL_SEEDS:
		var level: LevelDef = SeedLevelCache.level(level_seed)
		var lips: LevelLips = LevelLips.build(level.union)
		var boxes: Array[BoxBounds] = level.union.boxes
		var fallen: MeltdownDebris = MeltdownDebris.new()
		if level.debris != null:
			fallen = level.debris.fresh_copy()
		fallen.elapsed_ticks = 1000000
		for i: int in boxes.size():
			for j: int in range(i + 1, boxes.size()):
				var a_min: Vector3i = _mm(boxes[i].min_corner)
				var a_max: Vector3i = _mm(boxes[i].max_corner)
				var b_min: Vector3i = _mm(boxes[j].min_corner)
				var b_max: Vector3i = _mm(boxes[j].max_corner)
				var low: Vector3i = a_min.max(b_min)
				var high: Vector3i = a_max.min(b_max)
				if not (low.x < high.x and low.y < high.y and low.z < high.z):
					continue
				for radius_mm: int in [700, 1000, 1400]:
					for k: int in 8:
						var rock: MeltdownDebris = fallen if k == 7 else _probe((low + high) / 2, k)
						var plain: MeltdownDebris = _with_lips_as_boxes(rock, lips, low, high, radius_mm)
						if plain == null:
							continue
						var fast: bool = OpeningClearance.blocked(a_min, a_max, b_min, b_max, rock,
							radius_mm, lips)
						if fast != OpeningClearance.blocked(a_min, a_max, b_min, b_max, plain, radius_mm):
							return "seed %d, boxes %d and %d, %d mm ship, probe %d: %s with the shortcuts" \
									% [level_seed, i, j, radius_mm, k, fast]
						compared += 1
						closed += 1 if fast else 0
	if compared < 1000 or closed < 100:
		return "only %d cases compared, %d closed: the test proves little" % [compared, closed]
	return ""


## Probe `k` near `centre_mm`: none for 0, else a rock of growing size, up to
## 3 m (generated openings are up to 8 m across), moved about the centre.
func _probe(centre_mm: Vector3i, k: int) -> MeltdownDebris:
	var rock: MeltdownDebris = MeltdownDebris.new()
	if k > 0:
		rock.positions_mm.append(centre_mm + Vector3i((k % 3 - 1) * 400, (k / 3 - 1) * 300, 0))
		rock.radii_mm.append(500 * k)
		rock.sizes_mm.append(Vector3i.ZERO)
		rock.after_ticks.append(1)
		rock.skipped.append(false)
	rock.elapsed_ticks = 1
	return rock


## `rock` plus every lip near the opening as a solid box entry, or null when a
## lip's centre is not a whole millimetre (a box entry's centre must be).
func _with_lips_as_boxes(rock: MeltdownDebris, lips: LevelLips, low: Vector3i, high: Vector3i,
		radius_mm: int) -> MeltdownDebris:
	var plain: MeltdownDebris = rock.fresh_copy()
	plain.elapsed_ticks = rock.elapsed_ticks
	# Spheres built without sizes leave the lists short; a lip needs its own.
	while plain.sizes_mm.size() < plain.size():
		plain.sizes_mm.append(Vector3i.ZERO)
	while plain.skipped.size() < plain.size():
		plain.skipped.append(false)
	var reach: Vector3 = Vector3.ONE * (radius_mm / 1000.0)
	for index: int in lips.near(Vector3(low) / 1000.0 - reach, Vector3(high) / 1000.0 + reach):
		var lip_low: Vector3i = _mm(lips.lows[index])
		var lip_high: Vector3i = _mm(lips.highs[index])
		var twice: Vector3i = lip_low + lip_high
		if twice.x % 2 != 0 or twice.y % 2 != 0 or twice.z % 2 != 0:
			return null
		plain.positions_mm.append(twice / 2)
		plain.radii_mm.append(0)
		plain.sizes_mm.append(lip_high - lip_low)
		plain.after_ticks.append(1)
		plain.skipped.append(false)
	return plain
