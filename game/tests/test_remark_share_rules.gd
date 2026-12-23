extends RefCounted

## The share rules file (#2902, ARC-4): the shipped one is used, and one with an
## unknown, missing or wrong field is refused by name for the built-in values.

const FILE: String = "user://test_remark_share_rules.json"


static func _read(data: Variant) -> RemarkShareRules:
	var file: FileAccess = FileAccess.open(FILE, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()
	var rules: RemarkShareRules = RemarkShareRules.new(FILE)
	DirAccess.remove_absolute(FILE)
	return rules


static func _changed(key: String, value: Variant) -> Dictionary:
	var data: Dictionary = RemarkShareRules.FALLBACK.duplicate(true)
	data[key] = value
	return data


func test_the_shipped_file_is_read_and_whatsapp_is_the_first_app() -> String:
	var rules: RemarkShareRules = RemarkShareRules.new()
	if rules.error != "":
		return rules.error
	if rules.apps()[0]["package"] != "com.whatsapp" or rules.text("mime_type") != "application/zip":
		return "read %s" % [rules.values]
	return ""


func test_a_file_can_name_other_apps_and_texts() -> String:
	var apps: Array = [{"name": "B", "package": "b.b"}, {"name": "A", "package": "a.a"}]
	var rules: RemarkShareRules = _read(_changed("apps", apps))
	if rules.error != "" or rules.apps() != apps:
		return "read %s: %s" % [rules.apps(), rules.error]
	rules = _read(_changed("opened_text", "To {app}"))
	return "" if rules.text("opened_text") == "To {app}" else "the text read '%s'" % rules.text("opened_text")


func test_a_wrong_field_is_refused_by_name_for_the_built_in_values() -> String:
	var cases: Dictionary = {
		".colour: not a known key": _changed("colour", "red"),
		".mime_type: a text": _changed("mime_type", 3),
		".opened_text: a text": _changed("opened_text", ""),
		".apps: a list": _changed("apps", "com.whatsapp"),
		".apps[0]: not a JSON object": _changed("apps", ["com.whatsapp"]),
		".apps[0].package: missing": _changed("apps", [{"name": "WhatsApp"}]),
		".apps[1].icon: not a known key": _changed("apps", [{"name": "A", "package": "a"},
				{"name": "B", "package": "b", "icon": "c"}]),
		": not a JSON object": [],
	}
	for key: String in RemarkShareRules.FALLBACK:
		var data: Dictionary = RemarkShareRules.FALLBACK.duplicate(true)
		data.erase(key)
		cases[".%s: missing" % key] = data
	for wanted: String in cases:
		var rules: RemarkShareRules = _read(cases[wanted])
		if not rules.error.begins_with(FILE + wanted):
			return "'%s' was reported as '%s'" % [wanted, rules.error]
		if rules.values != RemarkShareRules.FALLBACK:
			return "after '%s' the values are %s" % [wanted, rules.values]
	return ""
