class_name HubFittingFill
extends RefCounted

## Where the Fitting Bay's ship goes when it fills its screen (#1555, CRW-2,
## GFX-2): the arithmetic only, so a unit test can hold it to the look file
## without drawing anything. The hub file's outline and slot places stay as
## they are (`HubFitLayout`); the picture is that drawing scaled to the face
## inside the look file's margins, each direction on its own up to
## `max_stretch`, with the slot icons kept round and drawn at `slot_icon_m`.
## Pointing still works in the ship's own metres (`HubFittingView.point_on_ship`),
## since the ship node carries the scale.

## Caption places tried this far apart, and what covering a slot or standing
## nearer another slot costs against a metre of distance from its own.
const CAPTION_STEP_M: float = 0.006
const OVER_A_SLOT: float = 10.0
const BY_ANOTHER: float = 1.0
const OVER_ITSELF: float = 1000.0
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
	var scale: Vector2 = Vector2(box.size.x / maxf(bounds.size.x, 0.0001), box.size.y / maxf(bounds.size.y, 0.0001))
	var most: float = look["max_stretch"]
	scale = Vector2(minf(scale.x, scale.y * most), minf(scale.y, scale.x * most))
	var origin: Vector2 = box.get_center() - bounds.get_center() * scale
	var icon: float = look["slot_icon_m"]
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


## Where a caption `size` metres across goes for the selected slot of
## `planned`: {"middle": its middle on the face, "covered": how many other
## slots it lies over}. It stays on the box and never on the selected slot's
## ring, lies over as few other slots as it can, stands nearer its own slot
## than any other when such a place is free, and of those takes the nearest. The slots stand close, so places are tried
## `CAPTION_STEP_M` apart across the whole box.
static func caption_place(planned: Dictionary, size: Vector2, look: Dictionary) -> Dictionary:
	var slots: Dictionary[String, Vector2] = planned["slots"]
	var at: Vector2 = slots[planned["selected"]]
	var icon: float = planned["icon_m"]
	var ring: Rect2 = around(at, icon * HubFittingView.SELECTED_RING).grow(float(look["caption_gap_m"]))
	var others: Array[Rect2] = []
	for other: String in slots:
		if other != planned["selected"]:
			others.append(around(slots[other], icon))
	var box: Rect2 = planned["box"]
	var low: Vector2 = box.position + size * 0.5
	var room: Vector2 = (box.size - size).max(Vector2.ZERO)
	var best: Vector2 = box.get_center()
	var best_cost: float = INF
	var covered: int = 0
	for column: int in int(room.x / CAPTION_STEP_M) + 2:
		for line: int in int(room.y / CAPTION_STEP_M) + 2:
			var middle: Vector2 = low + Vector2(minf(column * CAPTION_STEP_M, room.x), minf(line * CAPTION_STEP_M, room.y))
			var plate: Rect2 = Rect2(middle - size * 0.5, size)
			var over: int = 0
			for other: Rect2 in others:
				if plate.intersects(other):
					over += 1
			var away: float = at.distance_to(at.clamp(plate.position, plate.end))
			var cost: float = away + over * OVER_A_SLOT + (OVER_ITSELF if plate.intersects(ring) else 0.0)
			for other: Rect2 in others:
				var middle_of: Vector2 = other.get_center()
				if middle_of.distance_to(middle_of.clamp(plate.position, plate.end)) < away:
					cost += BY_ANOTHER  # It would read as that slot's caption.
					break
			if cost < best_cost:
				best = middle
				best_cost = cost
				covered = over
	return {"middle": best, "covered": covered}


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
