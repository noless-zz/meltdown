class_name AcceptanceEyeImage
extends RefCounted

## The one path every picture-reading acceptance step reads the eye image
## through (#1847, DEV-6, DEV-8, PRF-1, GFX-1, GFX-6). On 4 Dec seven steps
## (`view_not_flat`, `view_not_magnified`, `guide_lights`, `wall_centres`,
## `wall_centres_g2`, `wall_calm`, `wall_calm_g2`) measured an all-black,
## one-colour picture while the headset showed a full one. With XR on, the
## mobile renderer draws the eyes straight into the headset's swapchain, so the
## main viewport's own texture can be one that was never written. Such a
## sample is not a measurement: it is reported as "no picture to sample:
## <source>", never as a flat view or a measured 0.000.
##
## `grab` tries each source in `live_sources` in order and returns the first
## image that holds a picture, with the source's name in its "source" meta, or
## a String naming every source and why it gave nothing. The sources are tried
## in turn because which one the Quest's runtime fills is only known from a
## device run; the step message then says which one was read.
##
## On the Quest 3 all three read back blank (#1935): an OpenXR session draws
## into the runtime's swapchain. A step that reads the picture therefore also
## gets `AcceptanceEyeMirror`, a second camera at the left eye, started with
## the step and freed when it ends; it is tried after the three, and once they
## have all been blank in a step only the mirror is read, so the blank
## full-size read-backs are not paid on every sample. Where no source gives a
## picture the steps are skipped and say so, never passed (decision record 0005).
##
## Only the view is read: nothing here touches the session (ARC-1).

const NO_PICTURE: String = "no picture to sample"
const META_SOURCE: String = "source"
const SOURCE_VIEWPORT: String = "main viewport texture"
const SOURCE_LEFT_LAYER: String = "main viewport texture, left eye layer"
const SOURCE_DEVICE: String = "rendering device texture, left eye layer"
## Said with every skip for want of a picture: the gate lists such a step as a human check.
const HUMAN_CHECK: String = "not judged here: a human check on the headset"
## The rendering-device formats read straight into an Image, as [Image format,
## bytes per pixel]; any other is named in the reason.
const DEVICE_FORMATS: Dictionary[int, Array] = {
	RenderingDevice.DATA_FORMAT_R8G8B8A8_UNORM: [Image.FORMAT_RGBA8, 4],
	RenderingDevice.DATA_FORMAT_R8G8B8A8_SRGB: [Image.FORMAT_RGBA8, 4],
	RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT: [Image.FORMAT_RGBAH, 8],
	RenderingDevice.DATA_FORMAT_R32G32B32A32_SFLOAT: [Image.FORMAT_RGBAF, 16],
}

## The step's mirror, or null; why it was not started, or "".
static var mirror: AcceptanceEyeMirror = null
static var mirror_reason: String = ""
## Set once the main viewport's own sources were all blank in this step.
static var main_blank: bool = false
## Whether the step judges frame times: then no check may start the mirror (#2791).
static var frame_timed: bool = false


## Starts the mirror for a step that reads the picture, on a drawn XR view.
static func begin_step(step: AcceptanceStep) -> void:
	end_step()
	frame_timed = AcceptanceEyeMirror.measures_frame_times(step)
	if AcceptanceEyeMirror.wanted(step):
		start_mirror()


## Starts the step's mirror now, on a drawn XR view, or notes why there is none.
## A check that photographs what it built asks for it late (`AcceptanceScreenshots.mirror_for_pictures`).
static func start_mirror() -> void:
	if DisplayServer.get_name() == "headless" or (mirror != null and is_instance_valid(mirror)):
		return
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var started: Variant = AcceptanceEyeMirror.start(tree.root if tree != null else null, XRServer.primary_interface)
	if started is AcceptanceEyeMirror:
		mirror = started
	else:
		mirror_reason = str(started)


## Frees the step's mirror, so its cost ends with the step.
static func end_step() -> void:
	if mirror != null and is_instance_valid(mirror):
		mirror.get_parent().remove_child(mirror)
		mirror.queue_free()
	mirror = null
	mirror_reason = ""
	main_blank = false
	frame_timed = false


## For a check that poses the renderer's camera directly before `force_draw`:
## poses the mirror's camera the same way, so its picture shows that pose.
static func pose_mirror(camera: Camera3D, pose: Transform3D) -> void:
	if mirror != null and is_instance_valid(mirror):
		mirror.pose_at(camera, pose)


## The eye image now, or why there is none. Headless draws nothing; that
## reason is kept as it was so the steps stay skipped off the headset.
static func grab() -> Variant:
	if DisplayServer.get_name() == "headless":
		return "headless display: nothing is drawn"
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return "no main viewport"
	var live: AcceptanceEyeMirror = mirror if mirror != null and is_instance_valid(mirror) else null
	var got: Variant = drawn_part(first_picture(live_sources(tree.root, live, main_blank)))
	if live != null and got is Image and source_of(got as Image) == AcceptanceEyeMirror.SOURCE:
		main_blank = true
	return got


## `got` without what dynamic resolution left undrawn (#1614). The mirror is a
## viewport of its own, always drawn whole.
static func drawn_part(got: Variant) -> Variant:
	if not got is Image or source_of(got as Image) == AcceptanceEyeMirror.SOURCE:
		return got
	var part: Image = RenderRegion.crop(got as Image)
	part.set_meta(META_SOURCE, source_of(got as Image))
	return part


## The sources to try, in order: {"name": String, "read": Callable -> Image or String}.
## The mirror comes last, alone once the main viewport's were blank this step.
static func live_sources(root: Viewport, live_mirror: AcceptanceEyeMirror = null,
		skip_main: bool = false) -> Array[Dictionary]:
	var sources: Array[Dictionary] = []
	if not (skip_main and live_mirror != null):
		sources.append({"name": SOURCE_VIEWPORT, "read": func() -> Variant:
			var texture: ViewportTexture = root.get_texture()
			return texture.get_image() if texture != null else "the viewport has no texture"})
		if root.use_xr:
			var texture: RID = RenderingServer.viewport_get_texture(root.get_viewport_rid())
			sources.append({"name": SOURCE_LEFT_LAYER, "read": func() -> Variant:
				return RenderingServer.texture_2d_layer_get(texture, AcceptanceEyePair.LEFT)})
			sources.append({"name": SOURCE_DEVICE, "read": func() -> Variant: return read_device_texture(texture)})
	if live_mirror != null:
		sources.append({"name": AcceptanceEyeMirror.SOURCE, "read": live_mirror.read})
	elif root.use_xr and mirror_reason != "":
		sources.append({"name": "left-eye mirror camera", "read": func() -> Variant: return mirror_reason})
	return sources


## The first source's image that holds a picture, tagged with the source's name,
## or "no picture to sample: <source>: <why>; ..." naming each source tried.
static func first_picture(sources: Array[Dictionary]) -> Variant:
	var tried: Array[String] = []
	for source: Dictionary in sources:
		var got: Variant = (source["read"] as Callable).call()
		var why: String = blank_reason(got) if got is Image or got == null else str(got)
		if why == "":
			var image: Image = got
			image.set_meta(META_SOURCE, str(source["name"]))
			return image
		tried.append("%s: %s" % [source["name"], why])
	if tried.is_empty():
		tried.append("no source to read")
	return "%s: %s" % [NO_PICTURE, "; ".join(tried)]


## Why `image` holds no picture, or "" when it does: missing, zero size, or
## every byte exactly 0, which is a texture nothing wrote. A frame really drawn
## black still has its alpha set, so it is not blank and is judged as a picture.
static func blank_reason(image: Image) -> String:
	if image == null:
		return "no image"
	if image.is_empty() or image.get_width() <= 0 or image.get_height() <= 0:
		return "empty image (%d x %d)" % [image.get_width(), image.get_height()]
	var data: PackedByteArray = image.get_data()
	if data.is_empty():
		return "empty image data"
	for value: int in data:
		if value != 0:
			return ""
	return "every pixel is exactly 0 (%d x %d, a texture nothing wrote)" % [image.get_width(), image.get_height()]


## Why `got`, what a grab returned, is no picture to measure, or "" when it
## is one. A blank image is named with its source (#1847).
static func missing_reason(got: Variant) -> String:
	if not got is Image:
		return str(got)
	var blank: String = blank_reason(got as Image)
	if blank == "":
		return ""
	var source: String = source_of(got as Image)
	return "%s: %s: %s" % [NO_PICTURE, source if source != "" else "the eye image", blank]


## Whether a reason a step was given says the source had no picture.
static func is_no_picture(reason: Variant) -> bool:
	return reason is String and (reason as String).contains(NO_PICTURE)


## Where an image came from, or "" for one no source tagged (a test's own).
static func source_of(image: Image) -> String:
	return str(image.get_meta(META_SOURCE, "")) if image != null else ""


## [result, message] for a step whose image could not be read: skipped,
## never passed, unless the step is required (decision record 0005). A missing
## picture says plainly that the view was not judged and is a human check (#1935).
static func missing_verdict(step: AcceptanceStep, reason: String) -> Array:
	var fails: bool = step != null and step.required
	return [AcceptanceReport.RESULT_FAIL if fails else AcceptanceReport.RESULT_SKIPPED, skip_message(reason)]


## `reason`, with the human-check note when it says the source had no picture.
static func skip_message(reason: String) -> String:
	return "%s; %s" % [reason, HUMAN_CHECK] if is_no_picture(reason) and not reason.contains(HUMAN_CHECK) else reason


## "read from <source>" for a picture, with the mirror's cost when it was the source.
static func read_from(image: Image) -> String:
	var source: String = source_of(image)
	if source == "":
		return ""
	var spent: String = AcceptanceEyeMirror.cost_text(image)
	return "read from %s%s" % [source, "; %s" % spent if spent != "" else ""]


## Draw calls in the frame just rendered, the second evidence `view_not_flat`
## checks before calling a view flat; -1 where nothing is drawn (headless).
static func frame_draw_calls() -> float:
	if DisplayServer.get_name() == "headless":
		return RenderStats.NOT_READ
	return float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))


## Layer 0 of `texture`'s rendering-device texture, read back, or why not.
static func read_device_texture(texture: RID) -> Variant:
	var device: RenderingDevice = RenderingServer.get_rendering_device()
	if device == null:
		return "no rendering device (%s)" % RenderingServer.get_current_rendering_method()
	var rd_texture: RID = RenderingServer.texture_get_rd_texture(texture)
	if not rd_texture.is_valid() or not device.texture_is_valid(rd_texture):
		return "the viewport texture has no rendering-device texture"
	var format: RDTextureFormat = device.texture_get_format(rd_texture)
	if format.usage_bits & RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT == 0:
		return "the rendering-device texture cannot be copied from"
	if not DEVICE_FORMATS.has(format.format):
		return "rendering-device format %d is not read here" % format.format
	var data: PackedByteArray = device.texture_get_data(rd_texture, AcceptanceEyePair.LEFT)
	var image_format: Image.Format = DEVICE_FORMATS[format.format][0] as Image.Format
	if data.size() != format.width * format.height * int(DEVICE_FORMATS[format.format][1]):
		return "the rendering-device texture gave %d bytes for %d x %d" % [data.size(), format.width, format.height]
	return Image.create_from_data(format.width, format.height, false, image_format, data)
