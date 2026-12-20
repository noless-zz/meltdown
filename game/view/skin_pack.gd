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
##
## Reading a pack has two halves. `read_manifest` checks all that can be told
## without reading a picture; the dev menu's list needs no more, so opening it
## does not stop the view (#2783, PRF-3). `load_dir` goes on to read and check
## the pictures, when the pack is to be used. It touches nothing but the folder
## and the lists given, so `SkinLoader` runs it away from the main thread (#2784).
##
## A refusal also names the check that failed (`CHECK_*`), so the skin preview's
## panel (#1816) shows this loader's own verdicts rather than a copy of them:
## `surfaces` when the pack names a slot or target outside the slot list (the
## SKN-2 readability check: a robot, reactor, weapons, pickups, hazards or
## exit target takes only textures, never colours), `budget`
## with the measured `bytes` when the textures are over the budget, `warning`
## (with the measured `bytes`) when an image paints a pickup, component heap,
## robot or hazard in the hazards' reserved warning colour (`SkinWarningColour`,
## #2452), `pack` for anything else.

const MANIFEST: String = "skin.json"
const KEYS: Array[String] = ["id", "name", "slots", "values"]
const LICENCE_KEYS: Array[String] = ["file", "source", "generator", "licence"]
const CHECK_PACK: String = "pack"
const CHECK_SURFACES: String = "surfaces"
const CHECK_BUDGET: String = "budget"
const CHECK_WARNING: String = "warning"

## How many pictures have been read from disk since the start, so a test can
## show that a path reads none (#2783), and how many of them on the main thread,
## where each one holds up the view (#2784).
static var pictures_read: int = 0
static var pictures_read_on_main: int = 0
static var _counting: Mutex = Mutex.new()


## The pack in folder `dir`, checked against the slot list `slots_list`
## (`SkinSlots.parse`): {"id", "name", "images": {slot: Image}, "values":
## {target: theme values}, "bytes": int}, or a refusal: {"error": the reason,
## "check": which `CHECK_*` failed}, plus "bytes" for a `budget` or `warning`
## refusal. `warning_rule` is `SkinWarningColour.load_rule()` when left empty.
## Posting `stop` from another thread ends the reading at the next picture, with
## a refusal nobody should show.
static func load_dir(dir: String, slots_list: Dictionary, warning_rule: Dictionary = {},
		stop: Semaphore = null) -> Dictionary:
	var pack: Dictionary = read_manifest(dir, slots_list)
	if pack.has("error"):
		return pack
	var images: Variant = _images(dir, pack["files"], slots_list, stop)
	if typeof(images) == TYPE_STRING:
		return _refused(dir, images)
	var bytes: int = 0
	for slot: String in images:
		bytes += texture_bytes((images[slot] as Image).get_width())
	var rule: Dictionary = warning_rule if not warning_rule.is_empty() else SkinWarningColour.load_rule()
	var warning: String = SkinWarningColour.image_problem(images, rule)
	if warning != "":
		return _refused(dir, warning, CHECK_WARNING, {"bytes": bytes})
	if bytes > int(slots_list["max_pack_bytes"]):
		return _refused(dir, "textures need %d bytes, over the budget of %d" % [bytes, slots_list["max_pack_bytes"]],
				CHECK_BUDGET, {"bytes": bytes})
	return {"id": pack["id"], "name": pack["name"], "images": images, "values": pack["values"], "bytes": bytes}


## The first half of `load_dir`, reading `skin.json` alone: {"id", "name",
## "files": {slot: file name}, "values"}, or the refusal. Every file named is
## there, but none is opened, so a broken, wrongly sized, warning coloured or
## over-budget picture is found by `load_dir` only.
static func read_manifest(dir: String, slots_list: Dictionary) -> Dictionary:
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
	var reach: String = reach_problem(data, slots_list)
	if reach != "":
		return _refused(dir, reach, CHECK_SURFACES)
	var files: Variant = _files(dir, data.get("slots", {}))
	if typeof(files) == TYPE_STRING:
		return _refused(dir, files)
	var values: Variant = _values(data.get("values", {}), slots_list)
	if typeof(values) == TYPE_STRING:
		return _refused(dir, values)
	return {"id": data["id"], "name": data["name"], "files": files, "values": values}


## A copy of a pack's `image` as it goes to the GPU: with its mip levels, and as
## RGBA8 when it is RGB8, which the renderer would otherwise turn into RGBA8
## itself while the texture is made.
static func ready_image(image: Image) -> Image:
	var made: Image = image.duplicate() as Image
	if made.get_format() == Image.FORMAT_RGB8:
		made.convert(Image.FORMAT_RGBA8)
	made.generate_mipmaps()
	return made


## Memory of one square texture `px` wide, as RGBA8 with a full mip chain.
static func texture_bytes(px: int) -> int:
	return px * px * 16 / 3


## SKN-2: "" when manifest `data` names only slots and value targets of the
## slot list, else the first one it names outside it. A robot target reaches
## only the robots' bare metal, a pickups target only the pickups' bodies,
## never their glow, and a hazards target only fallen debris and a fire's
## brightness pattern, never a warning or a fire's colour (`SkinSlots`).
static func reach_problem(data: Dictionary, slots_list: Dictionary) -> String:
	var slots: Variant = data.get("slots", {})
	if typeof(slots) == TYPE_DICTIONARY:
		for slot: Variant in slots:
			if not (slots_list["slots"] as Array).has(slot):
				return "unknown slot \"%s\"" % str(slot)
	var values: Variant = data.get("values", {})
	if typeof(values) == TYPE_DICTIONARY:
		for target: Variant in values:
			if not (slots_list["targets"] as Dictionary).has(target):
				return "values for unknown target \"%s\"" % str(target)
			var material: String = String(slots_list["targets"][target]["material"])
			var given: Variant = values[target]
			var outline: String = SkinWarningColour.values_problem(str(target), given)
			if outline != "":
				return outline
			if SkinSlots.TEXTURES_ONLY.has(material) and (typeof(given) != TYPE_DICTIONARY or not (given as Dictionary).is_empty()):
				return "values for \"%s\" must be {}: its colours are the game's own (SKN-2)" % str(target)
	return ""


## {slot: file name} for every filled slot, or a String naming the problem.
static func _files(dir: String, raw: Variant) -> Variant:
	if typeof(raw) != TYPE_DICTIONARY:
		return "\"slots\" must be an object"
	var files: Dictionary = {}
	for slot: Variant in raw:
		var entry: Variant = raw[slot]
		if typeof(entry) == TYPE_STRING and entry == "":
			continue
		if typeof(entry) != TYPE_DICTIONARY:
			return "slot \"%s\" must be \"\" or an object" % slot
		for key: String in LICENCE_KEYS:
			if typeof(entry.get(key)) != TYPE_STRING or String(entry[key]).strip_edges() == "":
				return "slot \"%s\": \"%s\" must be a non-empty string" % [slot, key]
		var file: String = entry["file"]
		if file.get_extension().to_lower() != "png" or file.get_file() != file:
			return "slot \"%s\": \"%s\" must be a PNG file in the pack's folder" % [slot, file]
		if not FileAccess.file_exists(dir.path_join(file)):
			return "slot \"%s\": file \"%s\" is missing" % [slot, file]
		files[slot] = file
	return files


## {slot: Image} for `files` as `_files` gives them, or a String naming the problem.
static func _images(dir: String, files: Dictionary, slots_list: Dictionary, stop: Semaphore) -> Variant:
	var images: Dictionary = {}
	for slot: String in files:
		if stop != null and stop.try_wait():
			return "reading was stopped"
		var image: Variant = _image(dir, String(files[slot]), slots_list)
		if typeof(image) == TYPE_STRING:
			return "slot \"%s\": %s" % [slot, image]
		images[slot] = image
	return images


## The checked image in `file`, or a String naming the problem.
static func _image(dir: String, file: String, slots_list: Dictionary) -> Variant:
	_count_picture()
	var image: Image = Image.new()
	if image.load_png_from_buffer(FileAccess.get_file_as_bytes(dir.path_join(file))) != OK:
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


static func _count_picture() -> void:
	_counting.lock()
	pictures_read += 1
	if OS.get_thread_caller_id() == OS.get_main_thread_id():
		pictures_read_on_main += 1
	_counting.unlock()


## {target: theme values} for the targets given, or a String naming the problem.
static func _values(raw: Variant, slots_list: Dictionary) -> Variant:
	if typeof(raw) != TYPE_DICTIONARY:
		return "\"values\" must be an object"
	var values: Dictionary = {}
	for target: Variant in raw:
		var material: String = String((slots_list["targets"] as Dictionary)[target]["material"])
		if SkinSlots.TEXTURES_ONLY.has(material):
			values[target] = {}
			continue
		if material != SkinSlots.VALUES_MATERIAL:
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


static func _refused(dir: String, reason: String, check: String = CHECK_PACK, extra: Dictionary = {}) -> Dictionary:
	var refusal: Dictionary = {"error": "skin pack %s refused: %s" % [dir.get_file(), reason], "check": check}
	refusal.merge(extra)
	return refusal
