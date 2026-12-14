class_name ExitIris
extends Node3D

## The carrier's hangar door at the exit (#1887, RUN-3, CRW-2, GFX-2, CMF-3,
## PRF-2, NAM-3): a pressure iris of overlapping metal blades standing in the
## exit ring, which stays as its rim. It is an original design: curved blades
## (`ExitIrisBlade`), each turning about its own pin on the rim, which close to
## a round opening and shut over the whole ring (#2230).
##
## At a level's start it is already open far enough that the ship has passed
## it, finishes opening behind the ship over the first seconds, then closes
## behind it and stays shut while the level is played (#1958). Once the
## level's objective is done (the reactor destroyed) it opens as a ship comes
## within `open_distance_m`, or at once when that is 0, and stays open through
## the escape; once the run has escaped it closes. Where the comfort preset
## asks for it (`close_in_fade`, set by whoever owns the preset; the view
## cannot read comfort settings), it does not swing shut in view after the
## escape: it stands still until the escape's fade is dark and is shut behind
## it. At launch it closes behind the ship, out of the pilot's view.
##
## It is handed a pose, the session's phase and its times, and reads and
## writes nothing of the simulation (MP-2). Every blade is one instance of one
## curved blade mesh in a single `MultiMesh`: one draw call, at most a few
## hundred triangles and no light (PRF-2). Its look, shape and times come from
## `exit_iris.json` (ARC-4). A skin pack's `exit` target dresses the blades'
## metal (`ExitSkin`, #1989).
##
## The iris point lies on the wall face, and the wall is on the iris's +Z
## side, behind the ship's start. The blades are stacked in front of it, on
## the mine side (-Z), the rearmost `wall_clearance_m` off the face: stacked
## round the face, as they were before #2230, half of them were inside the
## rock and only half the iris was drawn.

enum Phase {
	## The level is being flown and the reactor lives: shut after the launch.
	STARTED,
	## The objective is done (the reactor destroyed): the pilot is escaping,
	## and the iris opens once a ship comes near.
	ESCAPING,
	## The run escaped: the ship is home.
	ESCAPED,
}

const NODE_NAME: String = "ExitIris"
const BLADES_NAME: String = "Blades"

## The comfort preset's ask: close only once the view is dark.
var close_in_fade: bool = false
## Where the blades stand now, 0 closed to 1 open, and their angle.
var openness: float = 1.0
var blade_angle_deg: float = 90.0
var phase: Phase = Phase.STARTED
var blades: MultiMeshInstance3D
var radius: float
var look: Dictionary
## The blades' material, which a skin pack dresses.
var material: ShaderMaterial
## One blade's outline in its own space, pin at the origin (`ExitIrisBlade`).
var outline: PackedVector2Array


func _init(ring_radius: float = float(EscapeCueLook.shared()["exit_ring_radius_m"]),
		p_look: Dictionary = ExitIrisLook.shared()) -> void:
	name = NODE_NAME
	radius = ring_radius
	look = p_look
	# Lit metal a skin pack's `exit` target dresses in each blade's own space
	# (#1989); how open the iris stands is the blades' turn, never the pack's.
	material = ExitSkin.blade_material(look)
	outline = ExitIrisBlade.outline(radius, look)
	var multimesh: MultiMesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = ExitIrisBlade.mesh(outline, float(look["blade_thickness_m"]), material)
	multimesh.instance_count = int(look["blade_count"])
	blades = MultiMeshInstance3D.new()
	blades.name = BLADES_NAME
	blades.multimesh = multimesh
	blades.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(blades)
	show_openness(1.0)


## Puts the iris at `at`, the exit, turned as the ship started there: its
## blades lie across `facing`'s Z axis, as the ring's do.
func place(at: Vector3, facing: Basis) -> void:
	transform = Transform3D(facing, at)


## Shows `p_phase`: `level_seconds` since the level began; `opening_seconds`
## since it began to open for the escape (-1 before); once escaped,
## `escaped_seconds` since the escape (-1 before); `view_dark` is whether the
## fade covers the view.
func show_phase(p_phase: Phase, level_seconds: float, opening_seconds: float, escaped_seconds: float,
		view_dark: bool) -> void:
	phase = p_phase
	show_openness(openness_at(level_seconds, opening_seconds, escaped_seconds, look, close_in_fade, view_dark))


## Turns every blade to the angle for `p_openness`, 0 closed to 1 open.
func show_openness(p_openness: float) -> void:
	openness = clampf(p_openness, 0.0, 1.0)
	blade_angle_deg = angle_for(openness, look)
	for i: int in blades.multimesh.instance_count:
		blades.multimesh.set_instance_transform(i, blade_transform(i, blade_angle_deg))


## Blade `index` placed in the iris's space at `angle_deg`. The blade turns
## about its pin on the rim; at 0 its leading edge leaves the pin towards the
## centre, at 90 it lies along the rim outside the opening. Blades step along
## the axis by the gap so that none cuts through another, all on the mine side
## of the wall: the rearmost's back face `wall_clearance_m` in front of it.
func blade_transform(index: int, angle_deg: float) -> Transform3D:
	var count: int = int(look["blade_count"])
	var pin_angle: float = TAU * float(index) / float(count)
	var pin: Vector3 = Vector3(cos(pin_angle), sin(pin_angle), 0.0) * radius
	var along: float = pin_angle + PI - deg_to_rad(angle_deg)
	var turned: Basis = Basis(Vector3.BACK, along)
	return Transform3D(turned, pin + Vector3(0.0, 0.0, blade_depth(index)))


## How far blade `index`'s middle stands along the iris's axis: negative, in
## front of the wall, the first blade nearest it.
func blade_depth(index: int) -> float:
	var thickness: float = float(look["blade_thickness_m"])
	var step: float = thickness + float(look["blade_gap_m"])
	return -(float(look["wall_clearance_m"]) + thickness / 2.0 + float(index) * step)


## Blade `index`'s outline in the iris's plane at `angle_deg`.
func blade_outline(index: int, angle_deg: float) -> PackedVector2Array:
	var placed: Transform3D = blade_transform(index, angle_deg)
	var corners: PackedVector2Array = []
	for local: Vector2 in outline:
		var point: Vector3 = placed * Vector3(local.x, local.y, 0.0)
		corners.append(Vector2(point.x, point.y))
	return corners


## The radius of the clear circle the blades leave at `angle_deg`: the nearest
## any blade comes to the iris's axis. Every blade is the same turned about
## the axis, so the first one decides.
func aperture_m(angle_deg: float) -> float:
	var corners: PackedVector2Array = blade_outline(0, angle_deg)
	if Geometry2D.is_point_in_polygon(Vector2.ZERO, corners):
		return 0.0
	var nearest: float = INF
	for i: int in corners.size():
		var closest: Vector2 = Geometry2D.get_closest_point_to_segment(Vector2.ZERO, corners[i],
			corners[(i + 1) % corners.size()])
		nearest = minf(nearest, closest.length())
	return nearest


## Triangles the iris draws.
func triangle_count() -> int:
	return blades.multimesh.instance_count * ExitIrisBlade.triangle_count(look)


## The blades' angle for `p_openness`, 0 closed to 1 open.
static func angle_for(p_openness: float, p_look: Dictionary) -> float:
	return lerpf(float(p_look["closed_deg"]), float(p_look["open_deg"]), clampf(p_openness, 0.0, 1.0))


## How open the iris stands from its times: `level_seconds` since the level
## began, `opening_seconds` since it began to open for the escape and
## `escaped_seconds` since the escape (-1 for either before it).
##
## At launch it opens from `launch_openness` over `open_seconds`, then closes
## over `close_seconds` and stays shut. Asked to open for the escape, it opens
## from where it stands over `open_seconds`. After the escape it closes over
## `close_seconds` from where it stood at the escape, so it never opens again;
## with `fade_close` it stands still until the view is dark and is shut then.
static func openness_at(level_seconds: float, opening_seconds: float, escaped_seconds: float,
		p_look: Dictionary, fade_close: bool = false, view_dark: bool = false) -> float:
	if escaped_seconds < 0.0:
		return _before_escape(level_seconds, opening_seconds, p_look)
	var at_escape: float = _before_escape(level_seconds - escaped_seconds,
		opening_seconds - escaped_seconds if opening_seconds >= 0.0 else -1.0, p_look)
	if fade_close:
		return 0.0 if view_dark else at_escape
	return at_escape * (1.0 - _ease(escaped_seconds / float(p_look["close_seconds"])))


## How open the iris stands before any escape: the launch's opening and
## closing, or the opening for the escape once asked, whichever is more open.
static func _before_escape(level_seconds: float, opening_seconds: float, p_look: Dictionary) -> float:
	var open_s: float = float(p_look["open_seconds"])
	var start: float = float(p_look["launch_openness"])
	var launch: float = start + (1.0 - start) * _ease(level_seconds / open_s)
	if level_seconds > open_s:
		launch = 1.0 - _ease((level_seconds - open_s) / float(p_look["close_seconds"]))
	if opening_seconds < 0.0:
		return launch
	return maxf(launch, _ease(opening_seconds / open_s))


## Seconds from the level's start until the launch's closing is done and the
## iris stands shut.
static func launch_seconds(p_look: Dictionary) -> float:
	return float(p_look["open_seconds"]) + float(p_look["close_seconds"])


## Eased in and out, so the blades start and stop gently (CMF-3).
static func _ease(part: float) -> float:
	return smoothstep(0.0, 1.0, clampf(part, 0.0, 1.0))
