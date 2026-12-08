class_name ShotSkin
extends RefCounted

## A shot core's glowing material and the skin pack's pattern along it (#1986,
## part 3c of #1945; SKN-1, SKN-2, proposed SKN-6, CMB-1). One material per
## weapon, shared by all its shots (`BoltMeshes`), so a pack adds no material
## or draw per shot (PRF-4).
##
## The pack's `weapons` colour picture only changes the core's brightness
## along its length, between `FLOOR` and full, never its colour: the colour,
## the trail and the muzzle flash are the weapon's look data
## (`projectile_look.json`), so every gun's shot is still told apart under any
## pack. `brightness` is the shader's rule in GDScript, so tests can check it;
## change both together. View only (ARC-3).

const SHADER: Shader = preload("res://view/skin_shot.gdshader")
## The darkest a pack can make a core: at the picture's black.
const FLOOR: float = 0.6
## The weights the shader reads a colour's brightness with (Rec. 709).
const LUMA: Vector3 = Vector3(0.2126, 0.7152, 0.0722)


## The core material of a weapon whose shots glow in `color`, dressed by the
## pack in use and kept dressed when another is applied.
static func make_material(color: Color) -> ShaderMaterial:
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = SHADER
	material.set_shader_parameter("core_color", color)
	material.set_shader_parameter("skin_floor", FLOOR)
	Skins.dress(material, Skins.WEAPONS_TARGET)
	return material


## The colour the core of `material` glows in.
static func color_of(material: ShaderMaterial) -> Color:
	return material.get_shader_parameter("core_color")


## How bright the core is where the pack's picture shows `seen`: from `FLOOR`
## at black to 1 at white, the same factor on every channel.
static func brightness(seen: Color) -> float:
	var luma: float = Vector3(seen.r, seen.g, seen.b).dot(LUMA)
	return lerpf(FLOOR, 1.0, clampf(luma, 0.0, 1.0))
