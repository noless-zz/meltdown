class_name DevMenuLists
extends RefCounted

## Reads the `schemes` list of `res://xr/dev_menu.json` (#778; the `corners`
## list went with the corner entry, #1462) and where the menu opens (#1206).
## Split from `DevMenuSpec` (#1450, #2034) so that file stays short.


## Replaces `schemes` with the schemes in `value`, each one of
## `ControlSchemeSwitch.SCHEMES`. Returns why `value` was refused, or "".
static func read_schemes(value: Variant, schemes: Array[String]) -> String:
	if typeof(value) != TYPE_ARRAY or (value as Array).is_empty():
		return "\"schemes\" must be a non-empty list"
	schemes.clear()
	for item: Variant in value:
		var scheme: String = str(item)
		if typeof(item) != TYPE_STRING or not ControlSchemeSwitch.SCHEMES.has(scheme) \
				or schemes.has(scheme):
			return "scheme %s is not one of %s or given twice" % [
				str(item), ", ".join(ControlSchemeSwitch.SCHEMES)]
		schemes.append(scheme)
	return ""


## Sets `spec`'s `distance_m` and `offset_m` from `data` where given (#1206).
## Returns why one was refused, or "".
static func read_place(data: Dictionary, spec: DevMenuSpec) -> String:
	if data.has("distance_m"):
		var distance: Variant = data["distance_m"]
		if not (distance is float or distance is int) or float(distance) <= 0.0:
			return "\"distance_m\" must be a number over 0"
		spec.distance_m = float(distance)
	if data.has("offset_m"):
		var offset: Variant = data["offset_m"]
		if typeof(offset) != TYPE_ARRAY or (offset as Array).size() != 2 \
				or not ((offset as Array)[0] is float or (offset as Array)[0] is int) \
				or not ((offset as Array)[1] is float or (offset as Array)[1] is int):
			return "\"offset_m\" must be [right, up] in metres"
		spec.offset_m = Vector2(float(offset[0]), float(offset[1]))
	return ""
