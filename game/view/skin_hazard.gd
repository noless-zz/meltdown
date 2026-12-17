class_name HazardSkin
extends ShaderMaterial

## A debris material a skin pack's `hazards` target dresses (#1988, part 3e of
## #1945; SKN-1, SKN-2, proposed SKN-6, RUN-4, PRF-4). `DebrisMaterials` makes
## three: the fallen rock, the fallen slab and the burning fire. Each is shared
## by every entry in that state, as the plain material before it was, so a
## pack adds no material or draw per entry.
##
## It keeps the property names of the `StandardMaterial3D` it replaces
## (`albedo_color`, `emission`, `emission_energy_multiplier`, `roughness`,
## `metallic`), each written through to its shader, so `DebrisMaterials` and
## `DebrisEffects` paint it as before and under `default` it draws as before.
##
## How the pack lies: by `SkinObjectUV` in each piece's own space, in metres,
## the node's own scale taken per axis, so a stretched slab carries the picture
## at the slot's size on every side. On a rock or a slab the pack's images are
## its surface; the look's own glow stays (LGT-1). On a fire only the colour
## image's brightness is used, as a pattern on the glow: never its colour, and
## never below `energy_floor`, the lowest glow the look's own flicker reaches
## (SKN-2). The warnings and the held shell are other materials and never read
## the pack: a coming danger looks the same under every pack.
##
## The rock and the slab are outlined in the one hazard warning colour
## (`HazardLook`, #2442): a rock at its silhouette, a slab along its edges. The
## fire's outline glow is 0 (#2564): outlined means solid, a glow without a rim
## means you can fly through it and it burns. A door's stripes, painted red in
## its mesh (`HazardShapes.STRIPE`), are drawn in the outline colour too. The
## outline is drawn in this material's own pass, so it adds no draw call.
## View only: nothing here reads or writes simulation state (ARC-3).

const ROCK_SHADER: Shader = preload("res://view/skin_hazard.gdshader")
const FLAME_SHADER: Shader = preload("res://view/skin_flame.gdshader")
## The darkest a pack can make a fire's pattern at the picture's black, before
## the floor; the same as a shot's core (`ShotSkin.FLOOR`).
const FLOOR: float = 0.6
## The weights the shader reads a colour's brightness with (Rec. 709).
const LUMA: Vector3 = Vector3(0.2126, 0.7152, 0.0722)

var albedo_color: Color = Color.WHITE:
	set(value):
		albedo_color = value
		set_shader_parameter("albedo_color", value)
var emission: Color = Color.BLACK:
	set(value):
		emission = value
		set_shader_parameter("emission_color", value)
var emission_energy_multiplier: float = 1.0:
	set(value):
		emission_energy_multiplier = value
		set_shader_parameter("emission_energy", value)
var roughness: float = 1.0:
	set(value):
		roughness = value
		set_shader_parameter("roughness", value)
var metallic: float = 0.0:
	set(value):
		metallic = value
		set_shader_parameter("metallic", value)
## A fire's lowest glow; a pack's pattern never takes it below this.
var energy_floor: float = 0.0:
	set(value):
		energy_floor = value
		set_shader_parameter("energy_floor", value)
## The hazard warning outline (#2442, `HazardLook`): its colour, its glow (0
## draws none), how far round a rock or flame it reaches, how far in from a
## slab's edges, and whether this is a slab's. Never set by a pack (SKN-2).
var outline_color: Color = Color.BLACK:
	set(value):
		outline_color = value
		set_shader_parameter("outline_color", value)
var outline_energy: float = 0.0:
	set(value):
		outline_energy = value
		set_shader_parameter("outline_energy", value)
var outline_rim: float = 0.35:
	set(value):
		outline_rim = value
		set_shader_parameter("outline_rim", value)
var outline_edge_m: float = 0.12:
	set(value):
		outline_edge_m = value
		set_shader_parameter("outline_edge_m", value)
var outline_box: bool = false:
	set(value):
		outline_box = value
		set_shader_parameter("outline_box", value)
## How far the brightness has climbed a fire's flame cards, 0 to 1, from the
## simulation's tick (`DebrisLook.fire_rise_at`, #2564). Unused on a rock or slab.
var flame_rise: float = 0.0:
	set(value):
		flame_rise = value
		set_shader_parameter("flame_rise", value)
## Whether this is the fire's see-through flame rather than solid debris.
var flame: bool = false
## As `BaseMaterial3D.transparency`: the flame is see-through, debris opaque.
var transparency: BaseMaterial3D.Transparency:
	get:
		return BaseMaterial3D.TRANSPARENCY_ALPHA if flame else BaseMaterial3D.TRANSPARENCY_DISABLED


## A rock or slab material, or with `is_flame` the fire's, dressed by the
## pack in use and kept dressed when another is applied.
func _init(is_flame: bool = false) -> void:
	flame = is_flame
	shader = FLAME_SHADER if is_flame else ROCK_SHADER
	for property: String in ["albedo_color", "emission", "emission_energy_multiplier", "roughness", "metallic",
			"energy_floor", "outline_color", "outline_energy", "outline_rim", "outline_edge_m", "outline_box", "flame_rise"]:
		set(property, get(property))
	set_shader_parameter("skin_floor", FLOOR)
	Skins.dress(self, Skins.HAZARDS_TARGET)


## The fire's glow where the pack's picture shows `seen`, at the look's glow
## `energy` for this tick: `energy` scaled from `FLOOR` at black to full at
## white, never below `least` (the material's `energy_floor`). The shader's rule; change both together.
static func flame_energy(energy: float, least: float, seen: Color) -> float:
	var luma: float = clampf(Vector3(seen.r, seen.g, seen.b).dot(LUMA), 0.0, 1.0)
	return maxf(energy * lerpf(FLOOR, 1.0, luma), least)


## The outward normal, in metres of the piece's own space, of a mesh normal
## `normal` on a node scaled by `scale`: as the shader takes it.
static func piece_normal(normal: Vector3, scale: Vector3) -> Vector3:
	return (normal / scale).normalized()
