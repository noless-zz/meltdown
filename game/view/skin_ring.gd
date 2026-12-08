class_name RingSkin
extends RefCounted

## The salvage ring's material and how a skin pack's `pickups` target dresses
## it (#1987, part 3d of #1945; SKN-1, SKN-2, proposed SKN-6, PRF-4). One
## `ShaderMaterial` (`skin_ring.gdshader`) is shared by every ring; each ring's
## brightness is its own instance value, so a pack adds no material or draw
## per ring.
##
## The pack is laid by `SkinObjectUV` in the ring's own space, in metres: the
## ring's axis is its +Y and turns to face the ship, so the faces the pilot
## sees are the ring's top and bottom by that rule, the picture's top along the
## ring's -Z. The tube is a few centimetres thick, so the picture shows there
## as a band of its colours more than as a picture.
##
## The pack's colour image only sets the ring's brightness, from `FLOOR` at
## black to full at white, never its hue, as on a shot (`ShotSkin`); its
## roughness and normal images lie on it as on a heap; its emission image never
## reaches it. The ring's glow (its colour from `salvage_look.json` at
## `energy_for`'s brightness) is drawn over the pack and never taken from it,
## so how near a part is to being pulled in still reads under any pack (SKN-2,
## SLV-1). View only: nothing here reads or writes simulation state (ARC-3).

const SHADER: Shader = preload("res://view/skin_ring.gdshader")
## The instance uniform holding a ring's brightness.
const ENERGY_PARAM: String = "glow_energy"
## How dark the pack's colour image may make the ring: the shots' floor.
const FLOOR: float = ShotSkin.FLOOR


## The ring material of colour `color`, matt and glowing in it, as the plain
## emissive material before skins was, dressed by the pack in use and kept
## dressed when another is applied.
static func make_material(color: Color) -> ShaderMaterial:
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = SHADER
	material.set_shader_parameter("albedo_color", color)
	material.set_shader_parameter("glow_color", color)
	material.set_shader_parameter("metallic", 0.0)
	material.set_shader_parameter("roughness", 1.0)
	material.set_shader_parameter("skin_floor", FLOOR)
	Skins.dress(material, Skins.PICKUPS_TARGET)
	return material


## Sets how bright `ring` glows.
static func set_energy(ring: GeometryInstance3D, energy: float) -> void:
	ring.set_instance_shader_parameter(ENERGY_PARAM, energy)


## How bright `ring` glows now.
static func energy_of(ring: GeometryInstance3D) -> float:
	var value: Variant = ring.get_instance_shader_parameter(ENERGY_PARAM)
	return float(value) if value is float or value is int else 0.0


## The glow `material` draws: {"color", "albedo", "metallic", "roughness"}.
static func values_of(material: ShaderMaterial) -> Dictionary:
	return {
		"color": material.get_shader_parameter("glow_color"),
		"albedo": material.get_shader_parameter("albedo_color"),
		"metallic": material.get_shader_parameter("metallic"),
		"roughness": material.get_shader_parameter("roughness"),
	}
