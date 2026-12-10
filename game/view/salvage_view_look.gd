class_name SalvageViewLook
extends Node3D

## Reads the text of `res://view/salvage_look.json` for `SalvageView`. Split from
## the view (#2067) so the drawing keeps room under the 300-line limit for skin
## follow-ups; `SalvageView` extends this, so `SalvageView.parse_look`,
## `SalvageView.SHAPES` and the other look constants still resolve for every
## caller. Static only: it holds no state of its own.

const SHAPES: Array[String] = ["sphere", "box", "capsule", "prism", "cylinder", "torus"]
## Keys of one look entry.
const ENTRY_KEYS: Array[String] = ["shape", "scale", "emission_color"]
const MODEL_KEY: String = "model"
## Keys of the file's top level.
const TOP_KEYS: Array[String] = ["default", "parts"]
## Size relative to `SalvageItem.RADIUS`, inclusive.
const SCALE_RANGE: Array[float] = [0.25, 4.0]


## Parses the text of a look file: `{"default": <entry>, "parts": {<id>:
## <entry>, ...}}`, where an entry is `{"shape": one of SHAPES, "scale":
## number, "emission_color": [r, g, b]}`. Returns `{"default": <look>,
## "parts": {<id>: <look>}}` with the colour as a `Color`, or a dictionary
## holding only `"error"`, which names the field.
static func parse_look(text: String) -> Dictionary:
	var json: JSON = JSON.new()
	if json.parse(text) != OK:
		return _rejected("invalid JSON at line %d: %s" % [json.get_error_line(), json.get_error_message()])
	if typeof(json.data) != TYPE_DICTIONARY:
		return _rejected("top level must be a JSON object")
	var data: Dictionary = json.data
	for key: Variant in data:
		# The ring's entry is `SalvageRing`'s to read (#600).
		if typeof(key) != TYPE_STRING or not (TOP_KEYS.has(key) or key == SalvageRing.LOOK_KEY):
			return _rejected("unknown key \"%s\"" % str(key))
	for key: String in TOP_KEYS:
		if not data.has(key):
			return _rejected("missing key \"%s\"" % key)
	var default_look: Dictionary = _parse_entry("default", data["default"])
	if default_look.has("error"):
		return default_look
	if typeof(data["parts"]) != TYPE_DICTIONARY:
		return _rejected("key \"parts\" must be an object of part id to look")
	var parts: Dictionary = {}
	var given: Dictionary = data["parts"]
	for id: Variant in given:
		var look: Dictionary = _parse_entry("parts.%s" % str(id), given[id])
		if look.has("error"):
			return look
		parts[str(id)] = look
	return {"default": default_look, "parts": parts}


static func _parse_entry(field: String, entry: Variant) -> Dictionary:
	if typeof(entry) != TYPE_DICTIONARY:
		return _rejected("\"%s\" must be an object" % field)
	var data: Dictionary = entry
	for key: Variant in data:
		if typeof(key) != TYPE_STRING or not (ENTRY_KEYS.has(key) or key == MODEL_KEY):
			return _rejected("\"%s\" has unknown key \"%s\"" % [field, str(key)])
	for key: String in ENTRY_KEYS:
		if not data.has(key):
			return _rejected("\"%s\" is missing key \"%s\"" % [field, key])
	if typeof(data["shape"]) != TYPE_STRING or not SHAPES.has(data["shape"]):
		return _rejected("\"%s.shape\" is %s, must be one of %s" % [field, JSON.stringify(data["shape"]), ", ".join(PackedStringArray(SHAPES))])
	var scale: Variant = data["scale"]
	# A bool must not pass as 0 or 1.
	if typeof(scale) != TYPE_FLOAT and typeof(scale) != TYPE_INT:
		return _rejected("\"%s.scale\" must be a number" % field)
	if float(scale) < SCALE_RANGE[0] or float(scale) > SCALE_RANGE[1]:
		return _rejected("\"%s.scale\" is %s, must be within %s..%s" % [field, scale, SCALE_RANGE[0], SCALE_RANGE[1]])
	var parts: Variant = data["emission_color"]
	if typeof(parts) != TYPE_ARRAY or (parts as Array).size() != 3:
		return _rejected("\"%s.emission_color\" must be [red, green, blue]" % field)
	for part: Variant in parts:
		if typeof(part) != TYPE_FLOAT and typeof(part) != TYPE_INT:
			return _rejected("\"%s.emission_color\" must hold numbers" % field)
		if float(part) < 0.0 or float(part) > 1.0:
			return _rejected("\"%s.emission_color\" has %s, must be within 0..1" % [field, part])
	var model: Dictionary = {}
	if data.has(MODEL_KEY):
		model = PickupModel.parse("%s.%s" % [field, MODEL_KEY], data[MODEL_KEY])
		if model.has("error"):
			return model
	return {
		"shape": data["shape"],
		"scale": float(scale),
		"emission_color": Color(float(parts[0]), float(parts[1]), float(parts[2])),
		MODEL_KEY: model,
	}


static func _rejected(message: String) -> Dictionary:
	return {"error": message}
