class_name AcceptanceEyeMirror
extends SubViewport

## A second camera at the left eye's pose and projection, drawn into a small
## viewport of its own, so the picture-reading steps get a picture on the
## headset (#1935, DEV-6, DEV-8, GFX-1, PRF-1). On the Quest 3 an OpenXR session
## draws the eyes into the runtime's swapchain, so the main viewport's texture,
## its left-eye layer and its rendering-device texture all read back blank (the
## m1 run of 6 Dec). A sub-viewport is drawn by Godot into a texture Godot
## owns, which reads back on the device.
##
## It shows the same world, cockpit and lights from the same eye, but it is not
## the runtime's own frame: a fault in the compositor or the swapchain (the
## foveation collapse of #651, a stretched render target as in #1503) does not
## show in it. Its source name says so in every message that reads it.
##
## Cost stays inside the step: the runner starts it only for a step that lists
## a picture-reading check (`wanted`), or a check starts it when it opens the base
## to photograph it (`AcceptanceDrawnBase`, #2791), and it is freed when the step
## ends. A step that times frames never gets it (`FRAME_TIME_CHECKS`). It is
## drawn every frame while it lives, so a check that holds something in view
## for one drawn frame reads that frame. Its draw time is measured with
## Godot's viewport timers and handed out with each image (`cost`).
##
## View only: it reads the eye's pose and writes nothing to the session (ARC-1, MP-2).

const NODE_NAME: String = "AcceptanceEyeMirror"
const SOURCE: String = "left-eye mirror camera (a second camera at the left eye, not the runtime's own frame)"
## Half the Quest 3's eye width: enough for the samplers, a quarter of the pixels.
const WIDTH_PX: int = 840
## The checks that read the eye image; a step listing one gets the mirror.
## A check that photographs the base it opened (`AcceptanceDrawnBase`) is not
## listed: it asks for the mirror itself once the base is open (#2791).
const PICTURE_CHECKS: Array[String] = ["view_not_flat", "view_not_magnified", "guide_lights_drawn",
	"guide_lights_brighter", "wall_centres", "wall_calm", "gate_lip", "hazards_look", "log_billboard",
	"headlight_far_lights"]
## The checks whose verdict is frame times (#2791): the mirror is a second draw
## of the scene each frame, so a step listing one never gets it, whatever else
## the step lists.
const FRAME_TIME_CHECKS: Array[String] = ["frame_budget", "base_station_frames", "level_load", "coop_host",
	"coop_soak", "coop_watch_frames"]
## Image meta keys for the cost of the picture handed out.
const META_COST: String = "mirror_cost"

var xr: XRInterface = null
## Frames drawn since it started; an image is only handed out after the first.
var drawn_frames: int = 0
var _camera: Camera3D = null


## Whether `step` lists a check that reads the eye image, and none that times frames.
static func wanted(step: AcceptanceStep) -> bool:
	if step == null or measures_frame_times(step):
		return false
	for check: String in PICTURE_CHECKS:
		if step.has_check(check):
			return true
	return false


## Whether `step` lists a check whose verdict is frame times.
static func measures_frame_times(step: AcceptanceStep) -> bool:
	if step == null:
		return false
	for check: String in FRAME_TIME_CHECKS:
		if step.has_check(check):
			return true
	return false


## Why no mirror can be drawn under `root` with `interface`, or "" when one can.
static func unavailable_reason(root: Viewport, interface: XRInterface) -> String:
	if root == null:
		return "no main viewport"
	if not root.use_xr:
		return "the main viewport is not an XR view"
	if interface == null or not interface.is_initialized():
		return "no XR interface is running"
	if interface.get_view_count() != 2:
		return "the XR interface has %d views, not two eyes" % interface.get_view_count()
	return ""


## A mirror added under `root`, or the reason there is none.
static func start(root: Viewport, interface: XRInterface) -> Variant:
	var why: String = unavailable_reason(root, interface)
	if why != "":
		return why
	var mirror: AcceptanceEyeMirror = AcceptanceEyeMirror.new()
	mirror.name = NODE_NAME
	mirror.xr = interface
	mirror.size = Vector2i(WIDTH_PX, WIDTH_PX)
	mirror.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	mirror.transparent_bg = false
	mirror.msaa_3d = root.msaa_3d
	mirror._camera = Camera3D.new()
	mirror._camera.projection = Camera3D.PROJECTION_FRUSTUM
	mirror._camera.keep_aspect = Camera3D.KEEP_HEIGHT
	mirror.add_child(mirror._camera)
	# Late, so the eye pose is the one the frame is drawn with.
	mirror.process_priority = 1000
	root.add_child(mirror)
	mirror._camera.current = true
	RenderingServer.viewport_set_measure_render_time(mirror.get_viewport_rid(), true)
	mirror.follow_eye()
	return mirror


## {"size", "width", "height", "offset"} of a Camera3D frustum (keep height)
## that draws what `eye` projects; `near` is the near plane both use. The
## off-axis eye frustum's edges at the near plane come from the matrix.
static func frustum_of(eye: Projection, near: float) -> Dictionary:
	var width: float = 2.0 * near / eye.x.x
	var height: float = 2.0 * near / eye.y.y
	return {"size": height, "width": width, "height": height,
		"offset": Vector2(eye.z.x * width * 0.5, eye.z.y * height * 0.5)}


## The mirror's pixel size for an eye frustum `width` by `height`: `WIDTH_PX` wide.
static func pixel_size(width: float, height: float) -> Vector2i:
	return Vector2i(WIDTH_PX, maxi(1, roundi(WIDTH_PX * height / width)))


func _process(_delta: float) -> void:
	ViewPartTimes.begin()
	follow_eye()
	drawn_frames += 1
	ViewPartTimes.lap(&"acceptance")


## Puts the camera at the left eye with its projection and the main camera's look.
func follow_eye() -> void:
	var main_camera: Camera3D = get_parent().get_viewport().get_camera_3d() if get_parent() != null else null
	if main_camera == null or xr == null or not xr.is_initialized():
		return
	var origin: Node3D = main_camera.get_parent() as Node3D
	var origin_transform: Transform3D = origin.global_transform if origin != null else Transform3D.IDENTITY
	_camera.near = main_camera.near
	_camera.far = main_camera.far
	_camera.cull_mask = main_camera.cull_mask
	_camera.environment = main_camera.environment
	_camera.attributes = main_camera.attributes
	var eye: Projection = xr.get_projection_for_view(AcceptanceEyePair.LEFT, float(size.x) / float(size.y),
		main_camera.near, main_camera.far)
	var frustum: Dictionary = frustum_of(eye, main_camera.near)
	var wanted_size: Vector2i = pixel_size(float(frustum["width"]), float(frustum["height"]))
	if size != wanted_size:
		size = wanted_size
	_camera.size = float(frustum["size"])
	_camera.frustum_offset = frustum["offset"]
	_camera.global_transform = xr.get_transform_for_view(AcceptanceEyePair.LEFT, origin_transform)


## Poses the mirror's renderer camera where the left eye is when `main_camera`
## is drawn at `pose`, without moving a node (as the checks pose theirs).
func pose_at(main_camera: Camera3D, pose: Transform3D) -> void:
	var view: Dictionary = eye_view(main_camera)
	if view.is_empty():
		return
	RenderingServer.camera_set_transform(_camera.get_camera_rid(), pose * (view["eye_in_camera"] as Transform3D))


## How the mirror draws relative to `main_camera`: {"eye_in_camera" (the left
## eye in the main camera's space), "projection" (the eye's off-axis one)}, or
## empty without a running XR interface. A check that measures where something
## lies in the mirror's picture must project with these, not with the main
## camera's own projection and pose (#2238: the room step's measured area sat
## left of and above the headlight's spot on the headset).
func eye_view(main_camera: Camera3D) -> Dictionary:
	if main_camera == null or xr == null or not xr.is_initialized():
		return {}
	var origin: Node3D = main_camera.get_parent() as Node3D
	var origin_transform: Transform3D = origin.global_transform if origin != null else Transform3D.IDENTITY
	var eye_in_camera: Transform3D = main_camera.global_transform.affine_inverse() \
		* xr.get_transform_for_view(AcceptanceEyePair.LEFT, origin_transform)
	return {"eye_in_camera": eye_in_camera, "projection": _camera.get_camera_projection()}


## The last drawn frame, tagged with its cost, or why there is none yet.
func read() -> Variant:
	if drawn_frames < 1:
		return "the mirror has drawn no frame yet"
	var started: int = Time.get_ticks_usec()
	var texture: ViewportTexture = get_texture()
	var image: Image = texture.get_image() if texture != null else null
	if image == null:
		return "the mirror's texture gave no image"
	var rid: RID = get_viewport_rid()
	image.set_meta(META_COST, cost(RenderingServer.viewport_get_measured_render_time_gpu(rid),
		RenderingServer.viewport_get_measured_render_time_cpu(rid), float(Time.get_ticks_usec() - started) / 1000.0))
	return image


## The mirror's cost for one picture, said in a step message.
static func cost(gpu_ms: float, cpu_ms: float, read_ms: float) -> Dictionary:
	return {"gpu_ms": snappedf(gpu_ms, 0.01), "cpu_ms": snappedf(cpu_ms, 0.01), "read_ms": snappedf(read_ms, 0.01)}


## "its draw 1.20 ms GPU, 0.30 ms CPU, read back in 4.10 ms" for `image`, or "".
static func cost_text(image: Image) -> String:
	if image == null or not image.has_meta(META_COST):
		return ""
	var spent: Dictionary = image.get_meta(META_COST)
	return "its draw %.2f ms GPU, %.2f ms CPU, read back in %.2f ms" % [float(spent["gpu_ms"]),
		float(spent["cpu_ms"]), float(spent["read_ms"])]
