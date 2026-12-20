class_name HubTavernWalkFloor
extends RefCounted

## The floor the tavern's walking miners walk on (#2789, part of #2521 and
## #2520; CRW-2, PRF-1): which of it is clear, and the way from one standing
## place to another. `HubTavernWalkers` does the walking.
##
## A grid of `CELL_M` squares over the standing area. A cell is open when every
## point in it is clear of the walls, the props, the seats and the kept areas by
## what the crowd file asks of a standing miner, and a straight step to an open
## neighbour passes no standing miner nearer than `apart_m`. A place may lie
## nearer to a wall or a neighbour than that, so a way starts and ends with a
## short straight piece (`_gate`), checked point by point.
##
## The room's part is marked with whole rows at once and the miners are added a
## few at a time by the caller, so a full hall costs no frame much.
## Presentation only (ARC-3, MP-2).

const CELL_M: float = 0.2
## From a cell's middle to its corner.
const CORNER_M: float = CELL_M * 0.70711
## A line is looked at this often, so no point of it is farther than half of
## this from one looked at.
const LOOK_M: float = 0.1
## A bucket's width, for finding who stands near a line.
const BUCKET_M: float = 1.0
## Two places of one group stand `apart_m` apart to the rounding.
const ROUNDING_M: float = 0.002
## How many cells away from a place the open floor may begin.
const GATE_CELLS: int = 4

var apart: float = 0.0

var _grid: AStarGrid2D = AStarGrid2D.new()
var _corner: Vector2 = Vector2.ZERO
var _inner: Rect2 = Rect2()
var _standing: Dictionary = {}
var _avoid: Array[Rect2] = []
var _seats: Array[Vector2] = []
var _kept: Dictionary = {}
var _miners: Dictionary[Vector2i, PackedVector2Array] = {}
## The cells round one, nearest first.
var _around: Array[Vector2i] = []


## The floor `rect` of a crowd's `standing` block, with the same `avoid`, `seats`
## and `kept` areas that `HubTavernGroups.plan` was given.
func _init(rect: Rect2, standing: Dictionary, avoid: Array[Rect2], seats: Array[Vector2], kept: Dictionary) -> void:
	apart = standing["apart_m"]
	_standing = standing
	_avoid = avoid
	_seats = seats
	_kept = kept
	_corner = rect.position
	_inner = rect.grow(-float(standing["edge_m"]))
	_grid.region = Rect2i(Vector2i.ZERO, Vector2i((rect.size / CELL_M + Vector2.ONE * 0.001).floor()))
	_grid.cell_size = Vector2.ONE * CELL_M
	_grid.offset = rect.position + Vector2.ONE * CELL_M * 0.5
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_grid.update()
	for x: int in range(-GATE_CELLS, GATE_CELLS + 1):
		for y: int in range(-GATE_CELLS, GATE_CELLS + 1):
			_around.append(Vector2i(x, y))
	_around.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.length_squared() < b.length_squared() or (a.length_squared() == b.length_squared() and a < b))
	clear()


## Takes every miner off the floor; the room stays.
func clear() -> void:
	_miners.clear()
	_grid.fill_solid_region(_grid.region, true)
	var more: float = CORNER_M + LOOK_M * 0.5
	var off: float = float(_standing["prop_clear_m"]) + more
	_fill(_inner.grow(-more), false)
	for rect: Rect2 in _avoid:
		_fill(rect.grow(off), true)
	for rect: Rect2 in _kept["paths"]:
		_fill(rect.grow(off), true)
	for point: Vector2 in _kept["points"]:
		_fill_round(point, float(_kept["radius"]) + off)
	for seat: Vector2 in _seats:
		_fill_round(seat, float(_standing["seat_clear_m"]) + more)


## Adds a miner who stands at `at` and stays there.
func stand(at: Vector2) -> void:
	var bucket: Vector2i = Vector2i((at / BUCKET_M).floor())
	var held: PackedVector2Array = _miners.get(bucket, PackedVector2Array())
	held.append(at)
	_miners[bucket] = held
	_fill_round(at, _miner_round())


## The way from `from` to `to` as points to walk straight to in turn, `to` the
## last; empty when there is none. It goes round each of `past`, (x, z, how
## near its middle may be passed): who is in the way now.
func way(from: Vector2, to: Vector2, past: Array[Vector3] = []) -> PackedVector2Array:
	var closed: Array[Vector2i] = []
	for one: Vector3 in past:
		_close(Vector2(one.x, one.y), sqrt(one.z * one.z + CORNER_M * CORNER_M), closed)
	var found: PackedVector2Array = PackedVector2Array()
	var first: Vector2i = _gate(from, past)
	var last: Vector2i = _gate(to, past) if first.x >= 0 else first
	if last.x >= 0:
		found = _grid.get_point_path(first, last)
		if not found.is_empty():
			found.append(to)
	for cell: Vector2i in closed:
		_grid.set_point_solid(cell, false)
	return found


## Whether a walker can go straight from `from` to `to` over open floor,
## passing no standing miner nearer than `apart`, nor any of `past` (as for `way`).
func straight(from: Vector2, to: Vector2, past: Array[Vector3]) -> bool:
	var looks: int = ceili(from.distance_to(to) / LOOK_M)
	for i: int in looks + 1:
		var cell: Vector2i = _cell(from.lerp(to, float(i) / float(maxi(looks, 1))))
		if not _grid.is_in_boundsv(cell) or _grid.is_point_solid(cell):
			return false
	return _passes_all(from, to, past) and _passes_miners(from, to)


## Whether a miner may be at `at` as far as the room goes: the same test as for a place.
func room_allows(at: Vector2) -> bool:
	return _inner.grow(ROUNDING_M).has_point(at) and HubTavernGroups._clear(at, _standing, _avoid, _seats, _kept)


## The nearest open cell that can be walked to straight from `at` clear of `past`, or (-1, -1).
func _gate(at: Vector2, past: Array[Vector3]) -> Vector2i:
	var here: Vector2i = _cell(at)
	for step: Vector2i in _around:
		var cell: Vector2i = here + step
		if not _grid.is_in_boundsv(cell) or _grid.is_point_solid(cell):
			continue
		var middle: Vector2 = _grid.get_point_position(cell)
		if _passes_all(at, middle, past) and _passes_miners(at, middle) and _room_allows_line(at, middle):
			return cell
	return Vector2i(-1, -1)


func _room_allows_line(from: Vector2, to: Vector2) -> bool:
	var looks: int = ceili(from.distance_to(to) / LOOK_M)
	for i: int in looks:
		if not room_allows(from.lerp(to, float(i) / float(looks))):
			return false
	return true


## One who is nearer than that already (the pilot walks as he likes) may be walked away from.
static func _passes_all(from: Vector2, to: Vector2, past: Array[Vector3]) -> bool:
	for one: Vector3 in past:
		var other: Vector2 = Vector2(one.x, one.y)
		if not _passes(from, to, other, minf(one.z, from.distance_to(other))):
			return false
	return true


func _passes_miners(from: Vector2, to: Vector2) -> bool:
	var low: Vector2i = Vector2i(((from.min(to) - Vector2.ONE * apart) / BUCKET_M).floor())
	var high: Vector2i = Vector2i(((from.max(to) + Vector2.ONE * apart) / BUCKET_M).floor())
	for x: int in range(low.x, high.x + 1):
		for y: int in range(low.y, high.y + 1):
			for miner: Vector2 in _miners.get(Vector2i(x, y), PackedVector2Array()):
				if not _passes(from, to, miner, apart):
					return false
	return true


static func _passes(from: Vector2, to: Vector2, other: Vector2, least: float) -> bool:
	return Geometry2D.get_closest_point_to_segment(other, from, to).distance_to(other) >= least - ROUNDING_M


## How far round a miner the cells are closed: between two open cells, corner to
## corner, the line then still passes him `apart` away.
func _miner_round() -> float:
	return sqrt(apart * apart + CORNER_M * CORNER_M)


func _cell(at: Vector2) -> Vector2i:
	return Vector2i(((at - _corner) / CELL_M).floor())


## Closes the open cells within `radius` of `at` and lists them in `closed`.
func _close(at: Vector2, radius: float, closed: Array[Vector2i]) -> void:
	var low: Vector2i = _cell(at - Vector2.ONE * radius)
	var high: Vector2i = _cell(at + Vector2.ONE * radius)
	for x: int in range(low.x, high.x + 1):
		for y: int in range(low.y, high.y + 1):
			var cell: Vector2i = Vector2i(x, y)
			if _grid.is_in_boundsv(cell) and not _grid.is_point_solid(cell) \
					and _grid.get_point_position(cell).distance_to(at) < radius:
				_grid.set_point_solid(cell)
				closed.append(cell)


func _fill_round(at: Vector2, radius: float) -> void:
	for y: int in range(_cell(at - Vector2(0.0, radius)).y, _cell(at + Vector2(0.0, radius)).y + 1):
		var up: float = _corner.y + (float(y) + 0.5) * CELL_M - at.y
		if absf(up) < radius:
			var half: float = sqrt(radius * radius - up * up)
			_fill(Rect2(at.x - half, at.y + up - 0.001, half * 2.0, 0.002), true)


## Opens or closes every cell whose middle is in `rect`.
func _fill(rect: Rect2, solid: bool) -> void:
	var low: Vector2i = Vector2i(((rect.position - _corner) / CELL_M - Vector2.ONE * 0.5).ceil())
	var high: Vector2i = Vector2i(((rect.end - _corner) / CELL_M - Vector2.ONE * 0.5).floor())
	var cells: Rect2i = Rect2i(low, high - low + Vector2i.ONE).intersection(_grid.region) if high.x >= low.x and high.y >= low.y \
		else Rect2i()
	if cells.has_area():
		_grid.fill_solid_region(cells, solid)
