class_name HubCardWords
extends RefCounted

## The words of the home base's item card (`HubItemCardView`, #1647, #1649):
## each a `Label3D` on a plate of the screen's colour (#1556), so it reads at
## the screens' contrast over whatever lies behind the card. Kept apart from
## the card so the card's file holds its rows and this one how a word is laid.
## Presentation only (ARC-3, MP-2).

const TEXT_Z_M: float = 0.010
const PLATE_Z_M: float = 0.0075
const PLATE_PAD_M: float = 0.001
## How `Label3D.AUTOWRAP_WORD_SMART` breaks lines: at words, and inside a word
## only when it is wider than the line. Measuring with the same rules keeps
## the plates and heights to what the label draws.
const WRAP_FLAGS: int = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE

## How many times a card word's text was actually assigned, for the tests
## (#2405): `Label3D` rebuilds its glyphs on every assignment, so a step that
## changes nothing on the card must assign none.
static var texts_set: int = 0
## Wrapped heights in font pixels by width, size and text, and one-line widths
## by size and text (#2509): a card measures its words once for each part it
## may give up, then again as it lays them. The font does not change while the
## game runs.
static var _heights: Dictionary = {}
static var _widths: Dictionary = {}
const MOST_HEIGHTS: int = 4096


## A label of `font_size` in `color` named `part`, hidden, with its plate; a
## `wraps` label wraps at its width and hangs from its top.
static func label(part: String, color: Color, wraps: bool, screen: Dictionary, font_size: int, layers: int) -> Label3D:
	var made: Label3D = Label3D.new()
	made.name = part
	made.pixel_size = float(screen["pixel_size"])
	made.font_size = font_size
	made.outline_size = 0
	made.shaded = false
	made.double_sided = false
	made.modulate = color
	made.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	made.layers = layers
	made.visible = false
	if wraps:
		made.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		made.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		made.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	var plate: MeshInstance3D = HubFlat.box(Vector3(0.0, 0.0, PLATE_Z_M - TEXT_Z_M), Vector3.ONE,
		screen["screen_color"], layers, "Plate")
	made.add_child(plate)  # Shown, hidden and moved with its word.
	return made


## Writes `text` on wrapping `label` from `left`, its top at `top`, `width`
## wide; the height it takes, one line at least.
static func wrapped(label: Label3D, text: String, left: float, top: float, width: float, screen: Dictionary) -> float:
	label.visible = true
	_set_text(label, text)
	label.width = width / float(screen["pixel_size"])
	var height: float = height_of(text, width, screen, label.font_size)
	# A left-aligned Label3D starts its lines at its own origin, whatever its
	# width (#1713): placed at the box's middle, the words ran half a box past
	# its right edge and out of the screen.
	label.position = Vector3(left, top, TEXT_Z_M)
	var plate: Node3D = label.get_node("Plate") as Node3D
	plate.position = Vector3(width * 0.5, -height * 0.5, PLATE_Z_M - TEXT_Z_M)
	plate.scale = Vector3(width + PLATE_PAD_M * 2.0, height + PLATE_PAD_M * 2.0, HubIcon.THICK_M)
	return height


## Writes `text` on one-line `label` with its left edge at `left` and its middle at `y`.
static func put(label: Label3D, text: String, left: float, y: float, screen: Dictionary) -> void:
	label.visible = true
	_set_text(label, text)
	var across: float = width(text, screen, label.font_size)
	label.position = Vector3(left + across * 0.5, y, TEXT_Z_M)
	var plate: Node3D = label.get_node("Plate") as Node3D
	plate.position = Vector3(0.0, 0.0, PLATE_Z_M - TEXT_Z_M)
	plate.scale = Vector3(across + PLATE_PAD_M * 2.0, line_m(screen, label.font_size) + PLATE_PAD_M * 2.0, HubIcon.THICK_M)


## How tall `text` wraps `width` metres wide at `font_size`, one line at
## least: what `wrapped` gives, without touching a label, so the card can
## measure what it gives up before it lays anything (#2405).
static func height_of(text: String, width: float, screen: Dictionary, font_size: int) -> float:
	var pixel: float = screen["pixel_size"]
	# Rounded as `Label3D.width` stores it, so a line breaks here where it breaks on the label.
	var across: float = PackedFloat32Array([width / pixel])[0]
	var key: String = "%s|%s|%s" % [across, font_size, text]
	var height: float = _heights.get(key, -1.0)
	if height < 0.0:
		if _heights.size() >= MOST_HEIGHTS:
			_heights.clear()
		height = ThemeDB.fallback_font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, across,
			font_size, -1, WRAP_FLAGS).y
		_heights[key] = height
	return maxf(height * pixel, line_m(screen, font_size))


## How wide `text` is at `font_size`, metres.
static func width(text: String, screen: Dictionary, font_size: int) -> float:
	var key: String = "%s|%s" % [font_size, text]
	var across: float = _widths.get(key, -1.0)
	if across < 0.0:
		if _widths.size() >= MOST_HEIGHTS:
			_widths.clear()
		across = ThemeDB.fallback_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		_widths[key] = across
	return across * float(screen["pixel_size"])


## One line at `font_size`, metres.
static func line_m(screen: Dictionary, font_size: int) -> float:
	return ThemeDB.fallback_font.get_height(font_size) * float(screen["pixel_size"])


static func _set_text(label: Label3D, text: String) -> void:
	if label.text != text:
		label.text = text  # Label3D rebuilds its glyphs on every assignment.
		texts_set += 1
