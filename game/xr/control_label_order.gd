class_name ControlLabelOrder
extends RefCounted

## The order and height of a hand's label rows (#1711, PLT-5, GFX-2).
##
## The rows used to stand in one fixed order. When the hand turned, a part low
## on the controller could be seen above one high on it, so two leaders crossed
## and the owner could not tell which line named which button. Now the rows
## follow their buttons as the eye sees them: in the order of each button's
## angle round the controller's centre, starting on the inner side's top, over
## the top, down the column's side and back under to the inner side, and each
## row as near its button's height as the rows' spacing allows. Angle alone
## can still cross two leaders whose buttons lie at one angle but different
## distances from the centre, so `arrange` then swaps any two rows whose
## leaders cross until none do: swapping shortens the two lines, so it ends.


## Control -> where its button is seen, in the plane facing the eye through
## the sphere's `centre`: where the line from `eye` through the button meets
## that plane, as `Vector2(x, y)` from the centre along `basis.x` and
## `basis.y`. Seen this way a leader crosses another in the plane exactly when
## it does in the eye. `points`, `centre` and `eye` share one frame.
static func seen_points(points: Dictionary, centre: Vector3, basis: Basis, eye: Vector3) -> Dictionary:
	var seen: Dictionary = {}
	var normal: Vector3 = basis.z
	for control: Variant in points:
		var ray: Vector3 = (points[control] as Vector3) - eye
		var along: float = ray.dot(normal)
		# A button level with the eye or behind it is taken straight across.
		var hit: Vector3 = points[control]
		if along < -0.0001:
			hit = eye + ray * ((centre - eye).dot(normal) / along)
		var offset: Vector3 = hit - centre
		seen[control] = Vector2(offset.dot(basis.x), offset.dot(basis.y))
	return seen


## `controls` sorted by the angle of their buttons in `seen`, top of the
## column first, for a column on `side` (+1 the eye's right, -1 its left).
## Controls with no button seen keep their place in `ControlLabelLayout.CONTROLS`
## among themselves and go below the rest. Ties keep that order too.
static func by_angle(controls: Array[String], seen: Dictionary, side: float) -> Array[String]:
	var keyed: Array = []
	for control: String in controls:
		var rank: int = ControlLabelLayout.CONTROLS.find(control)
		var angle: float = -INF
		if seen.has(control):
			var point: Vector2 = seen[control]
			# atan2 from the column's side: +180 on the inner side's top, 0 out
			# towards the column, -180 on the inner side's bottom.
			angle = atan2(point.y, side * point.x)
			if is_equal_approx(angle, -PI):
				angle = PI  # Straight inwards counts as the top.
		keyed.append([angle, rank, control])
	keyed.sort_custom(_before)
	var order: Array[String] = []
	for entry: Array in keyed:
		order.append(str(entry[2]))
	return order


## The middle height of each row, top row first: as near each of `wanted` as
## rows of `pitches` with `gap` between them allow, keeping their order (least
## squares, by pooling adjacent rows that would run into each other).
static func stack(wanted: Array[float], pitches: Array[float], gap: float) -> Array[float]:
	var count: int = wanted.size()
	# Distance of each row's middle below the first row's, packed tight.
	var drop: Array[float] = []
	for i: int in count:
		drop.append(0.0 if i == 0 else drop[i - 1] + 0.5 * pitches[i - 1] + gap + 0.5 * pitches[i])
	# Rows lifted by their drop must not rise downwards; pool those that do.
	var sums: Array[float] = []
	var sizes: Array[int] = []
	for i: int in count:
		sums.append(wanted[i] + drop[i])
		sizes.append(1)
		while sums.size() > 1 and sums[-2] / sizes[-2] < sums[-1] / sizes[-1]:
			sums[-2] += sums[-1]
			sizes[-2] += sizes[-1]
			sums.pop_back()
			sizes.pop_back()
	var heights: Array[float] = []
	for block: int in sums.size():
		for _row: int in sizes[block]:
			heights.append(sums[block] / sizes[block] - drop[heights.size()])
	return heights


## [order, heights] of the rows of `controls`: by angle (`by_angle`), each
## row wanting `rise` above its button, stacked with `stack`, then rows whose
## leaders (button in `seen` to the row's inner edge at `x`) cross swapped.
## `pitches` gives each control's row height.
static func arrange(controls: Array[String], seen: Dictionary, side: float, x: float,
		pitches: Dictionary, gap: float, rise: float) -> Array:
	var order: Array[String] = by_angle(controls, seen, side)
	var heights: Array[float] = _heights(order, seen, pitches, gap, rise)
	for _pass: int in order.size() * order.size():
		var pair: Vector2i = _first_crossing(order, heights, seen, x)
		if pair.x < 0:
			break
		var held: String = order[pair.x]
		order[pair.x] = order[pair.y]
		order[pair.y] = held
		heights = _heights(order, seen, pitches, gap, rise)
	return [order, heights]


## True when segments a0-a1 and b0-b1 pass through each other (not merely touch).
static func segments_cross(a0: Vector2, a1: Vector2, b0: Vector2, b1: Vector2) -> bool:
	var d1: float = (a1 - a0).cross(b0 - a0)
	var d2: float = (a1 - a0).cross(b1 - a0)
	var d3: float = (b1 - b0).cross(a0 - b0)
	var d4: float = (b1 - b0).cross(a1 - b0)
	return d1 * d2 < 0.0 and d3 * d4 < 0.0


static func _heights(order: Array[String], seen: Dictionary, pitches: Dictionary, gap: float,
		rise: float) -> Array[float]:
	var wanted: Array[float] = []
	var rows: Array[float] = []
	for control: String in order:
		wanted.append(rise + ((seen[control] as Vector2).y if seen.has(control) else -INF))
		rows.append(float(pitches[control]))
	# A row with no button seen wants to sit as low as the others let it.
	for i: int in wanted.size():
		if is_inf(wanted[i]):
			wanted[i] = (wanted[i - 1] if i > 0 else rise) - rows[i]
	return stack(wanted, rows, gap)


static func _first_crossing(order: Array[String], heights: Array[float], seen: Dictionary, x: float) -> Vector2i:
	for i: int in order.size():
		for j: int in range(i + 1, order.size()):
			if seen.has(order[i]) and seen.has(order[j]) and segments_cross(seen[order[i]],
					Vector2(x, heights[i]), seen[order[j]], Vector2(x, heights[j])):
				return Vector2i(i, j)
	return Vector2i(-1, -1)


static func _before(a: Array, b: Array) -> bool:
	if a[0] != b[0]:
		return float(a[0]) > float(b[0])
	return int(a[1]) < int(b[1])
