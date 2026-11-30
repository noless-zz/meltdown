class_name HubItemCardView
extends Node3D

## The selected item's card on a home base station screen (#1647, playtest
## #1641, CRW-2, CRF-3; the owner: "not very clear what it does what it
## requires and what i have... need better template to be simular for each
## item"). It stands in the station template's card box (`HubStationTemplate`),
## the same place on every station, and always has the same rows in the same
## order, top first (`ROWS`):
##
## 1. **does**: the item's name and up to `max_numbers` of its numbers;
## 2. **needs**: each component as its icon with the amount ("×3");
## 3. **have**: under each need, the amount held. Short of a component, the
##    amount is in the screens' refusal colour and a ring stands round the
##    component's icon, so short and enough differ by a shape, not colour alone;
## 4. **status**: "Can craft now", "Built", or the one fact that stops it.
##
## Text is a caption, not the big thing (#1539): no line is taller than a card
## icon, and each word stands on a plate of the screen's colour (#1556). It
## draws the hub text's `caption` only: no profile, no simulation state (MP-2),
## no comfort setting (ARC-3). Labels and icons are made once and kept (#1537).

const NODE_NAME: String = "Card"
const ROWS: Array[String] = ["does", "needs", "have", "status"]
const ICON_Z_M: float = 0.009
const TEXT_Z_M: float = 0.010
const PLATE_Z_M: float = 0.0075
const PLATE_PAD_M: float = 0.001
const MOST_COSTS: int = 4

## The need icons shown now, in the card's order (the crafting moment flies them in).
var cost_icons: Array[HubIcon] = []
## How many of the item's numbers the first row gives.
var numbers_shown: int = 0

var _icons: HubIcons
var _screen: Dictionary
var _template: Dictionary
var _layers: int
var _name: Label3D
var _numbers: Label3D
var _status: Label3D
var _needs: Array[Label3D] = []
var _haves: Array[Label3D] = []
var _made_icons: Dictionary[String, HubIcon] = {}
var _rings: Array[HubIcon] = []
var _costs: Array = []
var _rows: Array[Dictionary] = []


func _init(icons: HubIcons, screen: Dictionary, layers: int, template: Dictionary = HubStationTemplate.load_file()) -> void:
	name = NODE_NAME
	_icons = icons
	_screen = screen
	_template = template
	_layers = layers
	visible = false
	_name = _label("Name", screen["title_color"], true)
	_numbers = _label("Numbers", screen["text_color"], true)
	_status = _label("Status", screen["text_color"], true)
	for i: int in MOST_COSTS:
		_needs.append(_label("Need%d" % i, screen["text_color"], false))
		_haves.append(_label("Have%d" % i, screen["text_color"], false))


## Shows `card` (`HubTreeCaption.of`: "name", "numbers", "costs" of {"icon",
## "have", "need", "short"}, "status", "can_craft") in the template's box;
## an empty card hides it.
func show_card(card: Dictionary) -> void:
	cost_icons.clear()
	_rows.clear()
	visible = not card.is_empty()
	for each: HubIcon in _made_icons.values():
		each.visible = false
	for label: Label3D in [_name, _numbers, _status] + _needs + _haves:
		label.visible = false
	_costs = (card.get("costs", []) as Array).slice(0, MOST_COSTS) if visible else []
	if not visible:
		return
	# A long name or status leaves fewer numbers, never a row off the card.
	numbers_shown = mini((card.get("numbers", []) as Array).size(), int(_template["max_numbers"])) + 1
	var bottom: float = -INF
	var floor_m: float = HubStationTemplate.card_rect(_template).position.y
	while numbers_shown > 0 and bottom < floor_m - 0.0001:
		numbers_shown -= 1
		bottom = _lay(card)


## Lays `card`'s rows with `numbers_shown` numbers; where the last row ends.
func _lay(card: Dictionary) -> float:
	cost_icons.clear()
	_rows.clear()
	for ring: HubIcon in _rings:
		ring.visible = false
	_numbers.visible = false
	var box: Rect2 = HubStationTemplate.card_rect(_template)
	var gap: float = _template["row_gap_m"]
	var top: float = box.end.y
	var numbers: Array = card.get("numbers", [])
	var height: float = _wrapped(_name, str(card["name"]), box.position.x, top, box.size.x)
	if numbers_shown > 0:
		var joined: String = str(_template["number_join"]).join(PackedStringArray(numbers.slice(0, numbers_shown)))
		height += _wrapped(_numbers, joined, box.position.x, top - height, box.size.x)
	top = _row("does", top, height, gap)
	top = _row("needs", top, _needs_row(box.position.x, top), gap)
	top = _row("have", top, _have_row(top), gap)
	var status: String = str(card.get("status", ""))
	var color: Color = _screen["selected_color"] if card.get("can_craft", false) else \
		(_screen["reason_color"] if str(card.get("state", "")) == HubTreeView.LOCKED else _screen["text_color"])
	_status.modulate = color
	var last: float = _wrapped(_status, status, box.position.x, top, box.size.x) if status != "" else 0.0
	_row("status", top, last, gap)
	return top - last


## The card's rows as drawn, in order: {"kind" (`ROWS`), "top", "bottom"} in
## face metres; a row with nothing in it has no height.
func rows() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	out.assign(_rows if visible else [])
	return out


## The words shown, top first: the name, the numbers, each need, each have, the status.
func words() -> Array[String]:
	var shown: Array[String] = []
	for label: Label3D in [_name, _numbers] + _needs + _haves + [_status]:
		if visible and label.visible:
			shown.append(label.text)
	return shown


## Each shown cost as "have/need", in the order of `cost_icons`.
func counts() -> Array[String]:
	var shown: Array[String] = []
	for i: int in cost_icons.size():
		shown.append("%d/%d" % [int(_costs[i]["have"]), int(_costs[i]["need"])])
	return shown


## How each held amount is marked, in the order of `cost_icons`: {"short",
## "color" (its number's), "ringed" (a ring round its icon)}.
func have_marks() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i: int in cost_icons.size():
		out.append({"short": bool(_costs[i]["short"]), "color": _haves[i].modulate,
			"ringed": i < _rings.size() and _rings[i].visible})
	return out


func status() -> String:
	return _status.text if visible and _status.visible else ""


## Each short ring shown: x, y its middle on the face, z its outer radius.
func short_rings() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for ring: HubIcon in _rings:
		if visible and ring.visible:
			out.append(Vector3(ring.position.x, ring.position.y, ring.scale.x * 0.5))
	return out


## How many need icons are ringed as short.
func short_marks() -> int:
	return short_rings().size()


## One line of the card's font, in metres.
func line_m() -> float:
	return ThemeDB.fallback_font.get_height(font_size()) * float(_screen["pixel_size"])


func font_size() -> int:
	return int(_template["card_font_size"])


func icon_m() -> float:
	return _template["card_icon_m"]


func _row(kind: String, top: float, height: float, gap: float) -> float:
	_rows.append({"kind": kind, "top": top, "bottom": top - height})
	return top - height - (gap if height > 0.0 else 0.0)


## Lays each need's icon and "×amount" from `left`, the row's top at `top`; its height.
func _needs_row(left: float, top: float) -> float:
	if _costs.is_empty():
		return 0.0
	var icon_size: float = icon_m()
	var height: float = maxf(icon_size, line_m())
	var middle: float = top - height * 0.5
	var at: float = left + icon_size * float(_template["short_ring"] - 1.0) * 0.5
	for i: int in _costs.size():
		var cost: Dictionary = _costs[i]
		var icon: HubIcon = _cost_icon(cost["icon"], icon_size)
		icon.position = Vector3(at + icon_size * 0.5, middle, ICON_Z_M)
		cost_icons.append(icon)
		if cost["short"]:
			_short_ring(i, icon.position, icon_size * float(_template["short_ring"]))
		var need: String = "×%d" % int(cost["need"])
		_put(_needs[i], need, at + icon_size + float(_template["item_gap_m"]) * 0.5, middle)
		at += icon_size + float(_template["item_gap_m"]) * 0.5 + _width(need) + float(_template["item_gap_m"]) * 2.0
	return height


## Writes each held amount under its need's icon; the row's height.
func _have_row(top: float) -> float:
	if _costs.is_empty():
		return 0.0
	var middle: float = top - line_m() * 0.5
	for i: int in cost_icons.size():
		var cost: Dictionary = _costs[i]
		_haves[i].modulate = _screen["reason_color"] if cost["short"] else _screen["text_color"]
		_put(_haves[i], str(int(cost["have"])), cost_icons[i].position.x - icon_m() * 0.5, middle)
	return line_m()


## Writes `text` on wrapping `label` from `left`, its top at `top`, `width`
## wide; the height it takes.
func _wrapped(label: Label3D, text: String, left: float, top: float, width: float) -> float:
	label.visible = true
	if label.text != text:
		label.text = text  # Label3D rebuilds its glyphs on every assignment.
	var pixel: float = _screen["pixel_size"]
	label.width = width / pixel
	var font: Font = ThemeDB.fallback_font
	var height: float = font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, label.width, font_size()).y * pixel
	height = maxf(height, line_m())
	label.position = Vector3(left + width * 0.5, top, TEXT_Z_M)
	var plate: Node3D = label.get_node("Plate") as Node3D
	plate.position = Vector3(0.0, -height * 0.5, PLATE_Z_M - TEXT_Z_M)
	plate.scale = Vector3(width + PLATE_PAD_M * 2.0, height + PLATE_PAD_M * 2.0, HubIcon.THICK_M)
	return height


## Writes `text` on one-line `label` with its left edge at `left` and its middle at `y`.
func _put(label: Label3D, text: String, left: float, y: float) -> void:
	label.visible = true
	if label.text != text:
		label.text = text
	var width: float = _width(text)
	label.position = Vector3(left + width * 0.5, y, TEXT_Z_M)
	var plate: Node3D = label.get_node("Plate") as Node3D
	plate.position = Vector3(0.0, 0.0, PLATE_Z_M - TEXT_Z_M)
	plate.scale = Vector3(width + PLATE_PAD_M * 2.0, line_m() + PLATE_PAD_M * 2.0, HubIcon.THICK_M)


func _width(text: String) -> float:
	return ThemeDB.fallback_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size()).x \
		* float(_screen["pixel_size"])


func _cost_icon(icon: Dictionary, size: float) -> HubIcon:
	var key: String = "%s|%s|%s" % [icon["group"], icon["id"], size]
	if not _made_icons.has(key):
		var made: HubIcon = HubIcon.new(_icons.icon(str(icon["group"]), str(icon["id"])), size, _layers)
		made.name = "Need_%s" % icon["id"]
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


func _label(part: String, color: Color, wraps: bool) -> Label3D:
	var label: Label3D = Label3D.new()
	label.name = part
	label.pixel_size = float(_screen["pixel_size"])
	label.font_size = font_size()
	label.outline_size = 0
	label.shaded = false
	label.double_sided = false
	label.modulate = color
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	label.layers = _layers
	label.visible = false
	if wraps:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	var plate: MeshInstance3D = HubFlat.box(Vector3(0.0, 0.0, PLATE_Z_M - TEXT_Z_M), Vector3.ONE,
		_screen["screen_color"], _layers, "Plate")
	label.add_child(plate)  # Shown, hidden and moved with its word.
	add_child(label)
	return label
