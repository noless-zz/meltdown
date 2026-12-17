class_name HazardShapes
extends RefCounted

## Builds the meshes that make each meltdown hazard look like the thing it is
## (#2564; RUN-4, GFX-2, ARC-4): the owner could not tell rubble, a door and a
## fire apart when each was one faceted sphere or box (`fire_debris`, g6).
##
## - A fallen rock is a heap of rocks of different sizes and turns inside the
##   entry's sphere, so it reads as rubble.
## - A fallen slab or shut blast door is a panel in a frame, with ribs across
##   it and diagonal warning stripes on both faces.
## - A burning fire is crossed flame cards over a glowing bed; the flame shader
##   shapes each card into a tongue, so no hard face shows.
##
## Every mesh is one surface, so each entry stays one draw however many pieces
## it is made of (PRF-4). The numbers come from `DebrisLook`'s shape keys; the
## builders are seeded, so the same look gives the same meshes (ARC-1 does not
## bind the view, but the same level should look the same every run).
##
## Each builder returns {"mesh": ArrayMesh, "parts": Dictionary}; `parts` names
## what the mesh is made of, for tests and the acceptance check: "rocks" holds
## each rock's box in the mesh's own space.

## A stripe's vertices are painted this colour; `skin_hazard.gdshader` draws
## them in the hazard outline colour. Everything else is white, which it leaves.
const STRIPE: Color = Color(1.0, 0.0, 0.0)
const PLAIN: Color = Color.WHITE
## How far a heap's rock is stretched or squeezed per axis, at most.
const ROCK_STRETCH: Vector2 = Vector2(0.8, 1.15)
## How far each corner of a rock moves in or out, as a share of its size.
const ROCK_ROUGH: Vector2 = Vector2(0.8, 1.1)
## The door panel's half depth and a rib's, as shares of the slab's thickness.
const PANEL_HALF: float = 0.3
const RIB_HALF: float = 0.4
const RIB_HEIGHT: float = 0.05
## The stripes sit this far proud of the panel, so they never fight its face.
const STRIPE_LIFT: float = 0.004
## A flame card's half width at its foot and the bed's radius and height, in
## the unit sphere the fire fills.
const CARD_HALF_WIDTH: float = 0.8
const BED_RADIUS: float = 0.85
const BED_Y: float = -0.9
const BED_SEGMENTS: int = 8

const _PHI: float = 1.618034
const _ICO_FACES: Array[Vector3i] = [
	Vector3i(0, 11, 5), Vector3i(0, 5, 1), Vector3i(0, 1, 7), Vector3i(0, 7, 10), Vector3i(0, 10, 11),
	Vector3i(1, 5, 9), Vector3i(5, 11, 4), Vector3i(11, 10, 2), Vector3i(10, 7, 6), Vector3i(7, 1, 8),
	Vector3i(3, 9, 4), Vector3i(3, 4, 2), Vector3i(3, 2, 6), Vector3i(3, 6, 8), Vector3i(3, 8, 9),
	Vector3i(4, 9, 5), Vector3i(2, 4, 11), Vector3i(6, 2, 10), Vector3i(8, 6, 7), Vector3i(9, 8, 1),
]


## A heap of `look["rubble_rocks"]` rocks inside the unit sphere, heap number
## `variant`: the first rocks are the biggest, the rest fill round them.
static func rubble(look: Dictionary, variant: int) -> Dictionary:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 2564 + variant
	var st: SurfaceTool = _begin()
	var rocks: Array[AABB] = []
	var count: int = int(look["rubble_rocks"])
	var smallest: float = float(look["rubble_rock_min"])
	var biggest: float = float(look["rubble_rock_max"])
	for index: int in count:
		var share: float = 1.0 - float(index) / float(maxi(count - 1, 1))
		var size: float = lerpf(smallest, biggest, clampf(share * 0.7 + rng.randf() * 0.3, 0.0, 1.0))
		var stretch: Vector3 = Vector3(rng.randf_range(ROCK_STRETCH.x, ROCK_STRETCH.y),
			rng.randf_range(ROCK_STRETCH.x, ROCK_STRETCH.y), rng.randf_range(ROCK_STRETCH.x, ROCK_STRETCH.y))
		var reach: float = size * ROCK_STRETCH.y * ROCK_ROUGH.y
		var direction: Vector3 = Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0),
			rng.randf_range(-1.0, 1.0)).normalized()
		var centre: Vector3 = direction * rng.randf_range(0.15, 1.0) * maxf(1.0 - reach, 0.0)
		var turn: Basis = Basis.from_euler(Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU))
		rocks.append(_rock(st, rng, centre, turn, stretch * size))
	return {"mesh": st.commit(), "parts": {"rocks": rocks}}


## A door panel in its frame filling the unit box, thinnest along `thin_axis`
## (0 x, 1 y, 2 z), with `look["slab_ribs"]` ribs and `look["slab_stripes"]`
## stripes a face.
static func door(look: Dictionary, thin_axis: int) -> Dictionary:
	var st: SurfaceTool = _begin()
	var frame: float = float(look["slab_frame"])
	var inner: float = 0.5 - frame
	var parts: Dictionary = {"panel": 1, "frame": 4, "ribs": 0, "stripes": 0}
	# The frame: four bars the full thickness round the panel.
	_box(st, thin_axis, Vector3(-0.5, -0.5, -0.5), Vector3(-inner, 0.5, 0.5), PLAIN)
	_box(st, thin_axis, Vector3(inner, -0.5, -0.5), Vector3(0.5, 0.5, 0.5), PLAIN)
	_box(st, thin_axis, Vector3(-inner, inner, -0.5), Vector3(inner, 0.5, 0.5), PLAIN)
	_box(st, thin_axis, Vector3(-inner, -0.5, -0.5), Vector3(inner, -inner, 0.5), PLAIN)
	_box(st, thin_axis, Vector3(-inner, -inner, -PANEL_HALF), Vector3(inner, inner, PANEL_HALF), PLAIN)
	var ribs: int = int(look["slab_ribs"])
	for rib: int in ribs:
		var v: float = -inner + 2.0 * inner * float(rib + 1) / float(ribs + 1)
		_box(st, thin_axis, Vector3(-inner, v - RIB_HEIGHT * 0.5, -RIB_HALF),
			Vector3(inner, v + RIB_HEIGHT * 0.5, RIB_HALF), PLAIN)
		parts["ribs"] += 1
	var stripes: int = int(look["slab_stripes"])
	if stripes > 0:
		var panel: PackedVector2Array = [Vector2(-inner, -inner), Vector2(inner, -inner),
			Vector2(inner, inner), Vector2(-inner, inner)]
		var period: float = 4.0 * inner / float(stripes)
		for stripe: int in stripes:
			var low: float = -2.0 * inner + period * (float(stripe) + 0.25)
			var high: float = low + period * 0.5
			# A band between the lines u + v = low and u + v = high, wide enough to cross the panel.
			var band: PackedVector2Array = [Vector2(low + 2.0, -2.0), Vector2(high + 2.0, -2.0),
				Vector2(high - 2.0, 2.0), Vector2(low - 2.0, 2.0)]
			for piece: PackedVector2Array in Geometry2D.intersect_polygons(band, panel):
				for side: float in [-1.0, 1.0]:
					_flat(st, thin_axis, piece, side * (PANEL_HALF + STRIPE_LIFT), side)
				parts["stripes"] += 1
	return {"mesh": st.commit(), "parts": parts}


## `look["fire_cards"]` crossed flame cards standing on a glowing bed, filling
## a sphere of radius `reach` (1 for a fire sphere, 0.5 for the unit box).
static func flame(look: Dictionary, reach: float) -> Dictionary:
	var st: SurfaceTool = _begin()
	var cards: int = int(look["fire_cards"])
	for card: int in cards:
		var angle: float = PI * float(card) / float(cards)
		var across: Vector3 = Vector3(cos(angle), 0.0, sin(angle)) * CARD_HALF_WIDTH * reach
		var foot: Vector3 = Vector3(0.0, -reach, 0.0)
		var top: Vector3 = Vector3(0.0, reach, 0.0)
		var normal: Vector3 = across.cross(Vector3.UP).normalized()
		var corners: Array[Vector3] = [foot - across, foot + across, top + across, top - across]
		var uvs: Array[Vector2] = [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
		for triangle: Array in [[0, 2, 1], [0, 3, 2]]:
			for corner: int in triangle:
				_vertex(st, corners[corner], normal, uvs[corner], PLAIN)
	# The bed: a disc whose middle glows full and whose rim fades out (UV.x 0.5 to 0).
	var middle: Vector3 = Vector3(0.0, BED_Y * reach, 0.0)
	for segment: int in BED_SEGMENTS:
		var a: float = TAU * float(segment) / float(BED_SEGMENTS)
		var b: float = TAU * float(segment + 1) / float(BED_SEGMENTS)
		var rim_a: Vector3 = middle + Vector3(cos(a), 0.0, sin(a)) * BED_RADIUS * reach
		var rim_b: Vector3 = middle + Vector3(cos(b), 0.0, sin(b)) * BED_RADIUS * reach
		_vertex(st, middle, Vector3.UP, Vector2(0.5, 0.0), PLAIN)
		_vertex(st, rim_b, Vector3.UP, Vector2(0.0, 0.0), PLAIN)
		_vertex(st, rim_a, Vector3.UP, Vector2(0.0, 0.0), PLAIN)
	return {"mesh": st.commit(), "parts": {"cards": cards, "bed": 1}}


## A seed from where an entry is, so the same entry always gets the same heap
## and turn; positions are rounded to a centimetre first.
static func seed_of(position_m: Vector3) -> int:
	var at: Vector3i = Vector3i(roundi(position_m.x * 100.0), roundi(position_m.y * 100.0),
		roundi(position_m.z * 100.0))
	var mixed: int = (at.x * 73856093) ^ (at.y * 19349663) ^ (at.z * 83492791)
	# Stir the bits, so neighbouring places differ in the low bits a heap is picked by.
	mixed = ((mixed ^ (mixed >> 16)) * 0x45d9f3b) & 0x7fffffff
	return (mixed ^ (mixed >> 16)) & 0x7fffffff


static func _begin() -> SurfaceTool:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


static func _vertex(st: SurfaceTool, at: Vector3, normal: Vector3, uv: Vector2, color: Color) -> void:
	st.set_color(color)
	st.set_normal(normal)
	st.set_uv(uv)
	st.add_vertex(at)


## One flat-shaded triangle facing `outward`. Godot draws a face whose corners
## run clockwise as seen from the front, so the corners are put in that order.
static func _triangle(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, outward: Vector3, color: Color) -> void:
	var normal: Vector3 = (b - a).cross(c - a)
	if normal.dot(outward) < 0.0:
		var swap: Vector3 = b
		b = c
		c = swap
		normal = -normal
	normal = normal.normalized()
	# a, b, c run anticlockwise seen from the front; a, c, b clockwise.
	for corner: Vector3 in [a, c, b]:
		_vertex(st, corner, normal, Vector2(corner.x, corner.y), color)


## A rough rock: an icosahedron with each corner moved in or out, stretched by
## `size`, turned by `turn` and set at `centre`. Returns its box.
static func _rock(st: SurfaceTool, rng: RandomNumberGenerator, centre: Vector3, turn: Basis, size: Vector3) -> AABB:
	var corners: Array[Vector3] = []
	for base: Vector3 in [Vector3(-1, _PHI, 0), Vector3(1, _PHI, 0), Vector3(-1, -_PHI, 0), Vector3(1, -_PHI, 0),
			Vector3(0, -1, _PHI), Vector3(0, 1, _PHI), Vector3(0, -1, -_PHI), Vector3(0, 1, -_PHI),
			Vector3(_PHI, 0, -1), Vector3(_PHI, 0, 1), Vector3(-_PHI, 0, -1), Vector3(-_PHI, 0, 1)]:
		var rough: Vector3 = base.normalized() * rng.randf_range(ROCK_ROUGH.x, ROCK_ROUGH.y)
		corners.append(centre + turn * (rough * size))
	var box: AABB = AABB(corners[0], Vector3.ZERO)
	for corner: Vector3 in corners:
		box = box.expand(corner)
	for face: Vector3i in _ICO_FACES:
		var a: Vector3 = corners[face.x]
		var b: Vector3 = corners[face.y]
		var c: Vector3 = corners[face.z]
		_triangle(st, a, b, c, (a + b + c) / 3.0 - centre, PLAIN)
	return box


## `local` in the door's own frame (u, v across the panel, w through it) put
## into the unit box with the door's thin side along `thin_axis`. Each swap is
## a turn of the axes, never a mirror, so faces keep their side.
static func _place(local: Vector3, thin_axis: int) -> Vector3:
	match thin_axis:
		0:
			return Vector3(local.z, local.x, local.y)
		1:
			return Vector3(local.y, local.z, local.x)
	return local


## An axis-aligned box from `low` to `high` in the door's own frame.
static func _box(st: SurfaceTool, thin_axis: int, low: Vector3, high: Vector3, color: Color) -> void:
	var middle: Vector3 = (low + high) * 0.5
	for axis: int in 3:
		for side: float in [-1.0, 1.0]:
			var outward: Vector3 = Vector3.ZERO
			outward[axis] = side
			var a_axis: int = (axis + 1) % 3
			var b_axis: int = (axis + 2) % 3
			var quad: Array[Vector3] = []
			for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
				var point: Vector3 = middle
				point[axis] = high[axis] if side > 0.0 else low[axis]
				point[a_axis] = high[a_axis] if corner.x > 0.0 else low[a_axis]
				point[b_axis] = high[b_axis] if corner.y > 0.0 else low[b_axis]
				quad.append(_place(point, thin_axis))
			var facing: Vector3 = _place(outward, thin_axis)
			_triangle(st, quad[0], quad[1], quad[2], facing, color)
			_triangle(st, quad[0], quad[2], quad[3], facing, color)


## A flat polygon `outline` (u, v) at depth `w`, facing `side` along w, in the stripe colour.
static func _flat(st: SurfaceTool, thin_axis: int, outline: PackedVector2Array, w: float, side: float) -> void:
	var facing: Vector3 = _place(Vector3(0.0, 0.0, side), thin_axis)
	var order: PackedInt32Array = Geometry2D.triangulate_polygon(outline)
	for start: int in range(0, order.size(), 3):
		var corners: Array[Vector3] = []
		for offset: int in 3:
			var point: Vector2 = outline[order[start + offset]]
			corners.append(_place(Vector3(point.x, point.y, w), thin_axis))
		_triangle(st, corners[0], corners[1], corners[2], facing, STRIPE)
