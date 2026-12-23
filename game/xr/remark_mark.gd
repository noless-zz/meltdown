class_name RemarkMark
extends MeshInstance3D

## The small red dot that shows while a remark records (#2548, DEV-7),
## low and to the left of the view, so the pilot knows the microphone is
## listening without a sound that the clip would also catch. It hangs under
## the camera and is hidden the rest of the time. View only (ARC-3).
##
## It shows wherever a remark records (#2901): at the base the head camera
## draws the room's layer and the hands' only, and the fade, the end screens,
## the dig, the docking scene and the shaft choice draw at the top render
## priorities. So the mark is on the room's layer too, and draws last of all.

const NODE_NAME: String = "RemarkMark"
## Metres in front of the eye, left and down: small, near the edge of sight.
const OFFSET: Vector3 = Vector3(-0.09, -0.07, -0.6)
const RADIUS_M: float = 0.006
const COLOUR: Color = Color(0.95, 0.12, 0.1)
## Drawn in the mine and in the base's room, as the hub panel is (#1298).
const LAYERS: int = 1 | HubRoom.LAYER_BIT
const RENDER_PRIORITY: int = Material.RENDER_PRIORITY_MAX
## The screens share the top priority, where the nearest draws last: this
## counts the mark nearer than any of them, wherever they stand.
const SORTING_OFFSET: float = 1000.0


## A hidden mark under `camera`, or null without one.
static func hang_under(camera: Node3D) -> RemarkMark:
	if camera == null:
		return null
	var mark: RemarkMark = RemarkMark.new()
	mark.name = NODE_NAME
	var sphere: SphereMesh = SphereMesh.new()
	sphere.radius = RADIUS_M
	sphere.height = RADIUS_M * 2.0
	sphere.radial_segments = 12
	sphere.rings = 6
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = COLOUR
	material.no_depth_test = true  # Never hidden behind the cockpit.
	material.render_priority = RENDER_PRIORITY
	sphere.material = material
	mark.mesh = sphere
	mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mark.layers = LAYERS
	mark.sorting_offset = SORTING_OFFSET
	mark.position = OFFSET
	mark.visible = false
	camera.add_child(mark)
	return mark
