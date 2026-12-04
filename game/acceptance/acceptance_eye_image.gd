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
## Only the view is read: nothing here touches the session (ARC-1).

const NO_PICTURE: String = "no picture to sample"
const META_SOURCE: String = "source"
const SOURCE_VIEWPORT: String = "main viewport texture"
const SOURCE_LEFT_LAYER: String = "main viewport texture, left eye layer"
const SOURCE_DEVICE: String = "rendering device texture, left eye layer"
## The rendering-device formats read straight into an Image, as [Image format,
## bytes per pixel]; any other is named in the reason.
const DEVICE_FORMATS: Dictionary[int, Array] = {
	RenderingDevice.DATA_FORMAT_R8G8B8A8_UNORM: [Image.FORMAT_RGBA8, 4],
	RenderingDevice.DATA_FORMAT_R8G8B8A8_SRGB: [Image.FORMAT_RGBA8, 4],
	RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT: [Image.FORMAT_RGBAH, 8],
	RenderingDevice.DATA_FORMAT_R32G32B32A32_SFLOAT: [Image.FORMAT_RGBAF, 16],
}


## The eye image now, or why there is none. Headless draws nothing; that
## reason is kept as it was so the steps stay skipped off the headset.
static func grab() -> Variant:
	if DisplayServer.get_name() == "headless":
		return "headless display: nothing is drawn"
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return "no main viewport"
	return first_picture(live_sources(tree.root))


## The sources to try, in order: {"name": String, "read": Callable -> Image or String}.
static func live_sources(root: Viewport) -> Array[Dictionary]:
	var sources: Array[Dictionary] = [{"name": SOURCE_VIEWPORT, "read": func() -> Variant:
		var texture: ViewportTexture = root.get_texture()
		return texture.get_image() if texture != null else "the viewport has no texture"}]
	if root.use_xr:
		var texture: RID = RenderingServer.viewport_get_texture(root.get_viewport_rid())
		sources.append({"name": SOURCE_LEFT_LAYER, "read": func() -> Variant:
			return RenderingServer.texture_2d_layer_get(texture, AcceptanceEyePair.LEFT)})
		sources.append({"name": SOURCE_DEVICE, "read": func() -> Variant: return read_device_texture(texture)})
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


## [result, message] for a step whose image could not be read: a missing
## picture fails the step's sampling; any other reason (headless, no camera)
## stays skipped unless the step is required.
static func missing_verdict(step: AcceptanceStep, reason: String) -> Array:
	var fails: bool = is_no_picture(reason) or (step != null and step.required)
	return [AcceptanceReport.RESULT_FAIL if fails else AcceptanceReport.RESULT_SKIPPED, reason]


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
