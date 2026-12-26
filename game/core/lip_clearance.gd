class_name LipClearance
extends RefCounted

## The solid lips around the openings in `OpeningClearance`'s test (#1859,
## #1952), kept apart so that file stays short. The lips are box entries like a
## blast door, but there are many of them near every opening, and the test's
## candidate points grow with the square of its shapes. So what the lips leave
## of an opening is worked out once per opening and ship radius and remembered
## on the `LevelLips` (`left`), the bands framing the opening narrow the
## rectangle the ship's line may cross at instead of adding shapes (`_narrow`),
## and shapes that cannot change the answer are dropped (`pruned`). Each step
## gives the answer the plain test gives; `test_lip_route_checks.gd` compares
## the two on generated levels. Whole millimetres and 64-bit floats, as in
## `OpeningClearance` (ARC-1, ARC-2).


## Narrows `rect` and adds to `discs` and `boxes` what the lips leave of the
## opening `low`..`high` (`_add_lips`), remembered on `lips` by the opening and the ship
## radius: the route searches ask about the same openings again and again.
static func left(lips: LevelLips, low: Vector3i, high: Vector3i, depth: int, r: float,
		radius_mm: int, rect: PackedFloat64Array, discs: PackedFloat64Array,
		boxes: PackedFloat64Array) -> void:
	var key: Array = ["left", low, high, depth, radius_mm]
	if not lips.clearance_memo.has(key):
		var narrowed: PackedFloat64Array = rect.duplicate()
		var lip_discs: PackedFloat64Array = []
		var lip_boxes: PackedFloat64Array = []
		_add_lips(lips, low, high, depth, r, narrowed, lip_discs, lip_boxes)
		LevelLips.remember(lips.clearance_memo, key, [narrowed, lip_discs, lip_boxes])
	var left: Array = lips.clearance_memo[key]
	for side: int in 4:
		rect[side] = left[0][side]
	discs.append_array(left[1])
	boxes.append_array(left[2])


## Adds what the lips near the opening `low`..`high` keep the ship's line out
## of, each as a box entry (#1859): a lip is solid like a blast door. Lip faces
## are float metres; rounded to 0.01 mm, float noise in the last bit cannot
## decide an answer.
##
## Most lips near an opening are the bands framing it, and the candidate points
## grow with the square of the shapes, so counting each band as two rectangles
## and four discs made every route search many times dearer (#1952). A band
## whose cross-section spans `rect` (the rectangle the ship's line may cross at)
## from side to side, and whose reach touches one side of it, covers exactly a
## strip of `rect` along that side: it moves that side in instead, and adds no
## shape. That is repeated, since a narrower `rect` lets more bands span it.
## `LevelLips.near` answers by 8 m grid cubes and also names lips beside the
## opening, or too far along the crossing axis to reach a ship's line; those
## are left out before anything is built, with a millimetre of slack.
static func _add_lips(lips: LevelLips, low: Vector3i, high: Vector3i, depth: int, r: float,
		rect: PackedFloat64Array, discs: PackedFloat64Array, boxes: PackedFloat64Array) -> void:
	var scale: float = float(RobotSpawn.SCALE)
	var reach: Vector3 = Vector3.ONE * (r / scale)
	var u: int = (depth + 1) % 3
	var v: int = (depth + 2) % 3
	# Per lip left: low u, low v, high u, high v, its reach; and its faces.
	var bands: Array[PackedFloat64Array] = []
	var faces: Array[Array] = []
	for index: int in lips.near(Vector3(low) / scale - reach, Vector3(high) / scale + reach):
		var lip_low: Vector3 = lips.lows[index] * scale
		var lip_high: Vector3 = lips.highs[index] * scale
		if lip_high[depth] < low[depth] - r - 1.0 or lip_low[depth] > high[depth] + r + 1.0 \
				or lip_high[u] < low[u] - 1.0 or lip_low[u] > high[u] + 1.0 \
				or lip_high[v] < low[v] - 1.0 or lip_low[v] > high[v] + 1.0:
			continue
		var face_low: PackedFloat64Array = []
		var face_high: PackedFloat64Array = []
		for axis: int in 3:
			face_low.append(roundf(lip_low[axis] * 100.0) / 100.0)
			face_high.append(roundf(lip_high[axis] * 100.0) / 100.0)
		var gap: float = maxf(0.0, maxf(float(low[depth]) - face_high[depth],
				face_low[depth] - float(high[depth])))
		if gap >= r:
			continue
		bands.append(PackedFloat64Array([face_low[u], face_low[v], face_high[u], face_high[v],
				sqrt(r * r - gap * gap)]))
		faces.append([face_low, face_high])
	var used: Array[bool] = []
	used.resize(bands.size())
	used.fill(false)
	var moved: bool = true
	while moved:
		moved = false
		for index: int in bands.size():
			if not used[index] and _narrow(rect, bands[index]):
				used[index] = true
				moved = true
	for index: int in bands.size():
		if not used[index]:
			OpeningClearance.add_box(faces[index][0], faces[index][1], Vector2i(low[depth], high[depth]), depth, r,
					discs, boxes)


## Moves a side of `rect` (low u, low v, high u, high v) in past `band` (low u,
## low v, high u, high v, reach) when the band spans `rect` across and the
## strip it covers holds that side: the strip is then all of `rect` up to its
## far edge grown by the reach. A rectangle covers only what lies strictly
## inside it (`OpeningClearance._free`), so a strip whose edge merely meets a side does not hold
## it: a ship that exactly fits still fits. True when a side moved.
static func _narrow(rect: PackedFloat64Array, band: PackedFloat64Array) -> bool:
	var reach: float = band[4]
	for along: int in 2:
		var across: int = 1 - along
		if band[across] > rect[across] or band[across + 2] < rect[across + 2]:
			continue
		var start: float = band[along] - reach + OpeningClearance.EDGE_SLACK_MM
		var end: float = band[along + 2] + reach - OpeningClearance.EDGE_SLACK_MM
		if start < rect[along] and rect[along] < end:
			rect[along] = band[along + 2] + reach
			return true
		if start < rect[along + 2] and rect[along + 2] < end:
			rect[along + 2] = band[along] - reach
			return true
	return false


## `discs` and `boxes` without the shapes that cannot change the answer, as
## [discs, boxes] (#1952): a lip adds two rectangles and four discs, and the
## candidate points grow with the square of the shapes, so with the lips
## counted most of the time went on shapes that decide nothing. Left out are a
## shape whose bounds miss `rect` by more than a millimetre (it covers no point
## `OpeningClearance` would count as inside) and a disc lying a millimetre or more inside a
## rectangle (that rectangle already covers every point it covers). Neither
## holds the only free point, so the answer is the same.
static func pruned(rect: PackedFloat64Array, discs: PackedFloat64Array,
		boxes: PackedFloat64Array) -> Array[PackedFloat64Array]:
	var kept_boxes: PackedFloat64Array = []
	for index: int in range(0, boxes.size(), 4):
		if OpeningClearance.meets_rect(boxes[index], boxes[index + 1], boxes[index + 2], boxes[index + 3], rect):
			kept_boxes.append_array(boxes.slice(index, index + 4))
	var kept_discs: PackedFloat64Array = []
	for index: int in range(0, discs.size(), 3):
		var cu: float = discs[index]
		var cv: float = discs[index + 1]
		var reach: float = sqrt(discs[index + 2])
		if not OpeningClearance.meets_rect(cu - reach, cv - reach, cu + reach, cv + reach, rect):
			continue
		var inside: bool = false
		for box: int in range(0, kept_boxes.size(), 4):
			if cu - reach >= kept_boxes[box] + 1.0 and cu + reach <= kept_boxes[box + 2] - 1.0 \
					and cv - reach >= kept_boxes[box + 1] + 1.0 and cv + reach <= kept_boxes[box + 3] - 1.0:
				inside = true
				break
		if not inside:
			kept_discs.append_array(discs.slice(index, index + 3))
	return [kept_discs, kept_boxes]
