class_name SecondarySight
extends Node3D

## The secondaries' own sight (#3157, CMB-1, CMB-6): an open diamond on the
## line of the ship's nose, where a secondary fired now would strike. Look-aim
## turns the primaries and their ring (`AimReticle`) but never the secondaries,
## so with the head to the side the ring no longer says where a secondary goes.
##
## It stands on what the shot would strike (`SecondarySightLine`), or where a
## flare would stick when only flares are left to fire (#3339), at full
## alpha, so its stereo depth is that of the target; with nothing within range
## it stands at the look's distance, dimmed, as the ring does. It is scaled with
## its distance and so keeps one apparent size. With no round to fire there is
## no sight. Only reads state (ARC-3, MP-2); the look is a data file
## (`SecondarySightLook`, ARC-4).

## Never nearer than this, metres: a robot touching the ship would put it in the eye.
const NEAREST_M: float = 0.5
const CORNERS: int = 4

var look: Dictionary = SecondarySightLook.FALLBACK
## Whether the last `show_sight` found something the shot would strike (full alpha).
var strikes: bool = false
## The sight's distance from the ship after the last `show_sight`, in metres.
var shown_distance: float = 0.0

var _outline: MeshInstance3D = null
var _material: StandardMaterial3D = null


## With no `p_look`, the shipped look file (or its fallback).
func _init(p_look: Dictionary = {}) -> void:
	name = "SecondarySight"
	look = p_look if not p_look.is_empty() else SecondarySightLook.load_file()
	visible = false
	shown_distance = float(look["distance_m"])
	# A torus of four rings is a square outline with a corner on each axis.
	var torus: TorusMesh = TorusMesh.new()
	torus.outer_radius = float(look["radius_m"])
	torus.inner_radius = torus.outer_radius - float(look["thickness_m"])
	torus.rings = CORNERS
	torus.ring_segments = 8
	_material = StandardMaterial3D.new()
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	# Drawn over the walls, as the ring is: it stands on the wall itself.
	_material.no_depth_test = true
	_material.albedo_color = dimmed_color()
	_outline = MeshInstance3D.new()
	_outline.name = "Outline"
	_outline.mesh = torus
	_outline.material_override = _material
	_outline.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The torus lies in its xz plane; a quarter about x turns it to face along
	# -z, then the shape's own turn about the line of sight.
	var turn: float = deg_to_rad(SecondarySightLook.SHAPES[look["shape"]])
	_outline.transform = Transform3D(Basis(Vector3.BACK, turn) * Basis(Vector3.RIGHT, PI / 2.0), Vector3.ZERO)
	add_child(_outline)


## Places the sight for `ship` (a session copy) drawn at `pose`, in the level of
## `sim` with the drawn `robots` and `teammates`
## (`SecondarySightLine.teammates_in_play`). Hidden without a round to fire, and
## whenever `shown` is false: the caller passes whether the ring is.
func show_sight(pose: Transform3D, ship: ShipState, sim: Sim, robots: Array[RobotState], shown: bool = true,
		teammates: Array[Vector4] = []) -> void:
	var reach: float = SecondarySightLine.reach_of(ship) if shown else 0.0
	visible = reach > 0.0
	if not visible:
		return
	var nose: Vector3 = AimReticle.aim_axis(pose, LookAim.NOSE)
	var distance: float = SecondarySightLine.strike_distance(sim, robots, pose.origin, nose, reach, teammates,
		SecondarySightLine.only_flares(ship))
	strikes = distance >= 0.0
	shown_distance = maxf(distance, NEAREST_M) if strikes else float(look["distance_m"])
	var at: Transform3D = AimReticle.placed(pose, LookAim.NOSE, shown_distance)
	at.basis = at.basis * Basis.from_scale(Vector3.ONE * (shown_distance / float(look["distance_m"])))
	transform = at
	_material.albedo_color = look["color"] if strikes else dimmed_color()


## The look's colour with its alpha scaled by `dim_alpha`.
func dimmed_color() -> Color:
	var color: Color = look["color"]
	color.a *= float(look["dim_alpha"])
	return color


## The colour the sight is drawn in now.
func shown_color() -> Color:
	return _material.albedo_color


## The drawn outline, for tests and checks.
func outline() -> MeshInstance3D:
	return _outline
