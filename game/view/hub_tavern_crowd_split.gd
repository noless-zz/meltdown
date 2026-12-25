class_name HubTavernCrowdSplit
extends RefCounted

## Which of the tavern's shown miners are drawn as full figures and which as the
## hall's stand-ins (#2536, #2789; CRW-2, PRF-1). It writes the answer into the
## crowd's `near_places` and `far_places` and has `HubTavernCrowdWrites` plan the
## instance writes. Its own file, so the crowd keeps under the 300-line limit
## (#3026).

## Bits of a split key that hold the place index; the hall caps miners at 2000.
const PLACE_BITS: int = 16


## Draws each shown miner within the hall's `near_m` of `viewer` (in the
## crowd's space), up to the `max_near` nearest of them, as the full figure and
## the rest as stand-ins. Nearest first, so no stand-in stands nearer the
## viewer than a full figure (a crowded hall has far more than `max_near`
## within reach); equal distances go to the lower place, so a split is the
## same every time. Only decides who is near; `work` draws it, and until then
## every drawn miner shows as before (`HubTavernCrowdWrites`). A miner who has
## walked off counts as nearest, or he would come up to the viewer as a stand-in.
static func split(crowd: HubTavernCrowd, viewer: Vector3) -> void:
	crowd.split_from = viewer
	crowd.near_count = 0
	crowd.far_count = 0
	crowd.near_places.clear()
	crowd.far_places.clear()
	var from: Vector2 = Vector2(viewer.x, viewer.z)
	var is_near: PackedByteArray = _nearest(crowd, from)
	for i: int in crowd.shown_roles.size():
		if is_near[i] == 1:
			crowd.near_count += 1
			crowd.near_places.append(i)
		else:
			crowd.far_count += 1
			crowd.far_places.append(i)
	crowd.writes.plan(crowd)


## For each shown miner, 1 when it is one of the `max_near` nearest `from`
## within `near_m`, else 0.
static func _nearest(crowd: HubTavernCrowd, from: Vector2) -> PackedByteArray:
	var is_near: PackedByteArray = PackedByteArray()
	is_near.resize(crowd.shown_roles.size())
	is_near.fill(0)
	var reach: float = crowd.spec.hall.near * crowd.spec.hall.near
	# Each key is the squared distance in 0.1 mm² steps above the place index,
	# so the engine's own sort orders by distance and then by place; a sort with
	# a script comparator cost about ten times as much.
	var keys: PackedInt64Array = PackedInt64Array()
	for i: int in crowd.shown_roles.size():
		var gap: float = crowd.spots[i].distance_squared_to(from) if crowd.walkers.left[i] == 0 else 0.0
		if gap <= reach:
			keys.append((int(gap * 10000.0) << PLACE_BITS) | i)
	if keys.size() > crowd.spec.hall.max_near:
		keys.sort()
		keys.resize(crowd.spec.hall.max_near)
	for key: int in keys:
		is_near[key & ((1 << PLACE_BITS) - 1)] = 1
	return is_near
