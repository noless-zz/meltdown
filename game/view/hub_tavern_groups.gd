class_name HubTavernGroups
extends RefCounted

## Where the miners without a seat stand (#2751, part of #2520; CRW-2, CRW-4,
## ARC-4, DEV-7): in small groups over the whole hall. The owner of a hall
## filled from its near end: "clumped together too much".
##
## Group centres lie on a staggered grid over the floor. A group's places are
## on a ring round its centre, the first at the back as seen from the spec's
## `open_to_m` (just inside the doorway) and the rest to its left and right in
## turn, so the side towards the doorway stays open. Each miner faces part way
## between the group's middle and that point (`turn`), so a group looks like a
## talk and still shows its chests: role badge and rank bars (CRW-4).
##
## The groups are put in an order in which each next one is the farthest from
## all before it and from the seats. So any crew covers the whole hall, and a
## larger one fills in between: how far apart the groups are follows from how
## many miners there are. The first time round each takes the next of `sizes`; only when every group
## has started do they grow to all the places their ring has.
##
## The order does not depend on the crew, so one more miner takes the next place
## and nobody else moves. Presentation only (ARC-3, MP-2).

const JITTER_SALT: String = "tavern_group"
## A bucket's width in metres, for finding who stands near a point; no two
## distances compared below are larger.
const BUCKET_M: float = 1.0
## The most a ring holds. `HubTavernStandingSpec` refuses larger `sizes`.
const MAX_SIZE: int = 5
const MIN_SIZE: int = 2


## The standing places on `rect` in fill order, each {"position": Vector2,
## "yaw": radians, "group": number from 0}. `avoid` are the props' rectangles,
## `seats` the taken seats and `kept` the areas `HubTavernKeepClear` found.
static func plan(rect: Rect2, standing: Dictionary, avoid: Array[Rect2], seats: Array[Vector2], kept: Dictionary) -> Array[Dictionary]:
	var groups: Array[Dictionary] = _ordered(_found(rect, standing, avoid, seats, kept), rect, seats, standing)
	var sizes: Array = standing["sizes"]
	var places: Array[Dictionary] = []
	for g: int in groups.size():
		_take(groups[g], g, 0, int(sizes[g % sizes.size()]), places)
	for g: int in groups.size():
		_take(groups[g], g, int(sizes[g % sizes.size()]), MAX_SIZE, places)
	return places


static func _take(group: Dictionary, number: int, from: int, to: int, places: Array[Dictionary]) -> void:
	for place: Dictionary in (group["places"] as Array).slice(from, to):
		place["group"] = number
		places.append(place)


## Every group the floor has room for, {"centre", "places"}, row by row.
static func _found(rect: Rect2, standing: Dictionary, avoid: Array[Rect2], seats: Array[Vector2], kept: Dictionary) -> Array[Dictionary]:
	var inner: Rect2 = rect.grow(-float(standing["edge_m"]))
	var spacing: float = standing["group_spacing_m"]
	var radius: float = standing["group_radius_m"]
	var apart: float = standing["apart_m"]
	var open_to: Vector2 = standing["open_to"]
	# The angle between two neighbours on the ring that stand `apart` from each other.
	var step: float = 2.0 * asin(minf(1.0, apart / (2.0 * radius)))
	var buckets: Dictionary[Vector2i, PackedVector2Array] = {}
	var groups: Array[Dictionary] = []
	var row: int = 0
	var z: float = inner.position.y + radius
	while z <= inner.end.y:
		var x: float = inner.position.x + radius + (spacing * 0.5 if row % 2 == 1 else 0.0)
		while x <= inner.end.x:
			var centre: Vector2 = Vector2(x, z)
			var number: int = groups.size()
			var away: Vector2 = (centre - open_to).normalized().rotated(
				deg_to_rad(jitter(number, 1) * float(standing["group_jitter_deg"])))
			var places: Array[Dictionary] = []
			for i: int in MAX_SIZE:
				@warning_ignore("integer_division")
				var round_by: float = step * float((i + 1) / 2) * (1.0 if i % 2 == 1 else -1.0)
				var at: Vector2 = centre + away.rotated(round_by) * radius
				# A small ring has not room for them all: the last would stand in the first.
				var fits: bool = places.all(func(other: Dictionary) -> bool:
					return at.distance_to(other["position"]) > apart - 0.001)
				if fits and inner.has_point(at) and _clear(at, standing, avoid, seats, kept) and not _crowded(buckets, at, apart):
					places.append({"position": at, "yaw": _yaw(at, centre, open_to, standing, number * MAX_SIZE + i)})
			if places.size() >= MIN_SIZE:
				for place: Dictionary in places:
					var bucket: Vector2i = _bucket(place["position"])
					var held: PackedVector2Array = buckets.get(bucket, PackedVector2Array())
					held.append(place["position"])
					buckets[bucket] = held
				groups.append({"centre": centre, "places": places})
			x += spacing
		z += spacing * sqrt(3.0) * 0.5
		row += 1
	return groups


## `groups` so that each next one is the farthest from those before it and from
## `seats`; a wall counts as a group as far behind it, or the first ones would
## all stand in the corners. One that would stand in line with an earlier one as seen from the
## doorway counts as half as far, while there is room elsewhere.
static func _ordered(groups: Array[Dictionary], rect: Rect2, seats: Array[Vector2], standing: Dictionary) -> Array[Dictionary]:
	var open_to: Vector2 = standing["open_to"]
	var lane: float = standing["lane_m"]
	var count: int = groups.size()
	var gaps: PackedFloat32Array = PackedFloat32Array()
	var from_door: PackedVector2Array = PackedVector2Array()
	var ranges: PackedFloat32Array = PackedFloat32Array()
	for group: Dictionary in groups:
		var centre: Vector2 = group["centre"]
		var from: Vector2 = centre - open_to
		var to_wall: Vector2 = (centre - rect.position).min(rect.end - centre)
		var gap: float = 2.0 * minf(to_wall.x, to_wall.y)
		for seat: Vector2 in seats:
			gap = minf(gap, seat.distance_to(centre))
		gaps.append(gap)
		from_door.append(from)
		ranges.append(maxf(from.length(), 0.001))
	var ordered: Array[Dictionary] = []
	for turn: int in count:
		var best: int = 0
		for g: int in count:
			if gaps[g] > gaps[best]:
				best = g
		ordered.append(groups[best])
		gaps[best] = -1000.0  # Taken: below every gap still open.
		var at: Vector2 = from_door[best]
		for g: int in count:
			var gap: float = at.distance_to(from_door[g])
			if gap * 0.5 < gaps[g] and at.dot(from_door[g]) > 0.0 \
					and absf(at.cross(from_door[g])) < lane * maxf(ranges[best], ranges[g]):
				gap *= 0.5
			gaps[g] = minf(gaps[g], gap)
	return ordered


## The turn of the miner at `at`: from facing `open_to` the share `turn` of the
## way round to facing the group's `centre`.
static func _yaw(at: Vector2, centre: Vector2, open_to: Vector2, standing: Dictionary, number: int) -> float:
	var outward: float = HubTavernPlaces.yaw_towards(at, open_to)
	var inward: float = HubTavernPlaces.yaw_towards(at, centre)
	return lerp_angle(outward, inward, float(standing["turn"])) + deg_to_rad(jitter(number, 2) * float(standing["yaw_jitter_deg"]))


static func _clear(at: Vector2, standing: Dictionary, avoid: Array[Rect2], seats: Array[Vector2], kept: Dictionary) -> bool:
	if HubTavernKeepClear.blocks(kept, at, float(standing["prop_clear_m"])):
		return false
	for rect: Rect2 in avoid:
		if HubTavernPlaces.nearest(rect, at).distance_to(at) < float(standing["prop_clear_m"]):
			return false
	for seat: Vector2 in seats:
		if seat.distance_to(at) < float(standing["seat_clear_m"]):
			return false
	return true


## Whether someone in `buckets` stands nearer to `at` than `apart`.
static func _crowded(buckets: Dictionary[Vector2i, PackedVector2Array], at: Vector2, apart: float) -> bool:
	var here: Vector2i = _bucket(at)
	for dx: int in [-1, 0, 1]:
		for dz: int in [-1, 0, 1]:
			for other: Vector2 in buckets.get(here + Vector2i(dx, dz), PackedVector2Array()):
				if other.distance_to(at) < apart:
					return true
	return false


static func _bucket(at: Vector2) -> Vector2i:
	return Vector2i((at / BUCKET_M).floor())


## A number in -1..1 fixed by `number` and `channel`.
static func jitter(number: int, channel: int) -> float:
	return float(hash([JITTER_SALT, number, channel]) & 0xFFFF) / 65535.0 * 2.0 - 1.0
