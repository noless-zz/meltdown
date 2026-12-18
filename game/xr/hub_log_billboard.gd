class_name HubLogBillboard
extends Node3D

## The Logbook as one big static billboard on the base's wall (#1773, part 6
## of #1757; CRW-2, ARC-4; the owner: "Same log can be a static big billboard
## on wall with all info"). It hangs on the room's `log_billboard` prop, on the
## face towards the room, sized to that face or to its look's own larger face
## on a backing (#2589, so its letters read from the seat and every place
## preset 1 reaches, `HubLogBillboardReading`): the title on top, every counter
## as a gauge (`HubLogFigure`: icon, number, caption, and a part's bar) with a
## part's words ("2 of 8 runs") on its caption's line, and while every counter
## is 0 the empty logbook's note underneath. Nothing on it is selected,
## scrolled or pressed; it shows whatever station is in use.
##
## It draws the hub text's `log_board()` data (`HubLogFigures.billboard`),
## writes no simulation state (MP-2) and reads no comfort setting (ARC-3).

const NODE_NAME: String = "LogBillboard"
const PROP: String = "log_billboard"
const FACE: String = "Face"
const TITLE: String = "Title"
const NOTE: String = "Note"
const PART: String = "Part"
const GAUGE_PREFIX: String = "Gauge_"
const BACKING: String = "Backing"

## The face's width and height, metres: the prop's face towards the room, or the look's own.
var face_m: Vector2 = Vector2.ZERO
## The `log_board()` data drawn now; {} before the first.
var shown: Dictionary = {}

var _look: Dictionary
var _screen: Dictionary
var _icons: HubIcons
var _layers: int
var _face: Node3D


## The billboard hung on `room`'s `log_billboard` prop, or null when the room
## has none. `screen` is the stations' look (`HubScreenLook`): its colours,
## with the board's own `pixel_size`.
static func on(room: HubRoom, icons: HubIcons, screen: Dictionary,
		look: Dictionary = HubLogBillboardLook.load_file()) -> HubLogBillboard:
	if room == null or not room.is_built() or icons == null:
		return null
	var prop: Node3D = room.get_node_or_null("Prop_%s" % PROP) as Node3D
	var size: Vector3 = Vector3.ZERO
	for each: Dictionary in room.spec.props:
		if each["id"] == PROP:
			size = each["size"]
	if prop == null or size == Vector3.ZERO:
		return null
	var made: HubLogBillboard = HubLogBillboard.new(icons, screen, look, HubRoom.LAYER_BIT)
	made.place(size, prop.transform)
	prop.add_child(made)
	return made


## Draws hub text `hub`'s `log_board()` on `board`; nothing when either is missing.
static func draw_from(board: HubLogBillboard, hub: Object) -> void:
	if board != null and hub != null and hub.has_method("log_board"):
		board.show_board(hub.call("log_board"))


func _init(icons: HubIcons, screen: Dictionary, look: Dictionary, layers: int) -> void:
	name = NODE_NAME
	_icons = icons
	_look = look
	_layers = layers
	_screen = screen.duplicate()
	_screen["pixel_size"] = look["pixel_size"]
	_face = Node3D.new()
	_face.name = FACE
	add_child(_face)


## Stands on the face of a box of `size` (the prop's, placed at `prop_at` in
## the room) that faces the seat: its thinnest side, the one towards the room.
## The face's +z points out of the board, +x along it and +y up.
func place(size: Vector3, prop_at: Transform3D) -> void:
	var thin: int = 0 if size.x <= size.z else 2
	var normal: Vector3 = Vector3.RIGHT if thin == 0 else Vector3.BACK
	if (prop_at.basis * normal).dot(-prop_at.origin) < 0.0:
		normal = -normal
	face_m = Vector2(size.z if thin == 0 else size.x, size.y)
	transform = Transform3D(Basis.looking_at(-normal, Vector3.UP),
		normal * (size[thin] * 0.5 + float(_look["lift_m"])))
	var own: Vector2 = Vector2(float(_look.get("face_width_m", 0.0)), float(_look.get("face_height_m", 0.0)))
	if own.x <= 0.0 or own.y <= 0.0:
		return
	# A face larger than the prop's stands on its own backing, in the screens' colour, from the prop's face to
	# just behind its own (#2589), so what runs along the wall there passes inside the backing.
	face_m = own
	var out: float = _look.get("face_out_m", 0.0)
	_face.position = Vector3(float(_look.get("face_along_m", 0.0)), float(_look.get("face_up_m", 0.0)), out)
	var lift: float = _look["lift_m"]
	var depth: float = out + lift * 0.8
	var backing: MeshInstance3D = HubFlat.box(Vector3(_face.position.x, _face.position.y, -lift + depth * 0.5),
		Vector3(own.x, own.y, depth), _screen["screen_color"], _layers, BACKING)
	add_child(backing)


## Draws `board` (`HubLogFigures.billboard`'s data); the same data again draws nothing new.
func show_board(board: Dictionary) -> void:
	if board == shown:
		return
	shown = board.duplicate(true)
	for child: Node in _face.get_children():
		_face.remove_child(child)
		child.free()
	var margin: float = _look["margin_m"]
	var gap: float = _look["gap_m"]
	var left: float = -face_m.x * 0.5 + margin
	var top: float = face_m.y * 0.5 - margin
	var title_line: float = HubCardWords.line_m(_screen, int(_look["title_font_size"]))
	var note_line: float = HubCardWords.line_m(_screen, int(_look["note_font_size"]))
	var title: Label3D = HubCardWords.label(TITLE, _screen["title_color"], false, _screen, int(_look["title_font_size"]), _layers)
	_face.add_child(title)
	HubCardWords.put(title, str(board.get("title", "")), left, top - title_line * 0.5, _screen)
	var bottom: float = -face_m.y * 0.5 + margin + note_line + gap
	_gauges(board.get("items", []), Rect2(left, bottom, face_m.x - margin * 2.0, top - title_line - gap - bottom))
	if str(board.get("note", "")) != "":
		var note: Label3D = HubCardWords.label(NOTE, _screen["text_color"], false, _screen, int(_look["note_font_size"]), _layers)
		_face.add_child(note)
		HubCardWords.put(note, str(board["note"]), left, -face_m.y * 0.5 + margin + note_line * 0.5, _screen)
	for label: Node in _face.find_children("*", "Label3D", true, false):
		label.set_meta(HubScreenMeasure.OWN_SPOT, true)  # Read from the Logbook's spot (`problem`), not the seat.


## The gauges drawn now, in the data's order.
func gauges() -> Array[Node3D]:
	var out: Array[Node3D] = []
	for child: Node in _face.get_children():
		if child.name.begins_with(GAUGE_PREFIX):
			out.append(child as Node3D)
	return out


## Every visible label on the board with how it reads from `eye` (room space):
## {"text", "cap_m", "distance_m", "deg", "px"}, measured as #1359's screens are.
func label_sizes(room: HubRoom, eye: Vector3) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for child: Node in _face.find_children("*", "Label3D", true, false):
		var label: Label3D = child as Label3D
		if not label.visible or label.text.strip_edges() == "":
			continue
		var cap: float = HubScreenMeasure.cap_height_m(label.font_size, label.pixel_size, _screen["cap_height_ratio"])
		var distance: float = (HubScreenMeasure.in_space_of(label, room).origin - eye).length()
		found.append({"text": label.text, "cap_m": cap, "distance_m": distance,
			"deg": HubScreenMeasure.angle_deg(cap, distance),
			"px": HubScreenMeasure.pixels(cap, distance, _screen["vertical_fov_deg"], _screen["eye_height_px"])})
	return found


## What is wrong with the board read from `eye` (room space), or "": a label
## under #1359's `min_text_deg` or `min_text_px` (`hub_screen.json`), a gauge
## or label past the face, or a number or caption taller than its icon.
func problem(room: HubRoom, eye: Vector3) -> String:
	for size: Dictionary in label_sizes(room, eye):
		if float(size["deg"]) < float(_screen["min_text_deg"]) or float(size["px"]) < float(_screen["min_text_px"]):
			return "\"%s\" reads %.2f° and %.1f px from %s; #1359 asks %.2f° and %d px" % [size["text"], size["deg"],
				size["px"], eye, _screen["min_text_deg"], int(_screen["min_text_px"])]
	var inside: Rect2 = Rect2(-face_m * 0.5, face_m).grow(0.0001)
	for child: Node in _face.find_children("*", "Label3D", true, false):
		var label: Label3D = child as Label3D
		var at: Vector3 = HubScreenMeasure.in_space_of(label, _face).origin
		var half: Vector2 = Vector2(HubCardWords.width(label.text, _screen, label.font_size),
			HubCardWords.line_m(_screen, label.font_size)) * 0.5
		if label.visible and not inside.encloses(Rect2(Vector2(at.x, at.y) - half, half * 2.0)):
			return "\"%s\" runs past the board's %.2f by %.2f m face" % [label.text, face_m.x, face_m.y]
	for gauge: Node3D in gauges():
		var wrong: String = HubLogFigure.problem(gauge, _screen)
		if wrong != "":
			return wrong
		var part: Label3D = gauge.get_node_or_null(PART) as Label3D
		if part != null and part.position.x + HubCardWords.width(part.text, _screen, part.font_size) * 0.5 \
				> HubLogFigure.plate_size(gauge).x * 0.5 + 0.0001:
			return "\"%s\" runs past its gauge's plate on %s" % [part.text, gauge.name]
	return ""


func _gauges(items: Array, box: Rect2) -> void:
	if items.is_empty():
		return
	var gap: float = _look["gap_m"]
	var columns: int = clampi(int(_look["columns"]), 1, items.size())
	var lines: int = ceili(float(items.size()) / float(columns))
	var height: float = box.size.y / float(lines)
	var icon_m: float = (height - gap * 3.0) * float(_look["icon_share"])
	for line: int in lines:
		var first: int = line * columns
		var across: int = mini(columns, items.size() - first)  # A short last line shares its width.
		var widths: Array[float] = line_widths(items.slice(first, first + across), box.size.x, icon_m)
		var x: float = box.position.x
		for k: int in across:
			var i: int = first + k
			var width: float = widths[k]
			var item: Dictionary = (items[i] as Dictionary).duplicate()
			item["tile_m"] = Vector2(width, height)
			item["gap_m"] = gap
			item["icon_m"] = minf(icon_m, width * 0.4)
			item["figure_font_size"] = int(_look["figure_font_size"])
			item["caption_font_size"] = int(_look["caption_font_size"])
			item["bar_m"] = _look["bar_height_m"]
			var spot: Node3D = Node3D.new()
			spot.name = "%s%d" % [GAUGE_PREFIX, i]
			spot.position = Vector3(x + width * 0.5, box.end.y - height * (float(line) + 0.5), 0.0)
			x += width
			_face.add_child(spot)
			HubLogFigure.fill(spot, item, _icons, _screen, _layers)
			if str(item.get("part", "")) != "":
				_part(spot, item)


## The widths of one line's gauges `items` sharing `width`: each gets what its
## icon and words need, and the rest is shared out evenly, so a gauge carrying
## a part's words ("2 of 8 runs") takes room its plain neighbour does not use
## (#2589: the letters grew to read from the seat and the places). When the
## line cannot hold what they need, they share it evenly and `problem` names
## the words that run past.
func line_widths(items: Array, width: float, icon_m: float) -> Array[float]:
	var needs: Array[float] = []
	var total: float = 0.0
	for item: Dictionary in items:
		needs.append(gauge_need(item, icon_m))
		total += needs[-1]
	var out: Array[float] = []
	for need: float in needs:
		out.append(need + (width - total) / float(items.size()) if total <= width else width / float(items.size()))
	return out


## The width gauge `item` needs at this look: its plate's gaps, its icon and
## the wider of its number (with the least bar, when it has one) and its
## caption (with its part's words).
func gauge_need(item: Dictionary, icon_m: float) -> float:
	var gap: float = _look["gap_m"]
	var figure: float = HubCardWords.width(str(item.get("figure", "")), _screen, int(_look["figure_font_size"]))
	if float(item.get("fill", -1.0)) >= 0.0:
		figure += gap * 3.0 + HubLogFigure.LEAST_BAR_M  # The bar starts two gaps on and ends one short of the edge.
	var caption: float = HubCardWords.width(str(item.get("caption", "")), _screen, int(_look["caption_font_size"]))
	if str(item.get("part", "")) != "":
		caption += gap * 2.0 + HubCardWords.width(str(item["part"]), _screen, int(_look["part_font_size"]))
	return gap * 4.0 + icon_m + maxf(figure, caption)


## A part's words on its caption's line, after the caption.
func _part(spot: Node3D, item: Dictionary) -> void:
	var caption: Label3D = spot.get_node(HubLogFigure.CAPTION) as Label3D
	var gap: float = item["gap_m"]
	var after: float = caption.position.x + HubCardWords.width(caption.text, _screen, caption.font_size) * 0.5 + gap * 2.0
	var part: Label3D = HubCardWords.label(PART, _screen["text_color"], false, _screen, int(_look["part_font_size"]), _layers)
	spot.add_child(part)
	HubCardWords.put(part, str(item["part"]), after, caption.position.y, _screen)
