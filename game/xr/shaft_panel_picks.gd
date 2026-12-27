class_name ShaftPanelPicks
extends Node3D

## The strip on top of one shaft's card on a co-op team's panel (#2921, #3155,
## RUN-1, MP-1): "Your vote" over the shaft this pilot voted for, and once the
## team's shaft is taken, how: the number of votes, or that equal votes were
## drawn by lot (decision record 0024).
##
## Its words, size, colours and how long a taken shaft shows are in the `picks`
## block of `res://xr/shaft_panel.json` (ARC-4), beside those of the votes on
## the cards and the seconds left (`ShaftPanelVotes`); this class checks them all.
## It shows what the `ShaftPanelModel` holds (`note`, `noted`) and reads no run.
## It never moves (CMF-3, CMF-8), and draws as the cards do: unshaded, without
## the depth test, over the fade.

const VOTES: String = "{votes}"
const NUMBER: String = "{number}"
const PILOTS: String = "{pilots}"
const SECONDS: String = "{seconds}"
## Each text and the mark it must hold, "" for none.
const TEXT_MARKS: Dictionary[String, String] = {
	"own_text": "", "taken_one_text": "", "taken_many_text": VOTES, "lot_text": "", "chip_text": NUMBER,
	"row_text": PILOTS, "seconds_text": SECONDS,
}
const COLOR_KEYS: Array[String] = ["text_color", "strip_color", "chip_color", "chip_text_color",
	"own_chip_color", "own_chip_text_color", "seconds_color"]
const RANGES: Dictionary[String, Array] = {
	"font_size": [16.0, 64.0],
	"strip_height_m": [0.02, 0.09],
	"taken_seconds": [0.0, 10.0],
	"chip_font_size": [16.0, 64.0],
	"chip_step_m": [0.02, 0.2],
	"seconds_font_size": [16.0, 128.0],
}
## Places and sizes: how many numbers each has, and the least and most of any.
const PLACES: Dictionary[String, Array] = {
	"chip_size_m": [2, 0.01, 0.2],
	"chip_position_m": [2, -0.6, 0.6],
	"seconds_position_m": [3, -3.0, 1.0],
}

## Matches the shipped file.
const FALLBACK: Dictionary = {
	"own_text": "Your vote",
	"taken_one_text": "Taken: 1 vote",
	"taken_many_text": "Taken: {votes} votes",
	"lot_text": "Tie: drawn by lot",
	"chip_text": "P{number}",
	"row_text": "votes: {pilots}",
	"seconds_text": "{seconds} s left",
	"font_size": 40.0,
	"strip_height_m": 0.06,
	"taken_seconds": 1.5,
	"text_color": Color(1.0, 0.85, 0.3),
	"strip_color": Color(0.1, 0.3, 0.14),
	"chip_font_size": 38.0,
	"chip_size_m": Vector2(0.07, 0.054),
	"chip_step_m": 0.058,
	"chip_position_m": Vector2(-0.157, -0.032),
	"chip_color": Color(0.24, 0.28, 0.36),
	"chip_text_color": Color(0.85, 0.95, 1.0),
	"own_chip_color": Color(1.0, 0.85, 0.3),
	"own_chip_text_color": Color(0.05, 0.05, 0.06),
	"seconds_font_size": 48.0,
	"seconds_position_m": Vector3(0.42, 0.3, -1.5),
	"seconds_color": Color(0.85, 0.95, 1.0),
}

var _look: Dictionary
var _strip: MeshInstance3D
var _words: Label3D


## `look` as `parse` gives it; the strip is `width_m` wide.
func _init(look: Dictionary, width_m: float, pixel_size: float) -> void:
	name = "Picks"
	_look = look
	var box: BoxMesh = BoxMesh.new()
	box.size = Vector3(width_m, float(look["strip_height_m"]), 0.002)
	_strip = MeshInstance3D.new()
	_strip.name = "Strip"
	_strip.mesh = box
	_strip.position = Vector3(0.0, float(look["strip_height_m"]) * 0.5, -0.01)
	_strip.material_override = ShaftPanelCard.flat_material(look["strip_color"])
	_strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_strip)
	_words = ShaftPanelWords.label("Words", float(look["font_size"]), pixel_size, HORIZONTAL_ALIGNMENT_CENTER)
	add_child(_words)
	visible = false


## Shows `note` with the strip's lower edge at `at`, a card's top; "" hides it.
func show_note(note: String, at: Vector3) -> void:
	visible = note != ""
	if not visible:
		return
	position = at
	ShaftPanelWords.put(_words, note, Vector3(0.0, float(_look["strip_height_m"]) * 0.5, 0.0), _look["text_color"])


## The shown words, "" while hidden; for tests and checks.
func text() -> String:
	return _words.text if visible else ""


## The words' box and the strip's, in the panel's space; for tests.
func boxes() -> Array[Rect2]:
	var words: Rect2 = ShaftPanelWords.box(_words)
	var size: Vector3 = (_strip.mesh as BoxMesh).size
	var strip: Rect2 = Rect2(_strip.position.x - size.x * 0.5, _strip.position.y - size.y * 0.5, size.x, size.y)
	var at: Vector2 = Vector2(position.x, position.y)
	return [Rect2(words.position + at, words.size), Rect2(strip.position + at, strip.size)]


## How the team's shaft was taken: with `votes` votes, or by lot when `tied`; ""
## when neither is known.
static func taken_text(look: Dictionary, votes: int, tied: bool) -> String:
	if tied:
		return look["lot_text"]
	if votes <= 0:
		return ""
	return look["taken_one_text"] if votes == 1 else str(look["taken_many_text"]).replace(VOTES, str(votes))


## The `picks` block `value` with colours as `Color`, places as vectors and
## numbers as floats, or a dictionary holding only `"error"`, naming the field.
static func parse(value: Variant) -> Dictionary:
	if not value is Dictionary:
		return {"error": "\"picks\" must be an object"}
	var data: Dictionary = value
	for key: Variant in data:
		if not FALLBACK.has(key):
			return {"error": "unknown key picks.%s" % str(key)}
	var parsed: Dictionary = {}
	for key: String in TEXT_MARKS:
		if not data.get(key) is String or str(data[key]).strip_edges() == "":
			return {"error": "picks.%s must be a text that is not empty" % key}
		var mark: String = TEXT_MARKS[key]
		if mark != "" and not str(data[key]).contains(mark):
			return {"error": "picks.%s must hold %s" % [key, mark]}
		parsed[key] = data[key]
	for key: String in RANGES:
		var bounds: Array = RANGES[key]
		var number: Array = _numbers([data.get(key)], 1, bounds[0], bounds[1])
		if number.is_empty():
			return {"error": "picks.%s must be a number within %s..%s" % [key, bounds[0], bounds[1]]}
		parsed[key] = number[0]
	for key: String in PLACES:
		var bounds: Array = PLACES[key]
		var parts: Array = _numbers(data.get(key), bounds[0], bounds[1], bounds[2])
		if parts.is_empty():
			return {"error": "picks.%s must be %d numbers, each within %s..%s" % [key, bounds[0], bounds[1], bounds[2]]}
		parsed[key] = Vector2(parts[0], parts[1]) if parts.size() == 2 else Vector3(parts[0], parts[1], parts[2])
	for key: String in COLOR_KEYS:
		var parts: Array = _numbers(data.get(key), 3, 0.0, 1.0)
		if parts.is_empty():
			return {"error": "picks.%s must be [red, green, blue], each within 0..1" % key}
		parsed[key] = Color(parts[0], parts[1], parts[2])
	return parsed


## The `count` numbers of `value` as floats, or none when it is not exactly that many within the bounds.
static func _numbers(value: Variant, count: int, least: float, most: float) -> Array:
	if not value is Array or (value as Array).size() != count:
		return []
	var numbers: Array = []
	for part: Variant in value:
		if typeof(part) != TYPE_FLOAT and typeof(part) != TYPE_INT:  # A bool must not pass as 0 or 1.
			return []
		if float(part) < least or float(part) > most:
			return []
		numbers.append(float(part))
	return numbers
