class_name RenderScaler
extends Node

## Applies dynamic resolution scaling to the headset's picture (#1417, GFX-7,
## PRF-2, PRF-3). Hangs under the rig (`XRRig.build`). Each frame it hands
## the last frame's CPU and GPU time and the headset's refresh rate to a
## `RenderScaleController` and draws at the answer through a `RenderRegion`:
## a smaller rectangle of the eye picture, which is also the one shown. The
## viewport's own `scaling_3d_scale` is held at exactly 1.0, on or off: on the
## Quest a lower value magnified the picture (#1503, `RenderRegion`).
## `OpenXRInterface.render_target_size_multiplier` is not used: every change
## makes the headset's eye pictures anew (`FoveationSwapchain`).
##
## The headset's model picks the bounds (#2655, PLT-3, `RenderScaleTable`): the
## first headset frame is drawn at the ceiling, and the log names the model and
## the row in use.
##
## Held at 1.0 while foveation is on (#2758): the runtime's density map covers
## the whole eye picture, sharpest at its middle, and the engine does not tell
## it of the smaller rectangle, so the sharp part would sit off the view's.
##
## Only while the viewport renders to the headset (`use_xr`). In the flat
## build it does nothing and the scale stays 1.0. With the table off the whole
## picture is drawn and no render times are measured. View only: it never
## reads or writes simulation state (ARC-3, MP-2).

const NODE_NAME: String = "RenderScaler"
## Used when the runtime does not report its rate yet (PRF-1's default).
const FALLBACK_HZ: float = 90.0

## Processes after every other node, so the scripts' `_process` time it
## measures (`RenderFrameTimes`) covers theirs (#1509).
const PROCESS_LAST: int = 1000000

## The scale the headset is drawn at now, for the dev menu's Render scale row
## and the acceptance frame budget; 1.0 when no scaler runs.
static var in_use: float = 1.0
## The headset model and the row of bounds it runs on, for the dev menu's row;
## "" until a headset frame is drawn.
static var headset_text: String = ""
## The last headset frames the controller was fed, for the m6 `render_scale`
## step (#1509).
static var recent: RenderScaleSamples = RenderScaleSamples.new()

var controller: RenderScaleController
## Each frame's CPU time without the wait for the display (#1509).
var frame_times: RenderFrameTimes = RenderFrameTimes.new()
## Where the scale goes (#1614).
var region: RenderRegion = RenderRegion.new()
var _measuring: RID = RID()
var _named: bool = false


func _init(p_controller: RenderScaleController = null) -> void:
	name = NODE_NAME
	controller = p_controller if p_controller != null else RenderScaleController.load_file()
	process_priority = PROCESS_LAST


func _enter_tree() -> void:
	var tree: SceneTree = get_tree()
	if not tree.process_frame.is_connected(frame_times.begin_process):
		tree.process_frame.connect(frame_times.begin_process)


func _process(_delta: float) -> void:
	ViewPartTimes.begin()
	tick(get_viewport())
	ViewPartTimes.lap(&"render_scaler")


## One frame on `viewport`. Public for the tests.
func tick(viewport: Viewport) -> void:
	if viewport == null or not viewport.use_xr:
		return
	_name_headset()
	if not controller.table.enabled:
		apply(viewport, 1.0)
		return
	var rid: RID = viewport.get_viewport_rid()
	if _measuring != rid:
		# The times read back start with the next frame; this one has none.
		RenderingServer.viewport_set_measure_render_time(rid, true)
		_measuring = rid
		# A headset's ceiling holds from its first frame (PLT-3).
		apply(viewport, 1.0 if is_held(viewport) else controller.scale)
		return
	# Not TIME_PROCESS: it spans the draw and the wait for the display (#1509).
	var cpu_ms: float = frame_times.read_cpu_ms(rid)
	var gpu_ms: float = RenderFrameTimes.read_gpu_ms(rid)
	var hz: float = refresh_hz()
	var next_scale: float = 1.0 if is_held(viewport) else controller.advance(cpu_ms, gpu_ms, hz)
	recent.add(cpu_ms, gpu_ms, in_use, hz)  # The scale this frame was drawn at.
	apply(viewport, next_scale)


## Whether foveation draws `viewport`, so its whole picture must be used.
static func is_held(viewport: Viewport) -> bool:
	return viewport.vrs_mode == Viewport.VRS_XR


## Draws `viewport` at `scale` when it renders to the headset; a flat viewport
## is left alone. Public for the tests.
func apply(viewport: Viewport, scale: float) -> void:
	if viewport == null or not viewport.use_xr:
		return
	if viewport.scaling_3d_scale != 1.0:
		viewport.scaling_3d_scale = 1.0
	in_use = region.show(scale)


func _name_headset() -> void:
	if _named:
		return
	_named = true
	var table: RenderScaleTable = controller.table
	headset_text = table.headset_text()
	print("Meltdown: render scale for %s: %s" % [headset_text,
		"%.2f to %.2f" % [table.floor_scale, table.ceiling] if table.enabled else "off, always 1.00"])


## The rate the headset runs at, or `FALLBACK_HZ` before it reports one.
static func refresh_hz() -> float:
	var openxr: OpenXRInterface = XRServer.find_interface("OpenXR") as OpenXRInterface
	var rate: float = openxr.get_display_refresh_rate() if openxr != null and openxr.is_initialized() else 0.0
	return rate if rate > 0.0 else FALLBACK_HZ


func _exit_tree() -> void:
	region.reset()
	in_use = 1.0
	headset_text = ""
	_named = false
	var tree: SceneTree = get_tree()
	if tree != null and tree.process_frame.is_connected(frame_times.begin_process):
		tree.process_frame.disconnect(frame_times.begin_process)
