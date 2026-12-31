class_name DevMenuCoverBox
extends RefCounted

## How big a node is for `DevMenuCover` (#3302, CRW-2). A `Label3D` builds its
## letters as the frame ends and knows its box only then: until that it says it is a
## point, or as wide as what it said before. Words aligned left are then a point at
## their left end, and a shaft card's lines, whose left ends stand beside the menu's
## plate, were left to draw over it. So words are measured from their font.
##
## An object of this class remembers each label's box until the words or how they are
## set change, as a menu that stays open asks every frame.

## How `Label3D` breaks lines in each autowrap mode, besides at the words' own line ends.
const WRAP_FLAGS: Dictionary[int, int] = {
	TextServer.AUTOWRAP_OFF: 0,
	TextServer.AUTOWRAP_ARBITRARY: TextServer.BREAK_GRAPHEME_BOUND,
	TextServer.AUTOWRAP_WORD: TextServer.BREAK_WORD_BOUND,
	TextServer.AUTOWRAP_WORD_SMART: TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE,
}

## Labels measured since this object was made, for tests.
var measured: int = 0
## Instance id -> [what the box depends on, the box].
var _known: Dictionary[int, Array] = {}


## The box of `node` in its own space, a label's as it will be drawn this frame.
func of(node: VisualInstance3D) -> AABB:
	var label: Label3D = node as Label3D
	if label == null:
		return node.get_aabb()
	var id: int = label.get_instance_id()
	var now: Array = [label.text, label.font_size, label.pixel_size, label.width, label.autowrap_mode,
		label.horizontal_alignment, label.vertical_alignment, label.offset, label.font]
	var known: Array = _known.get(id, [])
	if known.is_empty() or known[0] != now:
		measured += 1
		known = [now, of_words(label)]
		_known[id] = known
	return known[1]


func forget(id: int) -> void:
	_known.erase(id)


func clear() -> void:
	_known.clear()


## The box the words of `label` take in its own space; empty at its origin without words.
static func of_words(label: Label3D) -> AABB:
	if label.text == "":
		return AABB()
	var font: Font = label.font if label.font != null else ThemeDB.fallback_font
	var wrap: float = label.width if label.autowrap_mode != TextServer.AUTOWRAP_OFF else -1.0
	var pixels: Vector2 = font.get_multiline_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, wrap, label.font_size,
		-1, TextServer.BREAK_MANDATORY | WRAP_FLAGS[label.autowrap_mode])
	var low: Vector2 = Vector2(0.0, -pixels.y * 0.5)
	if label.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER:
		low.x = -pixels.x * 0.5
	elif label.horizontal_alignment == HORIZONTAL_ALIGNMENT_RIGHT:
		low.x = -pixels.x
	if label.vertical_alignment == VERTICAL_ALIGNMENT_TOP:
		low.y = -pixels.y
	elif label.vertical_alignment == VERTICAL_ALIGNMENT_BOTTOM:
		low.y = 0.0
	low = (low + label.offset) * label.pixel_size
	return AABB(Vector3(low.x, low.y, 0.0), Vector3(pixels.x, pixels.y, 0.0) * label.pixel_size)
