class_name ShaftPanelPicks
extends Node3D

## Who picked, on the shaft panel of a co-op team (#2921, RUN-1, MP-1): a strip
## on top of one shaft's card, saying that this pilot's pick waits for the host,
## or whose pick was taken: "You picked this", "Pilot 2 picked this". Every
## lobby name is "Pilot" today, so another pilot is named by number, counted
## from the host's 1 as in the lobby.
##
## Words, size, colours and how long a taken pick shows are the `picks` block of
## `res://xr/shaft_panel.json` (ARC-4). It shows what the `ShaftPanelModel` holds
## (`note`, `noted`) and reads no run. It never moves (CMF-3, CMF-8), and draws
## as the cards do: unshaded, without the depth test, over the fade.

const TEXT_KEYS: Array[String] = ["waiting_text", "taken_text", "you_text", "pilot_text"]
const COLOR_KEYS: Array[String] = ["text_color", "strip_color"]
const RANGES: Dictionary[String, Array] = {
	"font_size": [16.0, 64.0],
	"strip_height_m": [0.02, 0.09],
	"taken_seconds": [0.0, 10.0],
}
const WHO: String = "{who}"
const NUMBER: String = "{number}"

## Matches the shipped file.
const FALLBACK: Dictionary = {
	"waiting_text": "Waiting for the host",
	"taken_text": "{who} picked this",
	"you_text": "You",
	"pilot_text": "Pilot {number}",
	"font_size": 40.0,
	"strip_height_m": 0.06,
	"taken_seconds": 1.5,
	"text_color": Color(1.0, 0.85, 0.3),
	"strip_color": Color(0.1, 0.3, 0.14),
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


## What the panel says of a pick by `ship` that was taken, on the headset that flies `own_ship`.
static func taken_text(look: Dictionary, ship: int, own_ship: int) -> String:
	var who: String = look["you_text"] if ship == own_ship \
		else str(look["pilot_text"]).replace(NUMBER, str(ship + 1))
	return str(look["taken_text"]).replace(WHO, who)


## The `picks` block `value` with colours as `Color` and numbers as floats, or a
## dictionary holding only `"error"`, naming the field.
static func parse(value: Variant) -> Dictionary:
	if not value is Dictionary:
		return {"error": "\"picks\" must be an object"}
	var data: Dictionary = value
	for key: Variant in data:
		if not FALLBACK.has(key):
			return {"error": "unknown key picks.%s" % str(key)}
	var parsed: Dictionary = {}
	for key: String in TEXT_KEYS:
		if not data.get(key) is String or str(data[key]).strip_edges() == "":
			return {"error": "picks.%s must be a text that is not empty" % key}
		parsed[key] = data[key]
	if not str(data["taken_text"]).contains(WHO) or not str(data["pilot_text"]).contains(NUMBER):
		return {"error": "picks.taken_text must hold %s and picks.pilot_text %s" % [WHO, NUMBER]}
	for key: String in RANGES:
		var number: Variant = data.get(key)
		if typeof(number) != TYPE_FLOAT and typeof(number) != TYPE_INT:  # A bool must not pass as 0 or 1.
			return {"error": "picks.%s must be a number" % key}
		var bounds: Array = RANGES[key]
		if float(number) < float(bounds[0]) or float(number) > float(bounds[1]):
			return {"error": "picks.%s is %s, must be within %s..%s" % [key, number, bounds[0], bounds[1]]}
		parsed[key] = float(number)
	for key: String in COLOR_KEYS:
		var parts: Array = ShaftPanelLook._three_numbers(data.get(key))
		if parts.is_empty() or parts.min() < 0.0 or parts.max() > 1.0:
			return {"error": "picks.%s must be [red, green, blue], each within 0..1" % key}
		parsed[key] = Color(parts[0], parts[1], parts[2])
	return parsed
