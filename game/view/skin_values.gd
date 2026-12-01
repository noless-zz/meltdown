class_name SkinValues
extends RefCounted

## The material values a skin pack may give the surfaces past the mine walls
## (SKN-1, #1648): the cockpit, the own ship's hull and the home base walls and
## floor. In a pack's `values`:
##
##     "<target>": {"albedo": [r, g, b], "roughness": 0..1, "metallic": 0..1}
##
## Every key is optional and overrides the surface's own value from its data
## file (the cockpit files, `view/ship_look.json`, `data/hub/room.json`); a key
## left out keeps it. The overrides sit on the files' values rather than
## repeating them because the four cockpits differ in colour and finish, so no
## one pinned set could stand for them all, and a later edit to a data file
## must not be hidden by a copy in `default`. `default` therefore gives every
## such target `{}`: nothing overridden, the look before skins.
##
## A texture still stands in for the value it replaces: with an albedo or
## roughness texture in the pack, that texture is drawn and the value is not.
## Metallic has no texture, so its value always applies.

const KEYS: Array[String] = ["albedo", "roughness", "metallic"]
## The shader uniform each key sets, per slot list material with a shader.
const SHADER_PARAMS: Dictionary = {
	"cockpit": {"albedo": "base_color", "roughness": "roughness", "metallic": "metallic"},
	"base_room": {"albedo": "albedo", "roughness": "roughness", "metallic": "metallic"},
}
## The `SkinStandard.plain` key each key overrides on a plain material.
const STANDARD_KEYS: Dictionary = {"albedo": "albedo_color", "roughness": "roughness", "metallic": "metallic"}


## The checked overrides of `target`: {key: Color or float}, or a String
## naming the problem.
static func check(raw: Variant, target: String) -> Variant:
	if typeof(raw) != TYPE_DICTIONARY:
		return "values of \"%s\" must be an object" % target
	var checked: Dictionary = {}
	for key: Variant in raw:
		if not KEYS.has(key):
			return "values of \"%s\": unknown key \"%s\", known are %s" % [target, str(key), KEYS]
		var field: String = "%s.%s" % [target, key]
		if key == "albedo":
			var color: Variant = MinerLook.parse_color(field, raw[key])
			if typeof(color) == TYPE_STRING:
				return "values: %s" % color
			checked[key] = color
			continue
		var number: Variant = raw[key]
		if typeof(number) != TYPE_FLOAT and typeof(number) != TYPE_INT or float(number) < 0.0 or float(number) > 1.0:
			return "values: \"%s\" must be a number within 0..1" % field
		checked[key] = float(number)
	return checked


## The values of shader `material` that the keys override, read before any
## dressing, for `material_kind` (a key of `SHADER_PARAMS`).
static func own_shader(material: ShaderMaterial, material_kind: String) -> Dictionary:
	var own: Dictionary = {}
	var params: Dictionary = SHADER_PARAMS.get(material_kind, {})
	for key: String in params:
		own[key] = material.get_shader_parameter(params[key])
	return own


## Sets `overrides` on shader `material`, and `own` for every key left out.
static func apply_shader(material: ShaderMaterial, material_kind: String, overrides: Dictionary,
		own: Dictionary) -> void:
	var params: Dictionary = SHADER_PARAMS.get(material_kind, {})
	for key: String in params:
		material.set_shader_parameter(params[key], overrides[key] if overrides.has(key) else own[key])


## `plain` (`SkinStandard.plain`) with `overrides` set on it; the colour keeps
## the material's own alpha.
static func over_standard(plain: Dictionary, overrides: Dictionary) -> Dictionary:
	var result: Dictionary = plain.duplicate()
	for key: String in overrides:
		var value: Variant = overrides[key]
		if key == "albedo":
			var color: Color = value
			value = Color(color.r, color.g, color.b, (plain["albedo_color"] as Color).a)
		result[STANDARD_KEYS[key]] = value
	return result
