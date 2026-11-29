class_name DevMenuLists
extends RefCounted

## Reads the `schemes` list of `res://xr/dev_menu.json` (#778; the `corners`
## list went with the corner entry, #1462). Split from `DevMenuSpec` (#1450) so that file stays under about 300
## lines once each entry could name its places.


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
