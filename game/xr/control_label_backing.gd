class_name ControlLabelBacking
extends MeshInstance3D

## The dark plate behind one control label (#1711, PLT-5, GFX-2). The owner
## saw the labels mid-grey on the dark mine; white text on its own plate reads
## the same against any wall. The plate is exactly the label's box, so the
## overlap checks that measure the text measure the plate too. Its colour and
## opacity are data (`ControlLabelLayout` `backing_color`, `backing_alpha`).

const PREFIX: String = "Backing_"
## Drawn under the text and its outline (which Label3D keeps at -1).
const PRIORITY_BELOW_TEXT: int = 2

var _quad: QuadMesh = QuadMesh.new()


func _init(control: String, material: Material) -> void:
	name = PREFIX + control
	_quad.material = material
	mesh = _quad
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Puts the plate's middle at `middle` (its parent's frame), `size` metres.
func fit(middle: Vector3, size: Vector2) -> void:
	position = middle
	_quad.size = size


func size() -> Vector2:
	return _quad.size


## The plates' shared material, facing the eye as the text does and seen
## through the hand and the cockpit as the text is.
static func make_material(layout: Dictionary) -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.no_depth_test = true
	var colour: Color = layout["backing_color"]
	colour.a = float(layout["backing_alpha"])
	material.albedo_color = colour
	material.render_priority = -PRIORITY_BELOW_TEXT
	return material
