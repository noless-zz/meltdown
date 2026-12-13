class_name ConsoleFaceView
extends Node3D

## Draws one read-out's `ConsoleFace` on its plate (#1686, GFX-2, CMB-1,
## SLV-1): a row of icons, each with its number beside it, centred on the
## plate above the caption. Icons are the home base's (`HubIcon`), flat
## unshaded primitives; numbers are `Label3D`s at the read-out's value size.
## A row too wide for its plate is drawn smaller as a whole, never below the
## look's `min_scale`. The icons are rebuilt only when the face's icons change
## (a slot filled, a kind picked up); a number changing only changes its text.
## View only (ARC-3).

## How far the numbers sit in front of the icons, metres.
const COUNT_LIFT_M: float = 0.0015
const MARK_NAME: String = "Mark"

## The read-out's distance from the eye, metres; sizes are angles at it.
var distance_m: float = 0.35
## The whole row's scale, 1 when it fits its plate at full size.
var fit_scale: float = 1.0
## Times the icons were rebuilt; read by tests only.
var rebuilds: int = 0
## Times the row was laid out; read by tests only.
var layouts: int = 0

var _key: String = ""
var _laid_room: float = -1.0
var _laid_look: ConsoleReadoutLook = null
var _icons: Array[HubIcon] = []
## The icon of each item, null for an item without one.
var _item_icons: Array[HubIcon] = []
## The number label of each item, null for an item without one.
var _counts: Array[Label3D] = []
var _mark: HubIcon = null
## Each drawn icon's box in this node's space: centre and size, metres.
var _icon_boxes: Array[Rect2] = []


func _init(p_distance_m: float = 0.35) -> void:
	name = "Face"
	distance_m = p_distance_m


## Shows `face`, its numbers in `colors` (one per item), fitted to `room_m`
## across. `look` gives the sizes and the icons.
func show_face(face: ConsoleFace, colors: Array[Color], look: ConsoleReadoutLook, room_m: float) -> void:
	var key: String = face.key()
	var changed: bool = key != _key or room_m != _laid_room or look != _laid_look
	if key != _key:
		_key = key
		_build(face, look)
	for index: int in face.items.size():
		var label: Label3D = _counts[index]
		if label == null:
			continue
		if label.text != face.items[index]["count"]:
			label.text = face.items[index]["count"]  # Label3D rebuilds its glyphs on every assignment.
			changed = true
		var color: Color = colors[index] if index < colors.size() else Color.WHITE
		if label.modulate != color:
			label.modulate = color
	# Measuring the numbers shapes their text, so the row is laid out again
	# only when a number, the icons or the room changed (#2237).
	if changed:
		_laid_room = room_m
		_laid_look = look
		layouts += 1
		_lay_out(look, room_m)


## The number labels drawn, in item order.
func count_labels() -> Array[Label3D]:
	var found: Array[Label3D] = []
	for label: Label3D in _counts:
		if label != null:
			found.append(label)
	return found


## Each drawn icon's box (centre in `position`, `size`) in this node's space,
## the fire mark first when drawn.
func icon_boxes() -> Array[Rect2]:
	return _icon_boxes.duplicate()


func icon_nodes() -> Array[HubIcon]:
	return _icons.duplicate()


func has_mark() -> bool:
	return _mark != null


## The size, metres, of an icon `deg` tall at `distance`.
static func size_for(deg: float, distance: float) -> float:
	return 2.0 * distance * tan(deg_to_rad(deg) * 0.5)


## `icon` with every colour at `share`, for a dimmed slot.
static func dimmed(icon: Dictionary, share: float) -> Dictionary:
	var copy: Dictionary = icon.duplicate(true)
	copy["color"] = _scaled(icon.get("color", Color.WHITE), share)
	for part: Dictionary in copy.get("parts", []):
		part["color"] = _scaled(part.get("color", copy["color"]), share)
	return copy


func _build(face: ConsoleFace, look: ConsoleReadoutLook) -> void:
	rebuilds += 1
	for child: Node in get_children():
		remove_child(child)
		child.free()
	_icons.clear()
	_item_icons.clear()
	_counts.clear()
	_mark = null
	var size: float = size_for(look.numbers["icon_deg"], distance_m)
	if face.mark:
		_mark = HubIcon.new(look.icons["fire_mark"], size * look.numbers["mark_share"])
		_mark.name = MARK_NAME
		add_child(_mark)
	for index: int in face.items.size():
		var item: Dictionary = face.items[index]
		var icon: HubIcon = null
		if item["icon"] != "":
			var drawn: Dictionary = look.icon(item["icon"])
			if item["dim"]:
				drawn = dimmed(drawn, ConsoleReadouts.IDLE_SHARE)
			icon = HubIcon.new(drawn, size)
			icon.name = "Icon%d" % index
			add_child(icon)
			_icons.append(icon)
		_item_icons.append(icon)
		_counts.append(_label(index) if item["count"] != "" else null)


func _label(index: int) -> Label3D:
	var label: Label3D = Label3D.new()
	label.name = "Count%d" % index
	label.font_size = ConsoleReadouts.FONT_SIZE
	label.pixel_size = ConsoleReadouts.pixel_size_for(ConsoleReadouts.VALUE_DEG, distance_m)
	label.outline_size = 0
	label.shaded = false
	label.double_sided = false
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(label)
	return label


## Places the mark, icons and numbers left to right, centred on 0, and scales
## the row to fit `room_m`.
func _lay_out(look: ConsoleReadoutLook, room_m: float) -> void:
	var size: float = size_for(look.numbers["icon_deg"], distance_m)
	var gap: float = size * look.numbers["count_gap_share"]
	var item_gap: float = size * look.numbers["item_gap_share"]
	# Pieces left to right: [node, width, is_icon].
	var pieces: Array[Array] = []
	if _mark != null:
		pieces.append([_mark, _mark.size_m, true])
	for index: int in _counts.size():
		if _item_icons[index] != null:
			pieces.append([_item_icons[index], size, true])
		if _counts[index] != null:
			pieces.append([_counts[index], _text_width(_counts[index]), false])
		pieces.append([null, item_gap, false])
	if not pieces.is_empty():
		pieces.pop_back()
	var widths: Array[float] = []
	var total: float = 0.0
	for piece_index: int in pieces.size():
		var piece: Array = pieces[piece_index]
		var after: float = 0.0
		if piece[0] != null and piece_index + 1 < pieces.size() and pieces[piece_index + 1][0] != null:
			after = gap
		widths.append(float(piece[1]) + after)
		total += float(piece[1]) + after
	fit_scale = clampf(room_m / total, look.numbers["min_scale"], 1.0) if total > 0.0 else 1.0
	var x: float = -total * 0.5
	_icon_boxes.clear()
	for piece_index: int in pieces.size():
		var piece: Array = pieces[piece_index]
		var node: Node3D = piece[0]
		if node != null:
			var centre: float = x + float(piece[1]) * 0.5
			node.position = Vector3(centre, 0.0, 0.0 if piece[2] else COUNT_LIFT_M)
			if piece[2]:
				var side: float = (node as HubIcon).size_m
				_icon_boxes.append(Rect2(Vector2(centre, 0.0), Vector2(side, side)))
		x += widths[piece_index]
	scale = Vector3.ONE * fit_scale


func _text_width(label: Label3D) -> float:
	var font: Font = label.font if label.font != null else ThemeDB.fallback_font
	return font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.font_size).x * label.pixel_size


static func _scaled(color: Color, share: float) -> Color:
	return Color(color.r * share, color.g * share, color.b * share)
