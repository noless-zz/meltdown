class_name ReactorSkin
extends RefCounted

## The reactor machine's surface materials (#1310) and how a skin pack's
## `reactor` target dresses them (#1985, part 3b of #1945; SKN-1, SKN-2,
## proposed SKN-6, PRF-4). One `ShaderMaterial` per look material (housing,
## pipes, scorched), shared by every part that wears it, as the plain
## materials before it were, so a pack adds no material or draw per part.
##
## The pack is laid by `SkinObjectUV` in the reactor's own space; `lay` tells
## each part where it rests in that space. The core, its pulse, glow and light,
## and the wreck's flames are not drawn with these materials and never read
## the pack. View only: nothing here reads or writes simulation state (ARC-3).

const SHADER: Shader = preload("res://view/reactor_skin.gdshader")
## The instance uniforms holding a part's rest transform in the machine's unit space.
const PART_PARAMS: Array[String] = ["machine_x", "machine_y", "machine_z", "machine_origin"]


## A material of look material `values` (`ReactorMachineLook`: colour,
## metallic, roughness and `skin_shade`), dressed by the pack in use and kept
## dressed when another is applied.
static func make_material(values: Dictionary) -> ShaderMaterial:
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = SHADER
	var color: Color = values["color"]
	material.set_shader_parameter("albedo_color", color)
	material.set_shader_parameter("metallic", float(values["metallic"]))
	material.set_shader_parameter("roughness", float(values["roughness"]))
	material.set_shader_parameter("skin_shade", float(values["skin_shade"]))
	Skins.dress(material, Skins.REACTOR_TARGET)
	return material


## The look values `material` draws: {"color", "metallic", "roughness", "skin_shade"}.
static func values_of(material: ShaderMaterial) -> Dictionary:
	return {
		"color": material.get_shader_parameter("albedo_color"),
		"metallic": material.get_shader_parameter("metallic"),
		"roughness": material.get_shader_parameter("roughness"),
		"skin_shade": material.get_shader_parameter("skin_shade"),
	}


## Tells `part` that it rests at `rest` in the machine's unit space, so the
## pack's picture is laid on it there and moves with it from there.
static func lay(part: GeometryInstance3D, rest: Transform3D) -> void:
	part.set_instance_shader_parameter(PART_PARAMS[0], rest.basis.x)
	part.set_instance_shader_parameter(PART_PARAMS[1], rest.basis.y)
	part.set_instance_shader_parameter(PART_PARAMS[2], rest.basis.z)
	part.set_instance_shader_parameter(PART_PARAMS[3], rest.origin)


## Where `part` was last laid, as a transform in the machine's unit space.
static func rest_of(part: GeometryInstance3D) -> Transform3D:
	var columns: Array[Vector3] = []
	for param: String in PART_PARAMS:
		var value: Variant = part.get_instance_shader_parameter(param)
		columns.append(value if value is Vector3 else Vector3.ZERO)
	return Transform3D(Basis(columns[0], columns[1], columns[2]), columns[3])
