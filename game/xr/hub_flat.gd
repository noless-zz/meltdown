class_name HubFlat
extends RefCounted

## The flat, unshaded bars the station drawings are made of (#1367, #1368,
## #1537): one unit box stretched to each bar's size, and one material per
## colour, shared by every drawing. Unshaded, so the colour the pilot sees is
## the colour in the look file whatever the room's lights do.

static var _box: BoxMesh
static var _materials: Dictionary[Color, StandardMaterial3D] = {}


## A bar of `size` at `at` in `color`, on the render `layers`.
static func box(at: Vector3, size: Vector3, color: Color, layers: int, part_name: String = "") -> MeshInstance3D:
	if _box == null:
		_box = BoxMesh.new()
		_box.size = Vector3.ONE
	var made: MeshInstance3D = MeshInstance3D.new()
	if part_name != "":
		made.name = part_name
	made.mesh = _box
	made.material_override = material(color)
	made.layers = layers
	made.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	made.position = at
	made.scale = size
	return made


static func material(color: Color) -> StandardMaterial3D:
	if not _materials.has(color):
		var made: StandardMaterial3D = StandardMaterial3D.new()
		made.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		made.albedo_color = color
		_materials[color] = made
	return _materials[color]
