class_name ControllerAnchorsData
extends RefCounted

## Reads `res://xr/controller_anchors.json` into a `ControllerAnchors` (#652,
## ARC-4). Split from `ControllerAnchors` (#1860) when that file reached 300
## lines; the keys are described there. View only (ARC-3).

## Optional number keys and the range each must lie in.
const OPTIONAL_NUMBERS: Dictionary = {
	ControllerAnchors.MIN_APART_KEY: ControllerAnchors.MIN_APART_RANGE_M,
	ControllerAnchors.MAX_OFF_KEY: ControllerAnchors.MAX_OFF_RANGE_M,
}


## Fills `anchors` from a parsed data file; returns what is wrong, or "".
static func fill(anchors: ControllerAnchors, data: Dictionary) -> String:
	for key: Variant in data:
		if not ControllerAnchors.TOP_KEYS.has(str(key)) and str(key) != ControllerAnchors.GRIPPED_REST_KEY \
				and not OPTIONAL_NUMBERS.has(str(key)):
			return "unknown key \"%s\"" % str(key)
	for key: String in ControllerAnchors.TOP_KEYS:
		if not data.has(key):
			return "missing key \"%s\"" % key
	anchors.runtime_default_profile = str(data["runtime_default_profile"])
	if typeof(data["node_names"]) != TYPE_DICTIONARY or typeof(data["profiles"]) != TYPE_DICTIONARY:
		return "\"node_names\" and \"profiles\" must be objects"
	var names: Dictionary = data["node_names"]
	for component: String in ControllerAnchors.COMPONENTS:
		if not names.has(component) or typeof(names[component]) != TYPE_ARRAY:
			return "node_names is missing component \"%s\"" % component
		var list: Array[String] = []
		for entry: Variant in names[component]:
			list.append(str(entry).to_lower())
		anchors.node_names[component] = list
	var problem: String = _read_profiles(anchors, data["profiles"])
	if problem != "":
		return problem
	if not anchors.profiles.has(anchors.runtime_default_profile):
		return "runtime_default_profile \"%s\" has no table" % anchors.runtime_default_profile
	for key: String in OPTIONAL_NUMBERS:
		if not data.has(key):
			continue
		var value: Variant = data[key]
		var bounds: Array[float] = OPTIONAL_NUMBERS[key]
		if (typeof(value) != TYPE_FLOAT and typeof(value) != TYPE_INT) or float(value) < bounds[0] \
				or float(value) > bounds[1]:
			return "\"%s\" must be a number within %s" % [key, bounds]
		anchors.set(key, float(value))
	if data.has(ControllerAnchors.GRIPPED_REST_KEY):
		return _read_gripped_rest(anchors, data[ControllerAnchors.GRIPPED_REST_KEY])
	return ""


static func _read_profiles(anchors: ControllerAnchors, tables: Dictionary) -> String:
	for profile: Variant in tables:
		if typeof(tables[profile]) != TYPE_DICTIONARY:
			return "profile \"%s\" must be an object" % str(profile)
		var table: Dictionary = tables[profile]
		var points: Dictionary = {}
		for component: String in ControllerAnchors.COMPONENTS:
			if not table.has(component):
				return "profile \"%s\" is missing component \"%s\"" % [str(profile), component]
			var value: Variant = table[component]
			if typeof(value) != TYPE_ARRAY or (value as Array).size() != 3 or not _all_numbers(value):
				return "profile \"%s\" component \"%s\" must be three numbers" % [str(profile), component]
			points[component] = Vector3(float(value[0]), float(value[1]), float(value[2]))
		for component: Variant in table:
			if not ControllerAnchors.COMPONENTS.has(str(component)):
				return "profile \"%s\" has unknown component \"%s\"" % [str(profile), str(component)]
		anchors.profiles[str(profile)] = points
	return ""


static func _read_gripped_rest(anchors: ControllerAnchors, value: Variant) -> String:
	var key: String = ControllerAnchors.GRIPPED_REST_KEY
	if typeof(value) != TYPE_DICTIONARY:
		return "\"%s\" must be an object" % key
	var table: Dictionary = value
	for control: Variant in table:
		if not ControllerAnchors.GRIPPED_REST_CONTROLS.has(str(control)):
			return "%s has unknown control \"%s\"" % [key, str(control)]
	for control: String in ControllerAnchors.GRIPPED_REST_CONTROLS:
		var point: Variant = table.get(control)
		if typeof(point) != TYPE_ARRAY or (point as Array).size() != 3 or not _all_numbers(point):
			return "%s \"%s\" must be three numbers" % [key, control]
		for axis: Variant in point:
			if absf(float(axis)) > ControllerAnchors.GRIPPED_REST_RANGE_M:
				return "%s \"%s\" is more than %.2f m from the hand" % [
					key, control, ControllerAnchors.GRIPPED_REST_RANGE_M]
		anchors.gripped_rest[control] = Vector3(float(point[0]), float(point[1]), float(point[2]))
	return ""


static func _all_numbers(values: Array) -> bool:
	for value: Variant in values:
		if typeof(value) != TYPE_FLOAT and typeof(value) != TYPE_INT:
			return false
	return true
