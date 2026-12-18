class_name RenderRegion
extends RefCounted

## The part of each eye's picture dynamic resolution draws and shows (#1614,
## GFX-7, PRF-2, CMF-8). A lower render scale draws the whole view into a
## smaller rectangle of the eye buffer and tells the OpenXR compositor to show
## just that rectangle (`OpenXRAPIExtension.set_render_region`). What is drawn
## and what is shown are then always the same rectangle, so the view cannot be
## magnified, and no buffer is made anew when the scale changes.
##
## `Viewport.scaling_3d_scale` is not used, because of the zoom of #1503. It
## draws a smaller buffer and stretches all of it over the eye picture, while
## the compositor shows the render region. The OpenXR Vendors plugin sets that
## region every frame from the runtime's own advice
## (`xr/openxr/extensions/meta/dynamic_resolution`, on unless the project says
## otherwise). The region was drawn unscaled, stretched by 1 / scale and then
## shown at its old size. Both want the one region, so the project turns the
## plugin's off (`PLUGIN_SETTING`) and `RenderScaler` is the only one to set it.
##
## View only: the simulation never hears of it (ARC-3, MP-2).

const PLUGIN_SETTING: String = "xr/openxr/extensions/meta/dynamic_resolution"
## The whole eye picture, as the engine writes it.
const WHOLE: Rect2i = Rect2i()

## The share of the eye picture's width and height in use, for readers of the
## drawn picture (`crop`); (1, 1) when all of it is.
static var share: Vector2 = Vector2.ONE

## Where the eye picture's full size comes from (-> Vector2i) and where a
## region goes (Rect2i ->). Stand-ins in the tests; OpenXR otherwise.
var target_size: Callable = _openxr_target_size
var send: Callable = _openxr_send
## The region last sent, valid only when `_sent`.
var _region: Rect2i = WHOLE
var _sent: bool = false


## The region for `scale` of an eye picture of `target` pixels. `WHOLE` at
## full scale. It starts at the corner, as the runtime's own regions do.
static func for_scale(target: Vector2i, scale: float) -> Rect2i:
	if scale >= 1.0:
		return WHOLE
	var size: Vector2i = Vector2i((Vector2(target) * scale).floor())
	return Rect2i(Vector2i.ZERO, size.clamp(Vector2i.ONE, target))


## Draws and shows the next frame at `scale`. Returns the scale really in use:
## 1.0 while the headset has no eye picture yet.
func show(scale: float) -> float:
	var target: Vector2i = target_size.call()
	if target.x <= 0 or target.y <= 0:
		return 1.0
	var next: Rect2i = for_scale(target, scale)
	if not _sent or next != _region:
		send.call(next)
		_region = next
		_sent = true
	share = Vector2.ONE if next == WHOLE else Vector2(next.size) / Vector2(target)
	return scale


## Back to the whole picture, when the scaler leaves.
func reset() -> void:
	if _sent and _region != WHOLE:
		send.call(WHOLE)
	_sent = false
	_region = WHOLE
	share = Vector2.ONE


## The part of a picture read back from the headset's own viewport that was
## drawn and shown. The rest of it is left over from earlier frames.
static func crop(image: Image) -> Image:
	if share == Vector2.ONE or image == null or image.is_empty():
		return image
	var size: Vector2i = Vector2i((Vector2(image.get_size()) * share).round())
	return image.get_region(Rect2i(Vector2i.ZERO, size.clamp(Vector2i.ONE, image.get_size())))


static func _openxr_target_size() -> Vector2i:
	var openxr: OpenXRInterface = XRServer.find_interface("OpenXR") as OpenXRInterface
	return Vector2i(openxr.get_render_target_size()) if openxr != null and openxr.is_initialized() else Vector2i.ZERO


static func _openxr_send(region: Rect2i) -> void:
	# Also called when the rig leaves the tree, maybe after the session ended.
	var openxr: OpenXRInterface = XRServer.find_interface("OpenXR") as OpenXRInterface
	if openxr != null and openxr.is_initialized():
		OpenXRAPIExtension.new().set_render_region(region)
