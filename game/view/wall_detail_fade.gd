class_name WallDetailFade
extends RefCounted

## Dims the mine walls' fine detail, the self-lit veins and dots, while the
## view moves fast (#1715, CMF-1, GFX-2). After minutes of fast flight the
## owner felt close to motion sick: many small bright marks streaming past at
## the edge of view are a known cause. At rest and at cruising speed the walls
## keep their detail; above `fine_fade_start_mps` it dims, reaching
## `fine_fade_floor` of its glow `fine_fade_span_mps` faster, easing over
## `fine_fade_smooth_s`. All four are `LevelWallMaterial` values, so the theme
## file or a skin pack tunes them (ARC-4); they ride on each wall material as
## uniforms and are read back from there, so a pack switch takes effect at once.
##
## The speed is the view's own: how far the camera moved since the last frame,
## measured in the view and never read from or written to the simulation
## (ARC-3, MP-2). Every wall material registers here when built
## (`LevelLookMaterials.wall_material`); whichever drawn view comes first in a
## frame (`LevelView`, `TestTunnel`) calls `follow_camera`, and the rest of that
## frame is a no-op, so the fade is worked out once a frame.
##
## Rock soften (#2274, CMF-1, GFX-6) is the owner's question to test, not a
## decided feature: does rock grain that softens in fast flight, while plain
## industrial surfaces stay clear, feel better? A dev menu switch, off by
## default and in no comfort preset, sets `rock_soften_on`; the fade then also
## eases `rock_soften` on every wall from 0 to `ROCK_MOST` over the same speeds
## as the veins' fade. The shader (`rock_keep` in `level_wall_detail.gdshaderinc`)
## lowers the rock's noise grain, dents, strata and veins by it, more at the
## edges of each eye's view than at its middle, and leaves metal plates,
## plating, seams, grid lines, bevels and dots alone. It weakens detail in the
## material; nothing reads the screen. `rock_detail` is the shader's sum, for tests.

## The uniform the shader multiplies veins and dots by.
const PARAMETER: String = "fine_detail"
## A camera jump longer than this in one frame is a respawn or a level switch,
## not flight, so that frame is not a speed sample.
const MAX_STEP_M: float = 5.0

## The uniform the shader softens rock detail by, 0 (switch off) to `ROCK_MOST`.
const ROCK_PARAMETER: String = "rock_soften"
## The most rock detail taken away, at full speed at the edge of the view.
## 0.85 at first (#2274); all of it since #2517, so the test shows plainly.
const ROCK_MOST: float = 1.0
## The share of that taken away in the middle of the view, where the pilot looks.
## 0.35 at first (#2274) left the middle's veins at 0.8 of their glow with the
## switch off: down the tunnel at speed the only veins still drawn are in the
## middle (the side walls' veins are already gone to their own blur fade), so
## the owner could not tell (#2517). 0.8 keeps 0.2 at the very middle and
## measures under half just around it (the `rock_soften` acceptance check).
const ROCK_CENTRE: float = 0.8
## From the middle of an eye's view (0) to its side edge (1): the soften grows
## from `ROCK_CENTRE` of the most at `ROCK_EDGE_FROM` to all of it at `ROCK_EDGE_TO`.
const ROCK_EDGE_FROM: float = 0.3
const ROCK_EDGE_TO: float = 0.9

## The dev switch (#2274): off unless the pilot turns it on in the dev menu.
static var rock_soften_on: bool = false
## The view's speed in the last frame that measured one, metres a second.
static var speed_mps: float = 0.0
static var _tracked: Array[WeakRef] = []
static var _frame: int = -1
static var _eye: Vector3 = Vector3.ZERO
static var _has_eye: bool = false
## `WatchEye.cuts` and the camera of the last `follow_from` (#3196).
static var _cut: int = 0
static var _camera_id: int = 0


## How much of the fine detail shows at `speed` metres a second under
## `values`, a `LevelWallMaterial` theme: 1 up to the start speed, falling
## smoothly to the floor over the span, the floor beyond. Never rises with speed.
static func amount(values: Dictionary, speed: float) -> float:
	var start: float = float(values.get("fine_fade_start_mps", LevelWallMaterial.NEUTRAL["fine_fade_start_mps"]))
	var span: float = float(values.get("fine_fade_span_mps", LevelWallMaterial.NEUTRAL["fine_fade_span_mps"]))
	var floor_value: float = float(values.get("fine_fade_floor", LevelWallMaterial.NEUTRAL["fine_fade_floor"]))
	var through: float = smoothstep(start, start + maxf(span, 1e-3), speed)
	return lerpf(1.0, clampf(floor_value, 0.0, 1.0), through)


## How much rock detail the switch takes away at `speed` under `values`:
## 0 while it is off, else 0 up to the fade's start speed, rising smoothly to
## `ROCK_MOST` over its span.
static func rock_soften(values: Dictionary, speed: float) -> float:
	if not rock_soften_on:
		return 0.0
	var start: float = float(values.get("fine_fade_start_mps", LevelWallMaterial.NEUTRAL["fine_fade_start_mps"]))
	var span: float = float(values.get("fine_fade_span_mps", LevelWallMaterial.NEUTRAL["fine_fade_span_mps"]))
	return ROCK_MOST * smoothstep(start, start + maxf(span, 1e-3), speed)


## The share of rock detail the shader keeps under `soften`, `from_centre` of
## the way from the view's middle to its edge; a metal plate keeps all of it.
## Mirrors `rock_keep` in `level_wall_detail.gdshaderinc`.
static func rock_detail(soften: float, from_centre: float, metal: bool) -> float:
	if metal:
		return 1.0
	var edge: float = smoothstep(ROCK_EDGE_FROM, ROCK_EDGE_TO, from_centre)
	return 1.0 - clampf(soften, 0.0, 1.0) * lerpf(ROCK_CENTRE, 1.0, edge)


## The values the fade reads from `material`'s uniforms, as theme keys; a
## uniform never set takes the neutral value (no fade).
static func values_of(material: ShaderMaterial) -> Dictionary:
	var values: Dictionary = {}
	for key: String in ["fine_fade_start_mps", "fine_fade_span_mps", "fine_fade_floor", "fine_fade_smooth_s"]:
		var set_value: Variant = material.get_shader_parameter(LevelWallMaterial.UNIFORMS[key])
		values[key] = float(set_value) if set_value != null else float(LevelWallMaterial.NEUTRAL[key])
	return values


## One step of `material`'s fade towards the amount for `speed`, `delta`
## seconds after the last; returns the new amount.
static func ease_material(material: ShaderMaterial, speed: float, delta: float) -> float:
	var values: Dictionary = values_of(material)
	var target: float = amount(values, speed)
	var now: Variant = material.get_shader_parameter(PARAMETER)
	var current: float = float(now) if now != null else 1.0
	var smooth: float = float(values["fine_fade_smooth_s"])
	var follow: float = 1.0 if smooth <= 0.0 else 1.0 - exp(-maxf(delta, 0.0) / smooth)
	var next: float = lerpf(current, target, follow)
	material.set_shader_parameter(PARAMETER, next)
	var soften_now: Variant = material.get_shader_parameter(ROCK_PARAMETER)
	var soften: float = float(soften_now) if soften_now != null else 0.0
	var soften_target: float = rock_soften(values, speed)
	if soften_now != null or soften_target > 0.0:
		var eased: float = lerpf(soften, soften_target, follow)
		# Back to exactly 0 once nearly there, so off draws exactly as before.
		material.set_shader_parameter(ROCK_PARAMETER, 0.0 if eased < 1e-3 and soften_target == 0.0 else eased)
	return next


## Makes `material` follow the view's speed from the next frame on.
static func track(material: ShaderMaterial) -> void:
	_prune()
	_tracked.append(weakref(material))


## How many tracked materials are still alive; for tests.
static func tracked_count() -> int:
	_prune()
	return _tracked.size()


## Once a frame: the view's speed from the eye's move since the last frame,
## then every tracked material eased towards its amount. `eye` is the camera's
## global position, `frame` the process frame it belongs to.
static func follow(eye: Vector3, delta: float, frame: int) -> void:
	if frame == _frame:
		return
	_frame = frame
	if _has_eye and delta > 0.0:
		var step: float = eye.distance_to(_eye)
		if step <= MAX_STEP_M:
			speed_mps = step / delta
	_eye = eye
	_has_eye = true
	_prune()
	for entry: WeakRef in _tracked:
		ease_material(entry.get_ref() as ShaderMaterial, speed_mps, delta)


## `follow` from the eye the mine is drawn for (`WatchEye`), if there is one.
static func follow_camera(node: Node, delta: float) -> void:
	if not node.is_inside_tree():
		return
	var camera: Camera3D = WatchEye.of(node)
	if camera != null:
		follow_from(camera, delta, Engine.get_process_frames())


## `follow` from `camera`. The way to a place the picture cuts to is no speed
## (#3196). When the watching starts or ends the walls are at once as at rest,
## which is how a pilot who is out left them.
static func follow_from(camera: Camera3D, delta: float, frame: int) -> void:
	if _cut != WatchEye.cuts:
		_cut = WatchEye.cuts
		_has_eye = false
		if camera.get_instance_id() != _camera_id:
			speed_mps = 0.0
			_frame = -1
			delta = INF
	_camera_id = camera.get_instance_id()
	follow(camera.global_position if camera.is_inside_tree() else camera.transform.origin, delta, frame)


## Forgets the last eye and speed, so the next frame starts from rest; for
## tests and a fresh scene.
static func reset() -> void:
	speed_mps = 0.0
	_frame = -1
	_has_eye = false


static func _prune() -> void:
	_tracked = _tracked.filter(func(entry: WeakRef) -> bool: return entry.get_ref() != null)
