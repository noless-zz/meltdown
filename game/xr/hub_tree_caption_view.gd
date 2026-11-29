class_name HubTreeCaptionView
extends Node3D

## The words and icons under the Workbench's selected node on its filled tree
## (#1556, CRW-2, GFX-2): on the first line the upgrade's name and its
## numbers, on the second its cost as component icons, each with what is held
## over what is needed ("31/3"). A component the pilot is short of has its
## number in the screens' refusal colour and a ring round its icon, so the
## mark is a shape and not colour alone. The lines stand straight in the
## screens' row letters (`row_font_size`), each word on a plate of the screen's
## own colour, so the branch bands under the caption can be bright enough to
## see and the words still keep #1359's 7:1 (the refusal colour would fall to
## about 5:1 on a band).
##
## Labels are made once and keep their text while it does not change; a
## component's icon is made the first time it is shown and kept (#1537).

const NODE_NAME: String = "Caption"
## In front of the bands, edges, frames and node icons (`HubTreeView`).
const ICON_Z_M: float = 0.009
const TEXT_Z_M: float = 0.010
## A word's plate: behind the cost icons and short rings, in front of the
## bands and the tree, and this much wider than the word on every side.
const PLATE_Z_M: float = 0.0075
const PLATE_PAD_M: float = 0.001
const MOST_COSTS: int = 4

## The cost icons shown now, in the caption's order (the crafting moment flies them in).
var cost_icons: Array[HubIcon] = []
## How many of the upgrade's numbers fit on the first line.
var numbers_shown: int = 0

var _icons: HubIcons
var _screen: Dictionary
var _layers: int
var _name: Label3D
var _numbers: Label3D
var _counts: Array[Label3D] = []
var _made_icons: Dictionary[String, HubIcon] = {}
var _rings: Array[HubIcon] = []
## Each word's rectangle on the view's face (x, y the middle), for the painted share.
var _word_boxes: Array[Rect2] = []


func _init(icons: HubIcons, screen: Dictionary, layers: int) -> void:
	name = NODE_NAME
	_icons = icons
	_screen = screen
	_layers = layers
	visible = false
	_name = _label("Name", screen["title_color"])
	_numbers = _label("Numbers", screen["text_color"])
	for i: int in MOST_COSTS:
		_counts.append(_label("Count%d" % i, screen["text_color"]))


## Shows `caption` (`HubTreeCaption.of`) under a node at `node_x`, inside
## -`half`..`half` of the face, with look `look` (`HubTreeLook`).
func show_caption(caption: Dictionary, node_x: float, half: float, look: Dictionary) -> void:
	cost_icons.clear()
	_word_boxes.clear()
	visible = not caption.is_empty()
	for ring: HubIcon in _rings:
		ring.visible = false
	for each: HubIcon in _made_icons.values():
		each.visible = false
	if not visible:
		return
	var gap: float = look["item_gap_m"]
	var icon_m: float = look["cost_icon_m"]
	var numbers: Array = caption["numbers"]
	numbers_shown = mini(numbers.size(), int(look["max_numbers"]))
	while numbers_shown > 0 and _first_width(caption, numbers_shown, look) > half * 2.0:
		numbers_shown -= 1
	var costs: Array = caption["costs"]
	var second: float = 0.0
	for cost: Dictionary in costs.slice(0, MOST_COSTS):
		second += icon_m + gap * 0.5 + _width(_count_text(cost)) + gap
	second = maxf(second - gap, 0.0)
	var first: float = _first_width(caption, numbers_shown, look)
	var middle: float = clampf(node_x, -half + maxf(first, second) * 0.5, half - maxf(first, second) * 0.5)
	var low: float = look["caption_bottom_m"]
	var cost_line: float = maxf(line_m(), icon_m) if not costs.is_empty() else 0.0
	var first_y: float = low + cost_line + line_m() * 0.5
	var left: float = middle - first * 0.5
	_put(_name, str(caption["name"]), left, first_y)
	_numbers.visible = numbers_shown > 0
	if _numbers.visible:
		_put(_numbers, str(look["number_join"]).join(PackedStringArray(numbers.slice(0, numbers_shown))),
			left + _width(_name.text) + gap, first_y)
	var cost_y: float = low + cost_line * 0.5
	var at: float = middle - second * 0.5
	for i: int in _counts.size():
		_counts[i].visible = i < costs.size()
		if not _counts[i].visible:
			continue
		var cost: Dictionary = costs[i]
		var icon: HubIcon = _cost_icon(cost["icon"], icon_m)
		icon.position = Vector3(at + icon_m * 0.5, cost_y, ICON_Z_M)
		cost_icons.append(icon)
		if cost["short"]:
			_short_ring(i, icon.position, icon_m * float(look["short_ring"]))
		_counts[i].modulate = _screen["reason_color"] if cost["short"] else _screen["text_color"]
		_put(_counts[i], _count_text(cost), at + icon_m + gap * 0.5, cost_y)
		at += icon_m + gap * 0.5 + _width(_counts[i].text) + gap


## The lines' words as shown, top line first: the name and numbers, then each count.
func words() -> Array[String]:
	var shown: Array[String] = []
	for label: Label3D in [_name, _numbers] + _counts:
		if visible and label.visible:
			shown.append(label.text)
	return shown


## Each shown cost's count ("31/3"), in the order of `cost_icons`.
func counts() -> Array[String]:
	var shown: Array[String] = []
	for i: int in cost_icons.size():
		shown.append(_counts[i].text)
	return shown


## The rectangles the words take on the face, for `HubTreePicture`'s share.
func word_boxes() -> Array[Rect2]:
	var boxes: Array[Rect2] = []
	if visible:
		boxes.assign(_word_boxes)
	return boxes


## Each short ring shown: x, y its middle on the view's face, z its outer radius.
func short_rings() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for ring: HubIcon in _rings:
		if visible and ring.visible:
			out.append(Vector3(ring.position.x, ring.position.y, ring.scale.x * 0.5))
	return out


## How many cost icons are ringed as short.
func short_marks() -> int:
	return _rings.filter(func(ring: HubIcon) -> bool: return ring.visible).size()


## One line of the caption's font, in metres.
func line_m() -> float:
	return ThemeDB.fallback_font.get_height(int(_screen["row_font_size"])) * float(_screen["pixel_size"])


func _first_width(caption: Dictionary, count: int, look: Dictionary) -> float:
	var width: float = _width(str(caption["name"]))
	if count > 0:
		var numbers: Array = (caption["numbers"] as Array).slice(0, count)
		width += float(look["item_gap_m"]) + _width(str(look["number_join"]).join(PackedStringArray(numbers)))
	return width


static func _count_text(cost: Dictionary) -> String:
	return "%d/%d" % [int(cost["have"]), int(cost["need"])]


func _width(text: String) -> float:
	return ThemeDB.fallback_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1,
		int(_screen["row_font_size"])).x * float(_screen["pixel_size"])


## Writes `text` on `label` with its left edge at `left` and its middle at `y`.
func _put(label: Label3D, text: String, left: float, y: float) -> void:
	label.visible = true
	if label.text != text:
		label.text = text  # Label3D rebuilds its glyphs on every assignment.
	var width: float = _width(text)
	label.position = Vector3(left + width * 0.5, y, TEXT_Z_M)
	var box: Rect2 = Rect2(Vector2(left, y - line_m() * 0.5), Vector2(width, line_m())).grow(PLATE_PAD_M)
	(label.get_node("Plate") as Node3D).scale = Vector3(box.size.x, box.size.y, HubIcon.THICK_M)
	_word_boxes.append(box)


func _cost_icon(icon: Dictionary, size: float) -> HubIcon:
	var key: String = "%s|%s|%s" % [icon["group"], icon["id"], size]
	if not _made_icons.has(key):
		var made: HubIcon = HubIcon.new(_icons.icon(str(icon["group"]), str(icon["id"])), size, _layers)
		made.name = "Cost_%s" % icon["id"]
		made.set_meta(&"icon", icon)
		add_child(made)
		_made_icons[key] = made
	_made_icons[key].visible = true
	return _made_icons[key]


func _short_ring(index: int, at: Vector3, across: float) -> void:
	while _rings.size() <= index:
		var made: HubIcon = HubIcon.new(HubTreeView._ring(_screen["reason_color"], 1.0), 1.0, _layers)
		made.name = "Short%d" % _rings.size()
		add_child(made)
		_rings.append(made)
	_rings[index].visible = true
	_rings[index].scale = Vector3(across, across, 1.0)
	_rings[index].position = Vector3(at.x, at.y, ICON_Z_M - 0.001)


func _label(part: String, color: Color) -> Label3D:
	var label: Label3D = Label3D.new()
	label.name = part
	label.pixel_size = float(_screen["pixel_size"])
	label.font_size = int(_screen["row_font_size"])
	label.outline_size = 0
	label.shaded = false
	label.double_sided = false
	label.modulate = color
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	label.layers = _layers
	label.visible = false
	var plate: MeshInstance3D = HubFlat.box(Vector3(0.0, 0.0, PLATE_Z_M - TEXT_Z_M), Vector3.ONE,
		_screen["screen_color"], _layers, "Plate")
	label.add_child(plate)  # Shown, hidden and moved with its word.
	add_child(label)
	return label
