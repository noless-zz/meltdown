class_name ConsoleBoxes
extends RefCounted

## Where each drawn part of a console sits, seen from the eye, and whether any
## two share space (#1684, GFX-2, CMF-8). The owner saw text overlap on the
## `open` cockpit's console; this measures every plate, bezel, bar, icon, caption
## and number as a yaw/pitch box in degrees, so a test can hold all four
## cockpits apart at their longest values.
##
## Text boxes come from the label's font at the size it is drawn, the full
## line height tall and centred on the label as `Label3D` centres it, so a
## short text on the day cannot hide a long one. Reads the console's nodes
## only and changes nothing (ARC-3).

## Part kinds. A plate or bezel is the ground its own parts sit on, so only
## those may overlap something, and only parts of their own read-out.
const PLATE: String = "plate"
const BAR: String = "bar"
const CAPTION: String = "caption"
const VALUE: String = "value"
const ICON: String = "icon"
## Boxes nearer than this, degrees, still count as apart: a shared edge is not
## shared space.
const TOUCH_DEG: float = 0.01
## Steps taken along each edge of a box (`_rect_of`).
const EDGE_POINTS: int = 8


## Every drawn part of `gauges` and `readouts` (either may be null) as
## {"owner": id, "part": kind, "rect": Rect2 in degrees}. A hidden read-out
## (the countdown with no meltdown) is left out.
static func boxes(gauges: ConsoleGauges, readouts: ConsoleReadouts) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	if gauges != null:
		for index: int in gauges.instruments.size():
			var instrument: CockpitInstrument = gauges.instruments[index]
			var at: Transform3D = gauges.place(index)
			found.append(_box(instrument.id, PLATE, _rect_of(at, instrument.size_m, Vector2.ZERO)))
			var shape: Rect2 = ConsoleGauges.shape_area(instrument)
			found.append(_box(instrument.id, BAR, _rect_of(at, shape.size, shape.get_center())))
			var icon: Rect2 = gauges.icon_area(index)
			found.append(_box(instrument.id, ICON, _rect_of(at, icon.size, icon.position)))
			var label: Label3D = gauges.get_node_or_null("Label_%s" % instrument.id) as Label3D
			if label != null:
				found.append(_box(instrument.id, CAPTION, text_rect(label)))
	if readouts != null:
		for index: int in readouts.readouts.size():
			if not readouts.is_drawn(index):
				continue
			var readout: CockpitReadout = readouts.readouts[index]
			found.append(_box(readout.id, PLATE, _rect_of(readouts.place(index), readout.size_m, Vector2.ZERO)))
			var caption: Label3D = readouts.caption_label(index)
			if caption.text != "":
				found.append(_box(readout.id, CAPTION, text_rect(caption)))
			var face: ConsoleFaceView = readouts.face_view(index)
			for box: Rect2 in face.icon_boxes():
				found.append(_box(readout.id, ICON, _rect_of(face.transform, box.size, box.position)))
			for label: Label3D in face.count_labels():
				found.append(_box(readout.id, VALUE, text_rect_at(label, face.transform * label.transform)))
	return found


## The first two of `found` that share space, as "<owner> <part> and <owner>
## <part> overlap", or a text or bar outside its own plate; "" when none. A
## plate may hold its own read-out's parts; everything else keeps apart.
static func overlap_problem(found: Array[Dictionary]) -> String:
	var spilled: String = spill_problem(found)
	if spilled != "":
		return spilled
	for i: int in found.size():
		var a: Dictionary = found[i]
		for j: int in range(i + 1, found.size()):
			var b: Dictionary = found[j]
			if a["owner"] == b["owner"] and (a["part"] == PLATE or b["part"] == PLATE):
				continue
			if _shared(a["rect"], b["rect"]):
				return "%s %s and %s %s overlap" % [a["owner"], a["part"], b["owner"], b["part"]]
	return ""


## Only whether every caption, value and bar stays inside its own plate:
## "<owner> <part> reaches outside its plate", or "". `overlap_problem` adds
## plates against plates and a caption against its own value, which depend on
## the plates' sizes and places in the cockpit files (#1689).
static func spill_problem(found: Array[Dictionary]) -> String:
	for box: Dictionary in found:
		if box["part"] == PLATE:
			continue
		var plate: Variant = _plate_of(found, box["owner"])
		if plate != null and not _inside(box["rect"], plate):
			return "%s %s reaches outside its plate" % [box["owner"], box["part"]]
	return ""


## The box of `owner`'s `part` in `found`, or an empty one.
static func rect_of(found: Array[Dictionary], owner: String, part: String) -> Rect2:
	for box: Dictionary in found:
		if box["owner"] == owner and box["part"] == part:
			return box["rect"]
	return Rect2()


## Whether two boxes share space; touching edges do not.
static func shared(a: Rect2, b: Rect2) -> bool:
	return _shared(a, b)


## The yaw/pitch box, degrees, of a plate `size_m` wide and high facing the
## eye from `yaw_deg`, `pitch_deg` and `distance_m`, as the console places
## its plates. Below eye level a degree of yaw spans less of the view, so the
## box is wider in yaw than `size_m` at eye level would be (#1689).
static func plate_rect(yaw_deg: float, pitch_deg: float, distance_m: float, size_m: Vector2) -> Rect2:
	var at: Transform3D = Transform3D(CockpitGeometry.facing_basis(yaw_deg, pitch_deg),
		CockpitGeometry.direction(yaw_deg, pitch_deg) * distance_m)
	return _rect_of(at, size_m, Vector2.ZERO)


## The yaw/pitch box, degrees, `label`'s text takes seen from the eye.
static func text_rect(label: Label3D) -> Rect2:
	return text_rect_at(label, label.transform)


## As `text_rect`, for `label` placed at `at` in the console's space (a label
## inside a read-out's face, #1686).
static func text_rect_at(label: Label3D, at: Transform3D) -> Rect2:
	var font: Font = label.font if label.font != null else ThemeDB.fallback_font
	var size: Vector2 = Vector2(
		font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.font_size).x,
		font.get_height(label.font_size)) * label.pixel_size
	return _rect_of(at, size, Vector2.ZERO)


## The yaw/pitch box of a flat rectangle `size` wide and high, `offset` from
## `at`. A straight edge seen from the eye bends in yaw and pitch (the middle
## of a low plate's bottom edge sits lower than its corners), so points along
## every edge are taken, not just the corners.
static func _rect_of(at: Transform3D, size: Vector2, offset: Vector2) -> Rect2:
	var rect: Rect2 = Rect2()
	var first: bool = true
	for step: int in EDGE_POINTS + 1:
		var along: float = float(step) / float(EDGE_POINTS) - 0.5
		for edge: Vector2 in [Vector2(along, -0.5), Vector2(along, 0.5), Vector2(-0.5, along), Vector2(0.5, along)]:
			var seen: Vector2 = CockpitGeometry.yaw_pitch(at * Vector3(offset.x + size.x * edge.x,
				offset.y + size.y * edge.y, 0.0))
			rect = Rect2(seen, Vector2.ZERO) if first else rect.expand(seen)
			first = false
	return rect


static func _box(owner: String, part: String, rect: Rect2) -> Dictionary:
	return {"owner": owner, "part": part, "rect": rect}


static func _plate_of(found: Array[Dictionary], owner: String) -> Variant:
	for box: Dictionary in found:
		if box["owner"] == owner and box["part"] == PLATE:
			return box["rect"]
	return null


static func _shared(a: Rect2, b: Rect2) -> bool:
	return a.grow(-TOUCH_DEG).intersects(b.grow(-TOUCH_DEG))


static func _inside(inner: Rect2, outer: Rect2) -> bool:
	return outer.grow(TOUCH_DEG).encloses(inner)
