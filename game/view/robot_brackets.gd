class_name RobotBrackets
extends Node3D

## A bright, unshaded bracket around every robot in view (#2446, CMB-3, CMB-6,
## PRF-4), so a robot in a dark corner is seen before the aim ring finds it.
## The robot the guns would hit (the aim ring's target, `AimReticle`) gets a
## larger bracket in its own colour. All brackets are instances of one
## `MultiMeshInstance3D`: one draw call for every robot, whatever their count.
##
## A robot gets a bracket exactly when `RobotView` drew it this frame: its node
## is shown only inside the eye's cone and in a box the level draws (#1382,
## #2237), so a robot behind the pilot or in a room behind the walls gets none.
## The bracket sits on the robot's drawn (blended) pose, faces the eye, and is
## pulled towards the eye by the robot's size so the robot's own body does not
## hide it; the walls still do, as it is drawn with the depth test.
##
## Nothing blinks (CMF-3): colour and size change only when the target does,
## and the alpha only with distance. The look is data (`RobotBracketsLook`,
## ARC-4). A frame fills the multimesh's kept buffer in place; only a robot
## count past its capacity grows it (PRF-2). View only: it reads the robot
## view's poses and the session's copies and writes nothing back (MP-2).

const NODE_NAME: String = "RobotBrackets"

var look: Dictionary = RobotBracketsLook.FALLBACK
## Brackets drawn by the last `show_brackets`, the target's included.
var shown_last: int = 0
## Whether the last `show_brackets` drew the target's bracket.
var target_shown_last: bool = false
## Counted over every `show_brackets` since `reset_counts`, for the acceptance check.
var frames_shown: int = 0
var most_shown: int = 0
## Frames on which the target's bracket showed beside at least one other.
var frames_target_with_others: int = 0

var _multimesh: MultiMesh = MultiMesh.new()
var _instance: MultiMeshInstance3D = MultiMeshInstance3D.new()
## What each slot was last given, kept beside the multimesh's buffer: the
## renderer's copy cannot be read back headless, and tests and checks read it.
var _transforms: Array[Transform3D] = []
var _colors: PackedColorArray = PackedColorArray()


## With no `p_look`, the shipped look file (or its fallback).
func _init(p_look: Dictionary = {}) -> void:
	name = NODE_NAME
	look = p_look if not p_look.is_empty() else RobotBracketsLook.load_file()
	_multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_multimesh.use_colors = true
	_multimesh.mesh = RobotBrackets.build_mesh(float(look["corner_share"]), float(look["line_share"]))
	_resize(int(look["capacity"]))
	_multimesh.visible_instance_count = 0
	_instance.name = "Brackets"
	_instance.multimesh = _multimesh
	_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_instance.material_override = RobotBrackets.make_material()
	_instance.visible = false
	add_child(_instance)


## Draws a bracket for each robot `robots` drew this frame. `current` is the
## session's copy of the robots `robots` was shown (same order); `target` is the
## index in it of the robot the guns would hit, or -1. `camera` is the eye's
## transform in this node's space.
func show_brackets(robots: RobotViewPool, current: Array[RobotState], target: int, camera: Transform3D) -> void:
	var count: int = mini(current.size(), robots.node_count())
	if count > _multimesh.instance_count:
		# Setting the count clears the buffer; every bracket is written below.
		_resize(maxi(count, _multimesh.instance_count * 2))
	var eye: Vector3 = camera.origin
	var facing: Basis = camera.basis.orthonormalized()
	var fade_start: float = look["fade_start_m"]
	var fade_end: float = look["fade_end_m"]
	var min_half_tan: float = tan(deg_to_rad(float(look["min_degrees"])) * 0.5)
	var shown: int = 0
	target_shown_last = false
	for index: int in count:
		var robot: RobotState = current[index]
		if robot == null or not robot.is_alive() or not robots.is_drawn(index):
			continue
		var drawn: Transform3D = robots.drawn_transform(index)
		var offset: Vector3 = drawn.origin - eye
		var distance: float = offset.length()
		if distance >= fade_end or distance < 1e-4:
			continue
		var size: float = drawn.basis.x.length()
		var side: float = maxf(size * 2.0 * float(look["margin"]), 2.0 * distance * min_half_tan)
		var is_target: bool = index == target
		var color: Color = look["target_color"] if is_target else look["color"]
		if is_target:
			side *= float(look["target_scale"])
			target_shown_last = true
		color.a *= 1.0 - clampf((distance - fade_start) / (fade_end - fade_start), 0.0, 1.0)
		var at: Vector3 = drawn.origin - offset / distance * minf(size, distance * 0.5)
		_transforms[shown] = Transform3D(facing.scaled_local(Vector3(side, side, 1.0)), at)
		_colors[shown] = color
		_multimesh.set_instance_transform(shown, _transforms[shown])
		_multimesh.set_instance_color(shown, color)
		shown += 1
	_multimesh.visible_instance_count = shown
	_instance.visible = shown > 0
	shown_last = shown
	_count(shown)


## The combat wiring's one call: `brackets` marks what `robots` drew of
## `current` for the eye at `camera`; with no camera nothing is marked.
static func feed(brackets: RobotBrackets, robots: RobotViewPool, current: Array[RobotState], target: int,
		camera: Node3D) -> void:
	if brackets == null or robots == null:
		return
	if camera == null:
		brackets.hide_brackets()
		return
	brackets.show_brackets(robots, current, target, NodePoints.transform_in(brackets, camera))


## Hides every bracket, as on a frame with no eye.
func hide_brackets() -> void:
	_multimesh.visible_instance_count = 0
	_instance.visible = false
	shown_last = 0
	target_shown_last = false


## Starts the acceptance counts over, as a new step begins.
func reset_counts() -> void:
	frames_shown = 0
	most_shown = 0
	frames_target_with_others = 0


## The one node that draws every bracket.
func instance() -> MultiMeshInstance3D:
	return _instance


## The colour of bracket `slot` as last drawn.
func bracket_color(slot: int) -> Color:
	return _colors[slot]


## The transform of bracket `slot` as last drawn.
func bracket_transform(slot: int) -> Transform3D:
	return _transforms[slot]


func _resize(capacity: int) -> void:
	_multimesh.instance_count = capacity
	_transforms.resize(capacity)
	_colors.resize(capacity)


func _count(shown: int) -> void:
	if shown > 0:
		frames_shown += 1
	most_shown = maxi(most_shown, shown)
	if target_shown_last and shown > 1:
		frames_target_with_others += 1


## The bracket's unit mesh: four corner marks of a square 1 m across in the
## xy plane, each two arms `corner_share` long and `line_share` thick.
static func build_mesh(corner_share: float, line_share: float) -> ArrayMesh:
	var points: PackedVector3Array = PackedVector3Array()
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var tip: Vector2 = corner * 0.5
		var along_x: Vector2 = Vector2(-corner.x * corner_share, 0.0)
		var along_y: Vector2 = Vector2(0.0, -corner.y * corner_share)
		var thick_x: Vector2 = Vector2(-corner.x * line_share, 0.0)
		var thick_y: Vector2 = Vector2(0.0, -corner.y * line_share)
		_quad(points, tip, tip + along_x, tip + along_x + thick_y, tip + thick_y)
		_quad(points, tip + thick_y, tip + thick_y + thick_x, tip + along_y + thick_x, tip + along_y)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Unshaded, coloured per instance, seen from both sides, in front of nothing
## the depth test says is nearer.
static func make_material() -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material


static func _quad(points: PackedVector3Array, a: Vector2, b: Vector2, c: Vector2, d: Vector2) -> void:
	for corner: Vector2 in [a, b, c, a, c, d]:
		points.append(Vector3(corner.x, corner.y, 0.0))
