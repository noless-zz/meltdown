class_name ShaftPanelWords
extends RefCounted

## The words on a shaft card (#2724, RUN-1, GFX-2): making a label, placing the
## card's name, and measuring where words lie. Split from `ShaftPanelCard` to
## keep it short. Presentation only (ARC-3, MP-2).
##
## A card's name stays on one line, and stays where it is when the pointer
## comes: the pointed card's mark ("> ") goes before the name instead of moving
## it along. It is one label all the same, so a pointed card draws no more than
## another. Nothing cuts or shrinks a name too wide for its card;
## `test_shaft_panel_words.gd` refuses it.

## Over the plate, the look and the gauges.
const SORTING_OFFSET: float = 0.6
## How `Label3D.AUTOWRAP_WORD_SMART` breaks lines.
const WRAP_FLAGS: int = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE


## A label drawn over the fade quad without depth test, like the panel's words.
static func label(label_name: String, font_size: float, pixel_size: float, align: HorizontalAlignment) -> Label3D:
	var made: Label3D = Label3D.new()
	made.name = label_name
	made.pixel_size = pixel_size
	made.font_size = roundi(font_size)
	made.outline_size = 0
	made.shaded = false
	made.double_sided = false
	made.horizontal_alignment = align
	made.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	made.no_depth_test = true
	made.render_priority = DestroyedScreen.RENDER_PRIORITY
	made.sorting_offset = SORTING_OFFSET
	return made


static func put(on: Label3D, text: String, at: Vector3, color: Color) -> void:
	if on.text != text:  # Label3D rebuilds its glyphs on every text assignment.
		on.text = text
	on.position = at
	on.modulate = color
	on.visible = true


## Writes `shaft_name` on one line, centred on `at` whether or not `mark` stands before it.
static func put_name(on: Label3D, mark: String, shaft_name: String, at: Vector3, color: Color) -> void:
	on.autowrap_mode = TextServer.AUTOWRAP_OFF
	var before_m: float = 0.0
	if mark != "":
		before_m = width_m(on, mark + shaft_name) - width_m(on, shaft_name)
	put(on, mark + shaft_name, at + Vector3.LEFT * before_m * 0.5, color)


## How wide `text` is on one line of `on`, in metres.
static func width_m(on: Label3D, text: String) -> float:
	return _font(on).get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, on.font_size).x * on.pixel_size


## How tall one line of `on` is, in metres, as `box` measures it.
static func height_m(on: Label3D) -> float:
	return _font(on).get_height(on.font_size) * on.pixel_size


## The box the words of `on` take in its parent's space, wrapped as it wraps
## them. Measured from the font: a Label3D knows its own box only once drawn.
static func box(on: Label3D) -> Rect2:
	var pixels: Vector2 = _font(on).get_string_size(on.text, HORIZONTAL_ALIGNMENT_LEFT, -1, on.font_size)
	if on.autowrap_mode != TextServer.AUTOWRAP_OFF:
		pixels = _font(on).get_multiline_string_size(on.text, HORIZONTAL_ALIGNMENT_LEFT, on.width, on.font_size, -1,
			WRAP_FLAGS)
	var size: Vector2 = pixels * on.pixel_size
	var left: float = on.position.x
	if on.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER:
		left -= size.x * 0.5
	elif on.horizontal_alignment == HORIZONTAL_ALIGNMENT_RIGHT:
		left -= size.x
	return Rect2(Vector2(left, on.position.y - size.y * 0.5), size)


## The first two shown words of `card` that lie over each other, or "".
static func overlap(card: Node) -> String:
	var shown: Array[Label3D] = []
	for child: Node in card.get_children():
		var word: Label3D = child as Label3D
		if word == null or not word.visible or word.text == "":
			continue
		for other: Label3D in shown:
			if box(word).intersects(box(other)):
				return "\"%s\" and \"%s\" overlap" % [other.text, word.text]
		shown.append(word)
	return ""


static func _font(on: Label3D) -> Font:
	return on.font if on.font != null else ThemeDB.fallback_font
