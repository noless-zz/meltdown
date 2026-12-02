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

## The uniform the shader multiplies veins and dots by.
const PARAMETER: String = "fine_detail"
## A camera jump longer than this in one frame is a respawn or a level switch,
## not flight, so that frame is not a speed sample.
const MAX_STEP_M: float = 5.0

## The view's speed in the last frame that measured one, metres a second.
static var speed_mps: float = 0.0
static var _tracked: Array[WeakRef] = []
static var _frame: int = -1
static var _eye: Vector3 = Vector3.ZERO
static var _has_eye: bool = false


## How much of the fine detail shows at `speed` metres a second under
## `values`, a `LevelWallMaterial` theme: 1 up to the start speed, falling
## smoothly to the floor over the span, the floor beyond. Never rises with speed.
static func amount(values: Dictionary, speed: float) -> float:
	var start: float = float(values.get("fine_fade_start_mps", LevelWallMaterial.NEUTRAL["fine_fade_start_mps"]))
	var span: float = float(values.get("fine_fade_span_mps", LevelWallMaterial.NEUTRAL["fine_fade_span_mps"]))
	var floor_value: float = float(values.get("fine_fade_floor", LevelWallMaterial.NEUTRAL["fine_fade_floor"]))
	var through: float = smoothstep(start, start + maxf(span, 1e-3), speed)
	return lerpf(1.0, clampf(floor_value, 0.0, 1.0), through)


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


## `follow` from the camera of `node`'s viewport, if it has one.
static func follow_camera(node: Node, delta: float) -> void:
	if not node.is_inside_tree():
		return
	var camera: Camera3D = node.get_viewport().get_camera_3d()
	if camera != null:
		follow(camera.global_position, delta, Engine.get_process_frames())


## Forgets the last eye and speed, so the next frame starts from rest; for
## tests and a fresh scene.
static func reset() -> void:
	speed_mps = 0.0
	_frame = -1
	_has_eye = false


static func _prune() -> void:
	_tracked = _tracked.filter(func(entry: WeakRef) -> bool: return entry.get_ref() != null)
