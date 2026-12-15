class_name AcceptancePictureWarm
extends RefCounted

## The frame warm-up's second view (#2378, PRF-1, PRF-2): on a preset with the
## climb view, a picture viewport made as the climb view makes its own
## (`ClimbViewPanel.new_picture`) draws the warm-up's pieces too.
##
## The owner's 12 Dec run of `m6/steep_view_frames` compiled a pipeline at
## frame 401, the tick the climb view turns from up to down on the third pass
## of the looped replay, as four draws came in: the exit's hangar, its iris
## blades, its ring and its EXIT text, which only the picture shows from the
## shaft. The picture draws without MSAA into one view while the head's view
## is multisampled and, on the headset, two views, so each surface needs
## pipelines of its own there, and warming the head's view never built them.
##
## The viewport shares the scene's world, so its camera, held where the head
## camera is, sees the same pieces behind the same black fade. It goes with
## the pieces. View only: nothing here writes simulation state (ARC-3, MP-2).

const NODE_NAME: String = "WarmPicture"

var viewport: SubViewport = null
var camera: Camera3D = null
var _head: Node3D = null


## A picture for `preset` under `main`, following `head`; null when the preset
## has no climb view, or `main` or `head` is missing.
static func start(main: Node, head: Node3D, preset: ComfortPreset) -> AcceptancePictureWarm:
	if main == null or head == null or not ClimbView.allowed(preset):
		return null
	var warm: AcceptancePictureWarm = AcceptancePictureWarm.new()
	warm._head = head
	warm.viewport = ClimbViewPanel.new_picture(ClimbViewMount.for_file(preset.cockpit_file).pixels)
	warm.viewport.name = NODE_NAME
	warm.viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	warm.camera = warm.viewport.get_node(ClimbViewPanel.CAMERA_NAME) as Camera3D
	warm.camera.current = true
	main.add_child(warm.viewport)
	warm.follow()
	return warm


## Holds the camera where the head camera is, so the pieces stay in front of it.
func follow() -> void:
	if camera != null and is_instance_valid(_head):
		camera.transform = _head.global_transform if _head.is_inside_tree() else _head.transform


## Takes the viewport away, once.
func end() -> void:
	if viewport != null and is_instance_valid(viewport):
		if viewport.is_inside_tree():
			viewport.queue_free()
		else:
			viewport.free()
	viewport = null
	camera = null
