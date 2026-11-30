class_name HubFittingFill
extends RefCounted

## Where the Fitting Bay's ship goes when it fills its screen (#1555, CRW-2,
## GFX-2; since #1649 the station template's picture side, which callers pass
## as the face): the arithmetic only, so a unit test can hold it to the look file
## without drawing anything. The hub file's outline and slot places stay as
## they are (`HubFitLayout`); the picture is that drawing scaled to the face
## inside the look file's margins, each direction on its own up to
## `max_stretch`, with the slot icons kept round and drawn at `slot_icon_m`.
## Pointing still works in the ship's own metres (`HubFittingView.point_on_ship`),
## since the ship node carries the scale.

## The painted share is counted on a grid this fine: fine enough that a 36 mm
## icon spans about 18 cells. A count is tens of milliseconds in GDScript, far
## past a 90 Hz frame (PRF-2), so `plan` never counts; `share_of` does, only
## where the share is read (the tests and the `fitting_look` check).
const SHARE_STEP_M: float = 0.002

## How many times `painted_share` has counted, so a test can show a redraw does not.
static var counts: int = 0

## Everything `HubFittingPicture` needs to place the drawing `drawing`
## (`HubFitBay.drawing`) on a face of `face` metres with look `look`:
## {"scale": the ship node's, "origin": its place on the face, "icon_m",
## "slots": slot name to its place on the face, "selected": the selected
## slot's name or "", "box": the face inside the margins, "picture": the
## rectangle round hull, icons and ring, "hull", "discs" and "face": what
## `share_of` counts the painted part from, "hull_share": the hull shape's own
## part of the face}. It counts no cells, so it is cheap enough for every redraw.
static func plan(drawing: Dictionary, face: Vector2, look: Dictionary) -> Dictionary:
	var outline: Array = drawing["outline"]
	var bounds: Rect2 = Rect2(outline[0], Vector2.ZERO)
	for point: Vector2 in outline:
		bounds = bounds.expand(point)
	var side: float = look["side_margin_m"]
	var low: float = -face.y * 0.5 + float(look["bottom_margin_m"])
	var box: Rect2 = Rect2(-face.x * 0.5 + side, low, face.x - side * 2.0, face.y * 0.5 - float(look["top_margin_m"]) - low)
	var icon: float = look["slot_icon_m"]
	# A slot's icon keeps its size whatever the ship's scale, so one near the
	# hull's edge reaches past it; the hull is drawn in a box shrunk by as much,
	# with room for the selected ring at every slot so the ship never moves as
	# the selection does (#1649: the picture side is narrower than the face).
	var drawn_in: Rect2 = box
	for pass_number: int in 2:
		var tried: Vector2 = _scale_into(bounds, drawn_in, look["max_stretch"])
		var at_origin: Vector2 = drawn_in.get_center() - bounds.get_center() * tried
		var reach: Rect2 = Rect2(at_origin + bounds.position * tried, bounds.size * tried)
		for slot: Dictionary in drawing["slots"]:
			reach = reach.merge(around(at_origin + (slot["at"] as Vector2) * tried, icon * HubFittingView.SELECTED_RING))
		var left: float = maxf(0.0, box.position.x - reach.position.x)
		var right: float = maxf(0.0, reach.end.x - box.end.x)
		var under: float = maxf(0.0, box.position.y - reach.position.y)
		var over: float = maxf(0.0, reach.end.y - box.end.y)
		drawn_in = Rect2(drawn_in.position + Vector2(left, under),
			(drawn_in.size - Vector2(left + right, under + over)).max(Vector2.ONE * 0.001))
	var scale: Vector2 = _scale_into(bounds, drawn_in, look["max_stretch"])
	var origin: Vector2 = drawn_in.get_center() - bounds.get_center() * scale
	var picture: Rect2 = Rect2(origin + bounds.position * scale, bounds.size * scale)
	var slots: Dictionary[String, Vector2] = {}
	var selected: String = ""
	for slot: Dictionary in drawing["slots"]:
		var at: Vector2 = origin + (slot["at"] as Vector2) * scale
		slots[slot["slot"]] = at
		if slot["selected"]:
			selected = slot["slot"]
		picture = picture.merge(around(at, icon * (HubFittingView.SELECTED_RING if slot["selected"] else 1.0)))
	var whole: Rect2 = Rect2(-face * 0.5, face)
	var hull: PackedVector2Array = PackedVector2Array()
	for point: Vector2 in outline:
		hull.append(origin + point * scale)
	var discs: Array[Vector3] = []
	for slot: String in slots:
		discs.append(Vector3(slots[slot].x, slots[slot].y, icon * (HubFittingView.SELECTED_RING if slot == selected else 1.0) * 0.5))
	return {"scale": scale, "origin": origin, "icon_m": icon, "slots": slots, "selected": selected, "box": box,
		"picture": picture, "hull": hull, "discs": discs, "face": face,
		"hull_share": area(outline) * scale.x * scale.y / whole.get_area()}


## The scale that fits `bounds` into `box`, each direction on its own but
## never stretched more than `most` times the other.
static func _scale_into(bounds: Rect2, box: Rect2, most: float) -> Vector2:
	var scale: Vector2 = Vector2(box.size.x / maxf(bounds.size.x, 0.0001), box.size.y / maxf(bounds.size.y, 0.0001))
	return Vector2(minf(scale.x, scale.y * most), minf(scale.y, scale.x * most))


## The part of the face `planned` (`plan`'s) actually paints with hull, icons
## and ring (`painted_share`; the rectangle round a thin or diagonal ship would
## claim far more). Counts cells: call it where the share is read, not per redraw.
static func share_of(planned: Dictionary) -> float:
	var discs: Array[Vector3] = []
	discs.assign(planned["discs"])
	return painted_share(planned["hull"], discs, planned["face"])


## The part of a face of `face` metres (centred on the origin) painted by the
## polygon `hull` or any of `discs` (x, y the middle, z the radius), each spot
## counted once however many shapes lie over it. Counted at the middles of
## `SHARE_STEP_M` cells, so the answer is the same for the same drawing.
static func painted_share(hull: PackedVector2Array, discs: Array[Vector3], face: Vector2) -> float:
	var columns: int = maxi(1, roundi(face.x / SHARE_STEP_M))
	var lines: int = maxi(1, roundi(face.y / SHARE_STEP_M))
	var cell: Vector2 = Vector2(face.x / columns, face.y / lines)
	var reach: Rect2 = Rect2(hull[0], Vector2.ZERO) if not hull.is_empty() else Rect2()
	for point: Vector2 in hull:
		reach = reach.expand(point)
	counts += 1
	var painted: int = 0
	for line: int in lines:
		for column: int in columns:
			var spot: Vector2 = -face * 0.5 + Vector2(column + 0.5, line + 0.5) * cell
			if _in_a_disc(spot, discs) or (reach.has_point(spot) and Geometry2D.is_point_in_polygon(spot, hull)):
				painted += 1
	return float(painted) / float(columns * lines)


static func _in_a_disc(spot: Vector2, discs: Array[Vector3]) -> bool:
	for disc: Vector3 in discs:
		if spot.distance_squared_to(Vector2(disc.x, disc.y)) <= disc.z * disc.z:
			return true
	return false


## The square `across` metres wide round `at`.
static func around(at: Vector2, across: float) -> Rect2:
	return Rect2(at - Vector2.ONE * across * 0.5, Vector2.ONE * across)


## The area inside `outline` (the shoelace sum), whichever way it winds.
static func area(outline: Array) -> float:
	var twice: float = 0.0
	for i: int in outline.size():
		var a: Vector2 = outline[i]
		var b: Vector2 = outline[(i + 1) % outline.size()]
		twice += a.x * b.y - b.x * a.y
	return absf(twice) * 0.5
