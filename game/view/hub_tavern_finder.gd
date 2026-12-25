class_name HubTavernFinder
extends RefCounted

## Which miner of the tavern's crowd the pilot points at or stands close to
## (#2939; CRW-5, PRF-1). A full hall holds 1000, so the places are sorted once
## into 1 m squares and only the squares along the ray or round the pilot are
## looked at; the few who have walked off are looked at one by one, where they
## are now. Reads the crowd and writes nothing (ARC-3, MP-2).

const NOBODY: int = -1
const SQUARE_M: float = 1.0
## Half a figure's width, arms included, and its height standing at scale 1.
const BODY_M: float = 0.32
const TALL_M: float = 1.8
## A hand's ray may miss a miner by this much and still mean him.
const SLACK_DEG: float = 1.5
## The miner already pointed at is this much wider, so a trembling hand keeps him.
const HELD_SHARE: float = 1.4
## Another miner must be this much nearer than the one the pilot stands by.
const HELD_NEAR_M: float = 0.15
## A ray steeper than this in plan points at the floor or the ceiling.
const LEAST_PLAN: float = 0.05

var sight: HubTavernSight = null

var _crowd: HubTavernCrowd = null
var _squares: Dictionary[Vector2i, PackedInt32Array] = {}
var _floor_y: float = 0.0
var _hip_m: float = 0.0


func _init(crowd: HubTavernCrowd, p_sight: HubTavernSight) -> void:
	_crowd = crowd
	sight = p_sight
	_floor_y = sight.inside.position.y
	_hip_m = crowd.spec.hip
	for i: int in crowd.places.size():
		var at: Vector3 = crowd.places[i]["position"]
		var square: Vector2i = _square(Vector2(at.x, at.z))
		var held: PackedInt32Array = _squares.get(square, PackedInt32Array())
		held.append(i)
		_squares[square] = held


## The nearest miner the ray from `origin` along `direction` meets within
## `reach`, or the one it misses least, or `NOBODY`. `held` is the one it met
## last. `eye` must see him too.
func pointed(origin: Vector3, direction: Vector3, eye: Vector3, reach: float, held: int = NOBODY) -> int:
	var flat: Vector2 = Vector2(direction.x, direction.z)
	if direction.length_squared() < 0.000001 or flat.length() < LEAST_PLAN * direction.length():
		return NOBODY
	var slope: float = direction.y / flat.length()
	var along: Vector2 = flat.normalized()
	var from: Vector2 = Vector2(origin.x, origin.z)
	var slack: float = tan(deg_to_rad(SLACK_DEG))
	var best: int = NOBODY
	var best_ahead: float = INF
	var best_miss: float = INF  # Past his body's edge, as a share of the distance; 0 for a hit.
	var spots: PackedVector2Array = _crowd.spots
	var widest: float = BODY_M * HELD_SHARE + slack * reach
	for i: int in _along(from, along, reach, widest):
		var to: Vector2 = spots[i] - from
		var ahead: float = to.dot(along)
		if absf(to.cross(along)) > widest or ahead <= 0.0 or ahead > reach or not _stands(i):
			continue
		var body: float = BODY_M * (HELD_SHARE if i == held else 1.0)
		var miss: float = maxf(absf(to.cross(along)) - body, 0.0) / ahead
		if miss > slack or miss > best_miss or (miss == best_miss and ahead >= best_ahead):
			continue
		var height: float = origin.y + slope * ahead - _floor_y
		if height < -slack * ahead or height > _top(i) + slack * ahead:
			continue
		best = i
		best_ahead = ahead
		best_miss = miss
	if best == NOBODY:
		return NOBODY
	var met: Vector2 = from + along * maxf(best_ahead - BODY_M, 0.0)
	var hit: Vector3 = Vector3(met.x, origin.y + slope * maxf(best_ahead - BODY_M, 0.0), met.y)
	return best if sight.clear(origin, hit) and not sight.blocked(origin, hit) and seen(best, eye) else NOBODY


## The miner nearest `eye` within `reach` in plan and within `cone_deg` of the
## way `facing`, or `NOBODY`. `held` stays until another is clearly nearer.
func near(eye: Vector3, facing: Vector3, reach: float, cone_deg: float, held: int = NOBODY) -> int:
	var from: Vector2 = Vector2(eye.x, eye.z)
	var ahead: Vector2 = Vector2(facing.x, facing.z).normalized()
	var least: float = cos(deg_to_rad(cone_deg))
	var best: int = NOBODY
	var best_m: float = INF
	for i: int in _round(from, reach):
		var to: Vector2 = _crowd.spots[i] - from
		var away: float = to.length()
		if away > reach or to.dot(ahead) < least * away or not _stands(i):
			continue
		if i == held:
			away -= HELD_NEAR_M
		if away < best_m and seen(i, eye):
			best = i
			best_m = away
	return best


## Whether the pilot at `eye` sees miner `i`: a part of him, not all.
func seen(i: int, eye: Vector3) -> bool:
	return sight.clear(eye, chest(i), BODY_M * 0.75)


## The middle of miner `i`'s chest where he is now.
func chest(i: int) -> Vector3:
	var at: Vector2 = _crowd.spots[i]
	return Vector3(at.x, _floor_y + _top(i) * 0.72, at.y)


## The top of miner `i`'s helmet above the floor; one in a seat is lower by what his legs bend.
func _top(i: int) -> float:
	var place: Dictionary = _crowd.places[i]
	var seat: float = place["seat"]
	return TALL_M * float(place["scale"]) - (maxf(_hip_m - seat, 0.0) if seat > 0.0 else 0.0)


## Everybody in the squares within `side` of the ray, and the walkers.
func _along(from: Vector2, along: Vector2, reach: float, side: float) -> PackedInt32Array:
	var to: Vector2 = from + along * reach
	var found: PackedInt32Array = _walked()
	for x: int in range(floori((minf(from.x, to.x) - side) / SQUARE_M), floori((maxf(from.x, to.x) + side) / SQUARE_M) + 1):
		# The part of the ray over this column of squares, widened by `side`.
		var low: Vector2 = from
		var high: Vector2 = to
		if absf(along.x) > 0.001:
			var a: float = clampf((float(x) * SQUARE_M - side - from.x) / along.x, 0.0, reach)
			var b: float = clampf((float(x + 1) * SQUARE_M + side - from.x) / along.x, 0.0, reach)
			low = from + along * a
			high = from + along * b
		for y: int in range(floori((minf(low.y, high.y) - side) / SQUARE_M), floori((maxf(low.y, high.y) + side) / SQUARE_M) + 1):
			_add(Vector2i(x, y), found)
	return found


func _round(at: Vector2, reach: float) -> PackedInt32Array:
	var found: PackedInt32Array = _walked()
	var low: Vector2i = _square(at - Vector2.ONE * reach)
	var high: Vector2i = _square(at + Vector2.ONE * reach)
	for x: int in range(low.x, high.x + 1):
		for y: int in range(low.y, high.y + 1):
			_add(Vector2i(x, y), found)
	return found


## The places in `square`; who stands there is `_stands`' to say.
func _add(square: Vector2i, found: PackedInt32Array) -> void:
	if _squares.has(square):
		found.append_array(_squares[square])


## The walkers, wherever they are.
func _walked() -> PackedInt32Array:
	var found: PackedInt32Array = PackedInt32Array()
	for walker: HubTavernWalker in _crowd.walkers.list:
		found.append(walker.home)
	return found


## Whether place `i` of the crowd is a shown miner's.
func _stands(i: int) -> bool:
	return i < _crowd.shown_roles.size()


static func _square(at: Vector2) -> Vector2i:
	return Vector2i((at / SQUARE_M).floor())
