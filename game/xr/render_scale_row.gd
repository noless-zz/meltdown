class_name RenderScaleRow
extends RefCounted

## One headset model's own bounds in `render_scale.json` (#2655, PLT-3, ARC-4):
##
##     {"name": "Quest 3S", "reported_as": ["Quest 3S", "panther"],
##      "floor": 0.8, "ceiling": 0.85}
##
## `reported_as` lists every name the headset may give itself
## (`RenderScaleHeadset`); one exact match is enough, whatever the case, so
## "Quest 3" never picks the "Quest 3S" row. The floor may not go below
## `LOWEST_FLOOR`, the owner's choice for his own headset (#1614).

const KEYS: Array[String] = ["name", "reported_as", "floor", "ceiling"]
const LOWEST_FLOOR: float = 0.8

var name: String = ""
var reported_as: PackedStringArray = PackedStringArray()
var floor_scale: float = LOWEST_FLOOR
var ceiling: float = 1.0
## Why the row was refused, naming the field; "" when it was read.
var error: String = ""


## The row in `value`, one entry of the file's list.
static func read(value: Variant) -> RenderScaleRow:
	var row: RenderScaleRow = RenderScaleRow.new()
	row.error = row._read(value)
	return row


## Whether the headset gives itself one of this row's names.
func matches(reported: PackedStringArray) -> bool:
	for given: String in reported:
		for known: String in reported_as:
			if given.strip_edges().nocasecmp_to(known) == 0:
				return true
	return false


func _read(value: Variant) -> String:
	if typeof(value) != TYPE_DICTIONARY:
		return "a row must be a JSON object"
	var data: Dictionary = value
	for key: Variant in data:
		if not KEYS.has(str(key)):
			return "unknown key \"%s\"" % str(key)
	for key: String in KEYS:
		if not data.has(key):
			return "missing key \"%s\"" % key
	if typeof(data["name"]) != TYPE_STRING or data["name"] == "":
		return "\"name\" must be a text"
	# Read first, so a later refusal can say whose row it is.
	name = data["name"]
	if typeof(data["reported_as"]) != TYPE_ARRAY or (data["reported_as"] as Array).is_empty():
		return "\"reported_as\" must be a list of names"
	for given: Variant in data["reported_as"]:
		if typeof(given) != TYPE_STRING or given == "":
			return "\"reported_as\" must be a list of names"
		reported_as.append(given)
	for key: String in ["floor", "ceiling"]:
		# A bool must not pass as 0 or 1.
		if typeof(data[key]) != TYPE_FLOAT and typeof(data[key]) != TYPE_INT:
			return "\"%s\" must be a number" % key
		var number: float = float(data[key])
		if not (number >= LOWEST_FLOOR and number <= 1.0):
			return "\"%s\" is %s, must be within %s..1.0" % [key, data[key], LOWEST_FLOOR]
	if float(data["ceiling"]) < float(data["floor"]):
		return "\"ceiling\" is %s, below \"floor\" %s" % [data["ceiling"], data["floor"]]
	floor_scale = float(data["floor"])
	ceiling = float(data["ceiling"])
	return ""
