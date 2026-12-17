class_name PickupBrackets
extends Node3D

## A bracket on every pickup worth flying to, in the robots' marker language
## (#2448, SLV-1, CRF-1, SKN-2, PRF-4): the dropped parts and weapons
## (`SalvageView`) and the component heaps (`ComponentView`). Each bracket is
## in its pickup's own colour, from the pickup's look row, and all of them are
## instances of one `MultiMeshInstance3D`: one draw call for every pickup.
##
## The robots' brackets are four corner marks of a square; these are the same
## marks turned a quarter of a right angle, four chevrons round a diamond, so a
## robot and a pickup are told apart by shape alone, without colour. The
## salvage ring (`SalvageRing`) still says when a part is in reach; this only
## says where pickups are.
##
## A pickup gets a bracket when its view drew it this frame (its node is
## shown only in a box the level draws, #1382), it lies in the eye's cone
## (`ViewCone`) and nearer than `fade_end_m`. The bracket sits on the drawn,
## blended pose, faces the eye and is pulled towards it by the pickup's size;
## the walls still hide it (depth test on). The alpha falls with distance
## from `fade_start_m`; nothing blinks (CMF-3).
##
## The look is data, the `pickups` object of the robots' bracket file
## (`PickupBracketsLook`, ARC-4). A frame fills the multimesh's kept buffer in
## place; only a pickup count past its capacity grows it (PRF-2). View only:
## it reads the views' nodes and the session's copies and writes nothing (MP-2).

const NODE_NAME: String = "PickupBrackets"

## The pickups' section of the bracket look, and the shared corner shape.
var look: Dictionary = PickupBracketsLook.FALLBACK
## Brackets drawn by the last `show_brackets`, and how many on parts or heaps.
var shown_last: int = 0
var salvage_shown_last: int = 0
var heaps_shown_last: int = 0
## Counted over every `show_brackets` since `reset_counts`, for the acceptance check.
var frames_shown: int = 0
var most_shown: int = 0
var frames_with_salvage: int = 0
var frames_with_heaps: int = 0

var _multimesh: MultiMesh = MultiMesh.new()
var _instance: MultiMeshInstance3D = MultiMeshInstance3D.new()
## What each slot was last given, kept beside the multimesh's buffer: the
## renderer's copy cannot be read back headless, and tests and checks read it.
var _transforms: Array[Transform3D] = []
var _colors: PackedColorArray = PackedColorArray()
## Set per frame by `show_brackets` for `_place`.
var _eye: Vector3 = Vector3.ZERO
var _facing: Basis = Basis.IDENTITY
var _cone: ViewCone = null
var _min_half_tan: float = 0.0


## With no `p_look`, the shipped bracket file (or its fallback): the whole
## file, as `RobotBracketsLook` gives it, for the shared corner shape.
func _init(p_look: Dictionary = {}) -> void:
	name = NODE_NAME
	var whole: Dictionary = p_look if not p_look.is_empty() else RobotBracketsLook.load_file()
	look = whole[PickupBracketsLook.KEY]
	_multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_multimesh.use_colors = true
	_multimesh.mesh = PickupBrackets.build_mesh(float(whole["corner_share"]), float(whole["line_share"]))
	_resize(int(look["capacity"]))
	_multimesh.visible_instance_count = 0
	_instance.name = "Brackets"
	_instance.multimesh = _multimesh
	_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_instance.material_override = RobotBrackets.make_material()
	_instance.visible = false
	add_child(_instance)


## Draws a bracket for each pickup `salvage` and `heaps` drew this frame that
## lies in view. `items` and `heap_items` are what the two views were last
## shown (same order as their nodes); `camera` is the eye's transform in this
## node's space, which is the views' space too.
func show_brackets(salvage: SalvageView, items: Array[SalvageItem], heaps: ComponentView,
		heap_items: Array[ComponentItem], camera: Transform3D) -> void:
	var salvage_count: int = mini(items.size(), salvage.node_count()) if salvage != null else 0
	var heap_count: int = mini(heap_items.size(), heaps.node_count()) if heaps != null else 0
	if salvage_count + heap_count > _multimesh.instance_count:
		# Setting the count clears the buffer; every bracket is written below.
		_resize(maxi(salvage_count + heap_count, _multimesh.instance_count * 2))
	_eye = camera.origin
	_facing = camera.basis.orthonormalized()
	_cone = ViewCone.of_camera(camera)
	_min_half_tan = tan(deg_to_rad(float(look["min_degrees"])) * 0.5)
	var shown: int = 0
	for index: int in salvage_count:
		var item: SalvageItem = items[index]
		if item != null and _place(salvage.node(index), salvage.look_for(item.part_id)["emission_color"], shown):
			shown += 1
	salvage_shown_last = shown
	for index: int in heap_count:
		var heap: ComponentItem = heap_items[index]
		if heap != null and _place(heaps.node(index), heaps.color_for(heap.kind_id), shown):
			shown += 1
	heaps_shown_last = shown - salvage_shown_last
	_multimesh.visible_instance_count = shown
	_instance.visible = shown > 0
	shown_last = shown
	_count()


## The combat wiring's one call: `brackets` marks what the two views drew of
## `items` and `heap_items` for the eye at `camera`; with no camera, nothing.
static func feed(brackets: PickupBrackets, salvage: SalvageView, items: Array[SalvageItem], heaps: ComponentView,
		heap_items: Array[ComponentItem], camera: Node3D) -> void:
	if brackets == null:
		return
	if camera == null:
		brackets.hide_brackets()
		return
	brackets.show_brackets(salvage, items, heaps, heap_items, NodePoints.transform_in(brackets, camera))


## Hides every bracket, as on a frame with no eye.
func hide_brackets() -> void:
	_multimesh.visible_instance_count = 0
	_instance.visible = false
	shown_last = 0
	salvage_shown_last = 0
	heaps_shown_last = 0


## Starts the acceptance counts over, as a new step begins.
func reset_counts() -> void:
	frames_shown = 0
	most_shown = 0
	frames_with_salvage = 0
	frames_with_heaps = 0


## The one node that draws every bracket.
func instance() -> MultiMeshInstance3D:
	return _instance


## The colour of bracket `slot` as last drawn.
func bracket_color(slot: int) -> Color:
	return _colors[slot]


## The transform of bracket `slot` as last drawn.
func bracket_transform(slot: int) -> Transform3D:
	return _transforms[slot]


## Writes slot `slot` for the pickup drawn by `node` in `kind_color`, if it is
## shown, in view and near enough. Returns whether it wrote one.
func _place(node: MeshInstance3D, kind_color: Color, slot: int) -> bool:
	if not node.visible:
		return false
	var drawn: Transform3D = node.transform
	var size: float = drawn.basis.x.length()
	if not ViewCone.holds(_cone, drawn.origin, size):
		return false
	var offset: Vector3 = drawn.origin - _eye
	var distance: float = offset.length()
	var fade_start: float = look["fade_start_m"]
	var fade_end: float = look["fade_end_m"]
	if distance >= fade_end or distance < 1e-4:
		return false
	var side: float = maxf(size * 2.0 * float(look["margin"]), 2.0 * distance * _min_half_tan)
	var color: Color = Color(kind_color, float(look["alpha"]))
	color.a *= 1.0 - clampf((distance - fade_start) / (fade_end - fade_start), 0.0, 1.0)
	var at: Vector3 = drawn.origin - offset / distance * minf(size, distance * 0.5)
	_transforms[slot] = Transform3D(_facing.scaled_local(Vector3(side, side, 1.0)), at)
	_colors[slot] = color
	_multimesh.set_instance_transform(slot, _transforms[slot])
	_multimesh.set_instance_color(slot, color)
	return true


func _resize(capacity: int) -> void:
	_multimesh.instance_count = capacity
	_transforms.resize(capacity)
	_colors.resize(capacity)


func _count() -> void:
	if shown_last > 0:
		frames_shown += 1
	if salvage_shown_last > 0:
		frames_with_salvage += 1
	if heaps_shown_last > 0:
		frames_with_heaps += 1
	most_shown = maxi(most_shown, shown_last)


## The bracket's unit mesh: the robots' four corner marks
## (`RobotBrackets.build_mesh`) turned 45 degrees in their plane and drawn in
## by the same 1/sqrt(2), so the chevrons point up, down, left and right round
## a diamond that spans the same 1 m as the robots' square.
static func build_mesh(corner_share: float, line_share: float) -> ArrayMesh:
	var square: ArrayMesh = RobotBrackets.build_mesh(corner_share, line_share)
	var arrays: Array = square.surface_get_arrays(0)
	var turn: Transform3D = Transform3D(Basis(Vector3.BACK, PI / 4.0).scaled(Vector3.ONE / sqrt(2.0)), Vector3.ZERO)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for index: int in points.size():
		points[index] = turn * points[index]
	arrays[Mesh.ARRAY_VERTEX] = points
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
