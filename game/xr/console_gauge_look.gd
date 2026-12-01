class_name ConsoleGaugeLook
extends RefCounted

## The console look data for hull, shield and energy (#1685, GFX-2, ARC-4):
## one `ConsoleGaugeStyle` per gauge, read from `res://xr/console_gauge_look.json`.
## The owner could not tell the three apart at a glance when they differed
## only by colour (playtest #1653), so the file is rejected unless every gauge
## has its own shape and its own icon. The cockpit files keep where each
## instrument sits; how it looks is here. A rejected file keeps the defaults
## below and names the problem in `error`. View only (ARC-3).

const DEFAULT_FILE: String = "res://xr/console_gauge_look.json"
## The gauges the file must cover.
const GAUGES: Array[String] = [ShipGauges.HULL, ShipGauges.SHIELD, ShipGauges.ENERGY]

## By gauge name.
var styles: Dictionary[String, ConsoleGaugeStyle] = {}
## Set when the file was rejected; empty otherwise.
var error: String = ""


func _init() -> void:
	var shapes: Array[String] = ConsoleGaugeStyle.SHAPES
	for index: int in GAUGES.size():
		var style: ConsoleGaugeStyle = ConsoleGaugeStyle.new()
		style.gauge = GAUGES[index]
		style.shape = shapes[index]
		style.icon_parts = [Rect2(Vector2.ZERO, Vector2(0.2 + 0.3 * index, 0.8))]
		style.icon_turns = [0.0]
		styles[GAUGES[index]] = style


## The style for `gauge`; a gauge the file does not cover gets a plain bar.
func style_for(gauge: String) -> ConsoleGaugeStyle:
	return styles[gauge] if styles.has(gauge) else ConsoleGaugeStyle.new()


static func load_file(path: String = DEFAULT_FILE) -> ConsoleGaugeLook:
	if not FileAccess.file_exists(path):
		return _rejected("no file at %s" % path)
	return parse_json(FileAccess.get_file_as_string(path))


static func parse_json(text: String) -> ConsoleGaugeLook:
	var json: JSON = JSON.new()
	if json.parse(text) != OK:
		return _rejected("invalid JSON at line %d: %s" % [json.get_error_line(), json.get_error_message()])
	if typeof(json.data) != TYPE_DICTIONARY:
		return _rejected("top level must be a JSON object")
	var data: Dictionary = json.data
	for key: Variant in data:
		if not GAUGES.has(str(key)):
			return _rejected("unknown gauge \"%s\"" % str(key))
	var found: Dictionary[String, ConsoleGaugeStyle] = {}
	for gauge: String in GAUGES:
		if not data.has(gauge):
			return _rejected("%s is missing" % gauge)
		var parsed: Variant = ConsoleGaugeStyle.parse(gauge, data[gauge])
		if parsed is String:
			return _rejected(parsed)
		var style: ConsoleGaugeStyle = parsed
		for other: ConsoleGaugeStyle in found.values():
			if other.shape == style.shape:
				return _rejected("%s and %s share the shape \"%s\"" % [other.gauge, gauge, style.shape])
			if other.icon_key() == style.icon_key():
				return _rejected("%s and %s share an icon" % [other.gauge, gauge])
		found[gauge] = style
	var look: ConsoleGaugeLook = ConsoleGaugeLook.new()
	look.styles = found
	return look


static func _rejected(message: String) -> ConsoleGaugeLook:
	var look: ConsoleGaugeLook = ConsoleGaugeLook.new()
	look.error = message
	return look
