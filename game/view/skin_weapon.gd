class_name WeaponSkin
extends RefCounted

## A gun's body material and how a skin pack's `weapons` target dresses it
## (#1986, part 3c of #1945; SKN-1, SKN-2, proposed SKN-6, PRF-4). One
## `ShaderMaterial` per gun look, shared by every body piece and every copy of
## that gun, as the plain material before it was, so a pack adds no material
## or draw per gun.
##
## The pack is laid by `SkinObjectUV` (`skin_object.gdshader`) in the gun's
## own space: the space of the node its pieces hang under, muzzle towards -Z
## (the object rule's forward) and breech towards +Z, top up. On a side the
## picture's top is the gun's top and it reads unmirrored from outside, so on
## the gun's left side its left-to-right runs muzzle to breech and on the
## right side breech to muzzle; on the top its top points to the muzzle.
## `lay` tells each body piece where it rests in that space.
##
## The glowing pieces (the gun's core, in its weapon's colour) are not drawn
## with this material and never read the pack (SKN-2). View only: nothing here
## reads or writes simulation state (ARC-3).
##
## The component heaps' bodies (#1987) are made and laid the same way, under
## the `pickups` target: `make_material(body, Skins.PICKUPS_TARGET)`.

const SHADER: Shader = preload("res://view/skin_object.gdshader")
## The instance uniforms holding a piece's rest transform in the gun's space.
const PART_PARAMS: Array[String] = ["rest_x", "rest_y", "rest_z", "rest_origin"]
## Where the gun's muzzle points in its own space.
const MUZZLE: Vector3 = Vector3(0.0, 0.0, -1.0)


## A gun body material of `body` (`PickupModel`'s: "albedo", "roughness",
## "metallic"), dressed by `target` of the pack in use (the guns' by default)
## and kept dressed when another is applied.
static func make_material(body: Dictionary, target: String = Skins.WEAPONS_TARGET) -> ShaderMaterial:
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = SHADER
	var color: Color = body["albedo"]
	material.set_shader_parameter("albedo_color", color)
	material.set_shader_parameter("metallic", float(body["metallic"]))
	material.set_shader_parameter("roughness", float(body["roughness"]))
	# A gun shows the whole pack; only the reactor's wreck dims it.
	material.set_shader_parameter("skin_shade", 1.0)
	Skins.dress(material, target)
	return material


## The body values `material` draws: {"albedo", "roughness", "metallic"}.
static func values_of(material: ShaderMaterial) -> Dictionary:
	return {
		"albedo": material.get_shader_parameter("albedo_color"),
		"roughness": material.get_shader_parameter("roughness"),
		"metallic": material.get_shader_parameter("metallic"),
	}


## Tells `piece` that it rests at `rest` in the gun's space, so the pack's
## picture is laid on it there.
static func lay(piece: GeometryInstance3D, rest: Transform3D) -> void:
	piece.set_instance_shader_parameter(PART_PARAMS[0], rest.basis.x)
	piece.set_instance_shader_parameter(PART_PARAMS[1], rest.basis.y)
	piece.set_instance_shader_parameter(PART_PARAMS[2], rest.basis.z)
	piece.set_instance_shader_parameter(PART_PARAMS[3], rest.origin)


## Where `piece` was last laid, as a transform in the gun's space.
static func rest_of(piece: GeometryInstance3D) -> Transform3D:
	var columns: Array[Vector3] = []
	for param: String in PART_PARAMS:
		var value: Variant = piece.get_instance_shader_parameter(param)
		columns.append(value if value is Vector3 else Vector3.ZERO)
	return Transform3D(Basis(columns[0], columns[1], columns[2]), columns[3])
