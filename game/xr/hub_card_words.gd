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
## How many texts were shaped to learn how tall they wrap, for the tests (#2509).
static var texts_shaped: int = 0
## Wrapped heights in font pixels by width and size, then line; one-line widths
## by size, then text; and the font's line heights by size (#2509): a card
## measures its words as it finds what to give up, then again as it lays them.
## The font does not change while the game runs.
static var _heights: Dictionary = {}
static var _widths: Dictionary = {}
static var _lines: Dictionary[int, float] = {}
## Each letter's width in font pixels by size, then letter (NAN for one the font
## lacks), and each line's `span` by size, then line.
static var _letters: Dictionary = {}
static var _spans: Dictionary = {}
const SPACE: int = 32
## How far shaped letters may stand from their widths' sum, as a share of the line.
const LETTERS_SPARE: float = 0.015
## Texts kept at one width and size before they are dropped and measured again.
const MOST_KEPT: int = 2048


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
	var plate: Node3D = label.get_child(0) as Node3D  # Its plate (`label`).
	plate.position = Vector3(width * 0.5, -height * 0.5, PLATE_Z_M - TEXT_Z_M)
	plate.scale = Vector3(width + PLATE_PAD_M * 2.0, height + PLATE_PAD_M * 2.0, HubIcon.THICK_M)
	return height


## Writes `text` on one-line `label` with its left edge at `left` and its middle at `y`.
static func put(label: Label3D, text: String, left: float, y: float, screen: Dictionary) -> void:
	label.visible = true
	_set_text(label, text)
	var across: float = width(text, screen, label.font_size)
	label.position = Vector3(left + across * 0.5, y, TEXT_Z_M)
	var plate: Node3D = label.get_child(0) as Node3D  # Its plate (`label`).
	plate.position = Vector3(0.0, 0.0, PLATE_Z_M - TEXT_Z_M)
	plate.scale = Vector3(across + PLATE_PAD_M * 2.0, line_m(screen, label.font_size) + PLATE_PAD_M * 2.0, HubIcon.THICK_M)


## How tall `text` wraps `width` metres wide at `font_size`, one line at
## least: what `wrapped` gives, without touching a label, so the card can
## measure what it gives up before it lays anything (#2405). Each of its own
## lines is measured once and kept, so a comparison less its last line is not
## shaped again (#2509).
static func height_of(text: String, width: float, screen: Dictionary, font_size: int) -> float:
	# A Vector2 rounds as `Label3D.width` stores it, so a line breaks here where it breaks on the label.
	var across: float = Vector2(width / float(screen["pixel_size"]), 0.0).x
	var known: Dictionary = _heights.get_or_add(Vector2(across, font_size), {})
	var height: float = 0.0
	for line: String in _own_lines(text):
		var tall: float = known.get(line, -1.0)
		if tall < 0.0:
			if known.size() >= MOST_KEPT:
				known.clear()
			tall = _line_height(line, across, font_size)
			known[line] = tall
		height += tall
	return maxf(height * float(screen["pixel_size"]), line_m(screen, font_size))


## The least `height_of` can give: one line for each of `text`'s own lines,
## two for one whose letters are wider than the line together. It shapes nothing.
static func least_height_of(text: String, width: float, screen: Dictionary, font_size: int) -> float:
	var across: float = width / float(screen["pixel_size"])
	var lines: int = 0
	for line: String in _own_lines(text):
		lines += 2 if span(line, font_size).x > across * (1.0 + LETTERS_SPARE) else 1
	return line_m(screen, font_size) * lines


## `text`'s own lines; a break at its very end starts none, as the font has it.
static func _own_lines(text: String) -> PackedStringArray:
	return text.trim_suffix("\n").split("\n")


## How tall `line`, with no line break of its own, wraps `across` font pixels
## wide, in font pixels. Shaping a card's words was most of what a new card cost
## (#2509), so the letters' widths tell where they can: all in one line, or
## surely past it and in two, since the first of two lines is at most the
## longest word short of full. Only a line too close to call is shaped.
static func _line_height(line: String, across: float, font_size: int) -> float:
	var letters: Vector2 = span(line, font_size)
	var most: Vector2 = letters * (1.0 + LETTERS_SPARE)
	if most.x <= across:
		return ThemeDB.fallback_font.get_height(font_size)
	if letters.x > across * (1.0 + LETTERS_SPARE) and most.x <= across * 2.0 - most.y:
		return ThemeDB.fallback_font.get_height(font_size) * 2.0
	texts_shaped += 1
	return ThemeDB.fallback_font.get_multiline_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, across, font_size, -1,
		WRAP_FLAGS).y


## The letters of `line` side by side (x) and those of its longest word (y), in
## font pixels; NAN when the font lacks one of them (another font's letter may be
## of any size): no comparison with NAN holds, so such a line is always shaped.
static func span(line: String, font_size: int) -> Vector2:
	var known: Dictionary = _spans.get_or_add(font_size, {})
	if known.has(line):
		return known[line]
	if known.size() >= MOST_KEPT:
		known.clear()
	var font: Font = ThemeDB.fallback_font
	var widths: Dictionary = _letters.get_or_add(font_size, {})
	var all: float = 0.0
	var word: float = 0.0
	var longest: float = 0.0
	for letter: int in line.to_utf32_buffer().to_int32_array():
		if not widths.has(letter):
			widths[letter] = font.get_char_size(letter, font_size).x if font.has_char(letter) else NAN
		var wide: float = widths[letter]
		all += wide
		word = 0.0 if letter == SPACE else word + wide
		longest = maxf(longest, word)
	known[line] = Vector2(all, longest)
	return known[line]


## How wide `text` is at `font_size`, metres.
static func width(text: String, screen: Dictionary, font_size: int) -> float:
	var known: Dictionary = _widths.get_or_add(font_size, {})
	var across: float = known.get(text, -1.0)
	if across < 0.0:
		if known.size() >= MOST_KEPT:
			known.clear()
		across = ThemeDB.fallback_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		known[text] = across
	return across * float(screen["pixel_size"])


## One line at `font_size`, metres.
static func line_m(screen: Dictionary, font_size: int) -> float:
	if not _lines.has(font_size):
		_lines[font_size] = ThemeDB.fallback_font.get_height(font_size)
	return _lines[font_size] * float(screen["pixel_size"])


static func _set_text(label: Label3D, text: String) -> void:
	if label.text != text:
		label.text = text  # Label3D rebuilds its glyphs on every assignment.
		texts_set += 1
