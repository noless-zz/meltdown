class_name SkinSlots
extends RefCounted

## Parses `res://data/skins/slots.json`, the list of surfaces a skin pack may
## fill (SKN-1, ARC-4, #1561): the mine walls, the cockpit, the own ship's
## hull and the home base walls and floor (#1648).
##
##     {"max_pack_bytes": int, "min_texture_px": int, "max_texture_px": int,
##      "max_tile_seam_excess": float,
##      "targets": {"<target>": {"material": <one of MATERIALS>, "theme": "<name>",
##        "tile_m": float, "texture_px": int,
##        "textures": ["albedo" | "normal" | "roughness" | "emission", ...]}}}
##
## `texture_px` and `max_tile_seam_excess` are for the PC pack script
## (`tools/make_skin.py`, #1727): the size it resizes a target's images to, and
## how much more an image may change across its repeat than next to it. The
## game itself reads neither; a pack's own sizes are checked against the limits.
##
## `theme` is only for `mine_wall` targets, the theme of `level_wall_material.json`
## their values stand for. `mine_wall` targets take a whole wall theme from a
## pack; the others take value overrides on their own data files' values
## (`SkinValues`).
##
## A slot is "<target>.<texture>", for example `mine_wall_rock.albedo`. Hazards,
## pickups and robots are never a target, so no pack can make them harder to
## read (SKN-2, GFX-5); a test pins that.

const DEFAULT_FILE: String = "res://data/skins/slots.json"

## The texture kinds a skinned surface can take, each with a `skin_<kind>`
## sampler and a `skin_use_<kind>` flag in its shader (`level_wall`,
## `cockpit_surface`, `hub_room_wear`), or a texture of a plain material
## (`SkinStandard`).
const TEXTURE_KINDS: Array[String] = ["albedo", "normal", "roughness", "emission"]

## The materials a target may dress: the mine walls (#1561), the cockpit
## frame and console surfaces, the own ship's hull, and the home base room's
## walls and floor (#1648).
const MATERIALS: Array[String] = ["mine_wall", "cockpit", "ship_hull", "base_room"]
## The material whose targets take a whole wall theme as their values.
const VALUES_MATERIAL: String = "mine_wall"

const LIMIT_KEYS: Array[String] = ["max_pack_bytes", "min_texture_px", "max_texture_px"]


## The parsed list: the three limits as ints, `targets` as given, and `slots`,
## every "<target>.<texture>" name. Or a dictionary holding only `"error"`.
static func parse(text: String) -> Dictionary:
	var json: JSON = JSON.new()
	if json.parse(text) != OK:
		return {"error": "invalid JSON at line %d: %s" % [json.get_error_line(), json.get_error_message()]}
	if typeof(json.data) != TYPE_DICTIONARY:
		return {"error": "top level must be a JSON object"}
	var data: Dictionary = json.data
	var result: Dictionary = {}
	for key: String in LIMIT_KEYS:
		var value: Variant = data.get(key)
		if typeof(value) != TYPE_FLOAT and typeof(value) != TYPE_INT or float(value) < 1.0:
			return {"error": "\"%s\" must be a positive number" % key}
		result[key] = int(value)
	if typeof(data.get("targets")) != TYPE_DICTIONARY:
		return {"error": "\"targets\" must be an object"}
	var slots: Array[String] = []
	for target: Variant in data["targets"]:
		var spec: Variant = data["targets"][target]
		var problem: String = _target_problem(str(target), spec)
		if problem != "":
			return {"error": problem}
		for kind: Variant in spec["textures"]:
			slots.append("%s.%s" % [target, kind])
	result["targets"] = data["targets"]
	result["slots"] = slots
	return result


## The shipped list, or an empty one (no slot, no budget) after a warning.
static func load_list(path: String = DEFAULT_FILE) -> Dictionary:
	var parsed: Dictionary = parse(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) \
			else {"error": "file not found"}
	if parsed.has("error"):
		push_warning("skin slots: %s: %s" % [path, parsed["error"]])
		return {"max_pack_bytes": 0, "min_texture_px": 1, "max_texture_px": 1, "targets": {}, "slots": []}
	return parsed


static func _target_problem(target: String, spec: Variant) -> String:
	if typeof(spec) != TYPE_DICTIONARY:
		return "target \"%s\" must be an object" % target
	if not MATERIALS.has(spec.get("material")):
		return "target \"%s\": \"material\" must be one of %s" % [target, MATERIALS]
	if spec["material"] == VALUES_MATERIAL and typeof(spec.get("theme")) != TYPE_STRING:
		return "target \"%s\": \"theme\" must be a string" % target
	var tile: Variant = spec.get("tile_m")
	if typeof(tile) != TYPE_FLOAT and typeof(tile) != TYPE_INT or float(tile) <= 0.0:
		return "target \"%s\": \"tile_m\" must be a positive number" % target
	if typeof(spec.get("textures")) != TYPE_ARRAY:
		return "target \"%s\": \"textures\" must be a list" % target
	for kind: Variant in spec["textures"]:
		if not TEXTURE_KINDS.has(kind):
			return "target \"%s\": unknown texture \"%s\"" % [target, str(kind)]
	return ""
