class_name SkinPack
extends RefCounted

## Reads and checks one skin pack: a folder holding `skin.json` and its
## textures (SKN-1, SKN-3, #1561). Any problem refuses the whole pack and names
## the reason; `Skins` then keeps `default` (SKN-3).
##
##     {"id": "<folder name>", "name": "<shown name>",
##      "slots": {"<target>.<texture>": "" | {"file": "<name>.png",
##        "source": "...", "generator": "...", "licence": "..."}},
##      "values": {"<mine wall target>": {<a LevelWallMaterial theme>},
##        "<other target>": {<SkinValues overrides>}}}
##
## An empty slot ("" or left out) keeps the shader's own pattern. `values` per
## target are optional; a target left out takes `default`'s. A key left out of a
## mine wall target takes `LevelWallMaterial.NEUTRAL`, as in the theme file; a
## key left out of another target keeps that surface's own value (`SkinValues`). Textures are PNG,
## square, a power of two in pixels, within the list's `min_texture_px` to
## `max_texture_px`. Their memory, counted as RGBA8 with a full mip chain, must
## stay within the list's `max_pack_bytes` (PRF-6). The files are read as bytes,
## not as imported resources, so a pack copied onto the headset reads the same
## way later (SKN-4).

const MANIFEST: String = "skin.json"
const KEYS: Array[String] = ["id", "name", "slots", "values"]
const LICENCE_KEYS: Array[String] = ["file", "source", "generator", "licence"]


## The pack in folder `dir`, checked against the slot list `slots_list`
## (`SkinSlots.parse`): {"id", "name", "images": {slot: Image}, "values":
## {target: theme values}, "bytes": int}, or a dictionary holding only
## `"error"`, the reason the pack is refused.
static func load_dir(dir: String, slots_list: Dictionary) -> Dictionary:
	var path: String = dir.path_join(MANIFEST)
	if not FileAccess.file_exists(path):
		return _refused(dir, "%s not found" % MANIFEST)
	var json: JSON = JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK:
		return _refused(dir, "%s: invalid JSON at line %d" % [MANIFEST, json.get_error_line()])
	if typeof(json.data) != TYPE_DICTIONARY:
		return _refused(dir, "%s must be a JSON object" % MANIFEST)
	var data: Dictionary = json.data
	for key: Variant in data:
		if not KEYS.has(key):
			return _refused(dir, "unknown key \"%s\"" % str(key))
	if typeof(data.get("id")) != TYPE_STRING or data["id"] != dir.get_file():
		return _refused(dir, "\"id\" must be the folder's name, \"%s\"" % dir.get_file())
	if typeof(data.get("name")) != TYPE_STRING or String(data["name"]).strip_edges() == "":
		return _refused(dir, "\"name\" must be a non-empty string")
	var images: Variant = _images(dir, data.get("slots", {}), slots_list)
	if typeof(images) == TYPE_STRING:
		return _refused(dir, images)
	var values: Variant = _values(data.get("values", {}), slots_list)
	if typeof(values) == TYPE_STRING:
		return _refused(dir, values)
	var bytes: int = 0
	for slot: String in images:
		bytes += texture_bytes((images[slot] as Image).get_width())
	if bytes > int(slots_list["max_pack_bytes"]):
		return _refused(dir, "textures need %d bytes, over the budget of %d" % [bytes, slots_list["max_pack_bytes"]])
	return {"id": data["id"], "name": data["name"], "images": images, "values": values, "bytes": bytes}


## Memory of one square texture `px` wide, as RGBA8 with a full mip chain.
static func texture_bytes(px: int) -> int:
	return px * px * 16 / 3


## {slot: Image} for every filled slot, or a String naming the problem.
static func _images(dir: String, raw: Variant, slots_list: Dictionary) -> Variant:
	if typeof(raw) != TYPE_DICTIONARY:
		return "\"slots\" must be an object"
	var images: Dictionary = {}
	for slot: Variant in raw:
		if not (slots_list["slots"] as Array).has(slot):
			return "unknown slot \"%s\"" % str(slot)
		var entry: Variant = raw[slot]
		if typeof(entry) == TYPE_STRING and entry == "":
			continue
		if typeof(entry) != TYPE_DICTIONARY:
			return "slot \"%s\" must be \"\" or an object" % slot
		for key: String in LICENCE_KEYS:
			if typeof(entry.get(key)) != TYPE_STRING or String(entry[key]).strip_edges() == "":
				return "slot \"%s\": \"%s\" must be a non-empty string" % [slot, key]
		var image: Variant = _image(dir, String(entry["file"]), slots_list)
		if typeof(image) == TYPE_STRING:
			return "slot \"%s\": %s" % [slot, image]
		images[slot] = image
	return images


## The checked image in `file`, or a String naming the problem.
static func _image(dir: String, file: String, slots_list: Dictionary) -> Variant:
	if file.get_extension().to_lower() != "png" or file.get_file() != file:
		return "\"%s\" must be a PNG file in the pack's folder" % file
	var path: String = dir.path_join(file)
	if not FileAccess.file_exists(path):
		return "file \"%s\" is missing" % file
	var image: Image = Image.new()
	if image.load_png_from_buffer(FileAccess.get_file_as_bytes(path)) != OK:
		return "file \"%s\" is not a readable PNG" % file
	var width: int = image.get_width()
	var height: int = image.get_height()
	var low: int = int(slots_list["min_texture_px"])
	var high: int = int(slots_list["max_texture_px"])
	if width != height or width < low or width > high:
		return "\"%s\" is %dx%d, must be square and %d to %d pixels" % [file, width, height, low, high]
	if (width & (width - 1)) != 0:
		return "\"%s\" is %d pixels wide, not a power of two" % [file, width]
	return image


## {target: theme values} for the targets given, or a String naming the problem.
static func _values(raw: Variant, slots_list: Dictionary) -> Variant:
	if typeof(raw) != TYPE_DICTIONARY:
		return "\"values\" must be an object"
	var values: Dictionary = {}
	for target: Variant in raw:
		if not (slots_list["targets"] as Dictionary).has(target):
			return "values for unknown target \"%s\"" % str(target)
		if (slots_list["targets"] as Dictionary)[target]["material"] != SkinSlots.VALUES_MATERIAL:
			var overrides: Variant = SkinValues.check(raw[target], str(target))
			if typeof(overrides) == TYPE_STRING:
				return overrides
			values[target] = overrides
			continue
		if typeof(raw[target]) != TYPE_DICTIONARY:
			return "values of \"%s\" must be an object" % target
		var checked: Variant = LevelWallMaterial.check_theme(raw[target], str(target))
		if typeof(checked) == TYPE_STRING:
			return "values: %s" % checked
		values[target] = checked
	return values


static func _refused(dir: String, reason: String) -> Dictionary:
	return {"error": "skin pack %s refused: %s" % [dir.get_file(), reason]}
