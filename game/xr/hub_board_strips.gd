class_name HubBoardStrips
extends RefCounted

## The shapes inside one `HubBoardView` item (#1368, #1385, #1413): a bar strip,
## a Fitting Bay pair, a Parts Locker tile, and the backs, frames, icons and
## words they are made of. Separate from `HubBoardView` (#2192) so the view keeps
## only what it shows and keeps, and stays under the file limit as the station
## screens grow; moved unchanged, so the nodes and their names are the same.
##
## It reads the screen's colours and sizes and nothing else: no profile, no
## simulation state (MP-2), no comfort setting (ARC-3).

## In front of the face like the words: backs, then bars and frames, then icons and words.
const BACK_Z_M: float = 0.0008
const BAR_Z_M: float = 0.0014
const ICON_Z_M: float = 0.0025
const TEXT_Z_M: float = 0.004
## Gap between parts of a strip, and the frame's width, in metres.
const GAP_M: float = 0.004
const FRAME_M: float = 0.0015
## A strip's back fills this much of its height, leaving a gap to the next.
const BACK_FILL: float = 0.88
## The stock tick stands this much taller than the bar.
const TICK_HEIGHT: float = 1.8

var _icons: HubIcons
var _screen: Dictionary
var _layers: int


func _init(icons: HubIcons, screen: Dictionary, layers: int) -> void:
	_icons = icons
	_screen = screen
	_layers = layers


func bar(spot: Node3D, item: Dictionary, drawing: Dictionary, width: float) -> void:
	var height: float = float(drawing["strip_height_m"])
	var icon: float = drawing["icon_size_m"]
	var length: float = drawing["bar_length_m"]
	var thick: float = drawing["bar_height_m"]
	_back(spot, Vector2(width, height * BACK_FILL), item["selected"])
	var left: float = -width * 0.5 + GAP_M
	_put_icon(spot, item["icon"], icon, Vector2(left + icon * 0.5, 0.0))
	var start: float = left + icon + GAP_M
	_draw_bar(spot, start, 0.0, length, thick, float(item["fill"]), float(item["mark"]))
	_text(spot, item["figure"], Vector2(start + length + GAP_M, 0.0), HORIZONTAL_ALIGNMENT_LEFT, item["selected"])


## Two bars on one scale, the before over the after, one stock tick across
## both, so the change is seen as a difference in length (#1385). The words
## ("Speed 20 to 22") stand on their own line above the bars: since the list
## keeps to the station template's picture side (#1669) there is no room for
## them beside the bars, which are as long as the data asks or the strip
## allows.
func pair(spot: Node3D, item: Dictionary, drawing: Dictionary, width: float) -> void:
	var strip: float = float(drawing["strip_height_m"])
	var back: float = strip * BACK_FILL
	var icon: float = drawing["icon_size_m"]
	var thick: float = drawing["pair_bar_height_m"]
	_back(spot, Vector2(width, back), false)
	var left: float = -width * 0.5 + GAP_M
	_put_icon(spot, item["icon"], icon, Vector2(left + icon * 0.5, 0.0))
	var start: float = left + icon + GAP_M
	var length: float = minf(float(drawing["pair_bar_length_m"]), width * 0.5 - GAP_M - start)
	var half: float = thick * 0.5 + FRAME_M * 0.5
	var bars: float = -back * 0.5 + FRAME_M + half + thick * 0.5  # The middle of the two bars, at the strip's foot.
	_draw_bar(spot, start, bars + half, length, thick, float(item["before"]), -1.0, drawing["before_color"])
	_draw_bar(spot, start, bars - half, length, thick, float(item["after"]), -1.0, drawing["after_color"])
	var mark: float = float(item["mark"])
	if mark >= 0.0:
		spot.add_child(HubFlat.box(Vector3(start + length * mark, bars, BAR_Z_M + 0.0004),
			Vector3(FRAME_M, half * 2.0 + thick, HubIcon.THICK_M), _screen["frame_color"], _layers, "Stock"))
	# The words' line takes the strip's top; its letters stand on the back, its ascent above.
	_text(spot, item["figure"], Vector2(start, strip * 0.5 - _line_m() * 0.5), HORIZONTAL_ALIGNMENT_LEFT, false)


## A component's icon with its count beside it, framed when selected.
func part(spot: Node3D, item: Dictionary, drawing: Dictionary, tile: float) -> void:
	var icon: float = drawing["icon_size_m"]
	_back(spot, Vector2(tile - GAP_M, float(drawing["tile_height_m"]) * BACK_FILL), item["selected"])
	_put_icon(spot, item["icon"], icon, Vector2(-icon * 0.5 - GAP_M * 0.5, 0.0))
	_text(spot, item["figure"], Vector2(GAP_M * 0.5, 0.0), HORIZONTAL_ALIGNMENT_LEFT, item["selected"])


## A tile (#2702): its back, framed when selected, filled with the item's
## `color` when it has one, and its `lines` of words centred one under another
## (dark words on a light colour, light ones elsewhere), at the item's
## `font_size` (the rows' when unset), smaller only when a line would run off.
func tile(spot: Node3D, item: Dictionary, drawing: Dictionary, tile_width: float) -> void:
	var size: Vector2 = Vector2(tile_width - GAP_M, float(item.get("height_m", drawing["tile_height_m"])) * BACK_FILL)
	_back(spot, size, item["selected"])
	if item.get("color") is Color:
		spot.add_child(HubFlat.box(Vector3(0.0, 0.0, BAR_Z_M), Vector3(size.x - FRAME_M * 4.0, size.y - FRAME_M * 4.0,
			HubIcon.THICK_M), item["color"], _layers, "Colour"))
	var lines: Array = item.get("lines", [])
	var font: int = tile_font(lines, int(item.get("font_size", _screen["row_font_size"])), size.x - GAP_M * 2.0)
	var step: float = _line_m(font)
	for index: int in lines.size():
		var y: float = step * (float(lines.size() - 1) * 0.5 - float(index))
		var label: Label3D = _text(spot, str(lines[index]), Vector2(0.0, y), HORIZONTAL_ALIGNMENT_CENTER, item["selected"],
			font)
		if item.get("color") is Color:
			label.modulate = Color(0.05, 0.05, 0.08) if bool(item.get("dark_ink", true)) else Color(0.97, 0.97, 0.97)


## The font size at most `font` at which every one of `lines` fits `width_m`.
func tile_font(lines: Array, font: int, width_m: float) -> int:
	var fitted: int = font
	for line: Variant in lines:
		var across: float = HubCardWords.width(str(line), _screen, font)
		if across > width_m:
			fitted = mini(fitted, int(floor(float(font) * width_m / across)))
	return maxi(fitted, 1)


## A track from `start` of `length`, filled to `fill` in `color` (the text's
## when unset), with a tick at `mark` (none below 0).
func _draw_bar(spot: Node3D, start: float, y: float, length: float, thick: float, fill: float, mark: float,
		color: Variant = null) -> void:
	spot.add_child(HubFlat.box(Vector3(start + length * 0.5, y, BAR_Z_M), Vector3(length, thick, HubIcon.THICK_M),
		(_screen["text_color"] as Color).darkened(0.7), _layers, "Track"))
	if fill > 0.0:
		spot.add_child(HubFlat.box(Vector3(start + length * fill * 0.5, y, BAR_Z_M + 0.0002),
			Vector3(length * fill, thick, HubIcon.THICK_M), _screen["text_color"] if color == null else color, _layers, "Fill"))
	if mark >= 0.0:
		spot.add_child(HubFlat.box(Vector3(start + length * mark, y, BAR_Z_M + 0.0004),
			Vector3(FRAME_M, thick * TICK_HEIGHT, HubIcon.THICK_M), _screen["frame_color"], _layers, "Stock"))


## The item's back, a shade lighter than the face, framed when selected.
func _back(spot: Node3D, size: Vector2, selected: bool) -> void:
	spot.add_child(HubFlat.box(Vector3(0.0, 0.0, BACK_Z_M), Vector3(size.x, size.y, HubIcon.THICK_M),
		(_screen["screen_color"] as Color).lightened(0.08), _layers, "Back"))
	if not selected:
		return
	var frame: Node3D = Node3D.new()
	frame.name = "Selected"
	var half: Vector2 = size * 0.5
	for side: Array in [[Vector2(0.0, half.y), Vector2(size.x, FRAME_M)], [Vector2(0.0, -half.y), Vector2(size.x, FRAME_M)],
			[Vector2(half.x, 0.0), Vector2(FRAME_M, size.y)], [Vector2(-half.x, 0.0), Vector2(FRAME_M, size.y)]]:
		var at: Vector2 = side[0]
		var long: Vector2 = side[1]
		frame.add_child(HubFlat.box(Vector3(at.x, at.y, BAR_Z_M), Vector3(long.x, long.y, HubIcon.THICK_M),
			_screen["selected_color"], _layers, "Bar"))
	spot.add_child(frame)


func _put_icon(spot: Node3D, icon: Dictionary, size: float, at: Vector2) -> void:
	var drawn: HubIcon = HubIcon.new(_icons.fallback if icon.is_empty() else _icons.icon(str(icon["group"]), str(icon["id"])),
		size, _layers)
	drawn.position = Vector3(at.x, at.y, ICON_Z_M)
	spot.add_child(drawn)


func _text(spot: Node3D, text: String, at: Vector2, align: HorizontalAlignment, selected: bool,
		font: int = -1) -> Label3D:
	var label: Label3D = Label3D.new()
	label.name = "Text%d" % spot.get_child_count()
	label.pixel_size = float(_screen["pixel_size"])
	label.font_size = int(_screen["row_font_size"]) if font < 0 else font
	label.outline_size = 0
	label.shaded = false
	label.double_sided = false
	label.horizontal_alignment = align
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	label.layers = _layers
	label.modulate = _screen["selected_color"] if selected else _screen["text_color"]
	label.text = text
	# An edge-aligned Label3D hangs its text from that edge at its position.
	label.position = Vector3(at.x, at.y, TEXT_Z_M)
	spot.add_child(label)
	return label


func _line_m(font: int = -1) -> float:
	return ThemeDB.fallback_font.get_height(int(_screen["row_font_size"]) if font < 0 else font) * float(_screen["pixel_size"])
