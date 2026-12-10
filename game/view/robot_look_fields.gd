class_name RobotLookFields
extends RefCounted

## Field checks shared by `RobotLook` and the pieces it delegates to
## (`RobotSkin`, `RobotFinish`). Split from `RobotLook` (#2067) so the look
## parser keeps room under the 300-line limit for skin follow-ups; `RobotLook`
## extends this, so `RobotLook.SHAPES`, `RobotLook._color` and the rest still
## resolve for every caller.

const SHAPES: Array[String] = ["sphere", "box", "capsule", "prism", "cylinder", "cone", "torus"]


## Numbers of `value` checked against `ranges`; every key in `required` is needed.
static func _parse_numbers(field: String, value: Variant, ranges: Dictionary, required: Array[String]) -> Dictionary:
	if typeof(value) != TYPE_DICTIONARY:
		return _rejected("\"%s\" must be an object" % field)
	var data: Dictionary = value
	var out: Dictionary = {}
	for key: Variant in data:
		if typeof(key) != TYPE_STRING or not ranges.has(key):
			return _rejected("\"%s\" has unknown key \"%s\"" % [field, str(key)])
		var error: String = _number("%s.%s" % [field, key], data[key], ranges[key])
		if error != "":
			return _rejected(error)
		out[key] = float(data[key])
	for key: String in required:
		if not out.has(key):
			return _rejected("\"%s\" is missing key \"%s\"" % [field, key])
	return out


static func _shape(field: String, value: Variant) -> String:
	if typeof(value) != TYPE_STRING or not SHAPES.has(value):
		return "\"%s\" is %s, must be one of %s" % [field, JSON.stringify(value), ", ".join(PackedStringArray(SHAPES))]
	return ""


static func _number(field: String, value: Variant, limits: Array) -> String:
	# A bool must not pass as 0 or 1.
	if typeof(value) != TYPE_FLOAT and typeof(value) != TYPE_INT:
		return "\"%s\" must be a number" % field
	if float(value) < float(limits[0]) or float(value) > float(limits[1]):
		return "\"%s\" is %s, must be within %s..%s" % [field, value, limits[0], limits[1]]
	return ""


static func _vector(field: String, value: Variant, limits: Array) -> String:
	if typeof(value) != TYPE_ARRAY or (value as Array).size() != 3:
		return "\"%s\" must be [x, y, z]" % field
	for part: Variant in value:
		var error: String = _number(field, part, limits)
		if error != "":
			return error
	return ""


static func _color(field: String, value: Variant) -> String:
	if typeof(value) != TYPE_ARRAY or (value as Array).size() != 3:
		return "\"%s\" must be [red, green, blue]" % field
	for part: Variant in value:
		if typeof(part) != TYPE_FLOAT and typeof(part) != TYPE_INT:
			return "\"%s\" must hold numbers" % field
		if float(part) < 0.0 or float(part) > 1.0:
			return "\"%s\" has %s, must be within 0..1" % [field, part]
	return ""


static func _to_color(value: Array) -> Color:
	return Color(float(value[0]), float(value[1]), float(value[2]))


static func _to_vector(value: Array) -> Vector3:
	return Vector3(float(value[0]), float(value[1]), float(value[2]))


static func _rejected(message: String) -> Dictionary:
	return {"error": message}
