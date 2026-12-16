class_name HubTreeFrame
extends Node3D

## A Workbench tree node's frame (#2470, CRF-3, CRW-2, PRF-1): one mesh that
## takes the shape of the square frame of a built node or the round frame of
## one that can be built now. Before #2470 a node held both, the square as
## four bars, so the Workbench's first drawing made five meshes a node where
## one does. The crafting moment grows this node, so its shape sits on a child.
##
## It names the meshes and materials it swaps between (`kept_meshes`,
## `kept_materials`), so `HubCensus` counts them as made with the node, not in
## the frame a craft first turns a node built (#1568).

## The frame's one mesh.
const SHAPE: String = "Shape"
const SQUARE_KIND: String = "square"
const ROUND_KIND: String = "round"

static var _square: ArrayMesh
static var _ring: TorusMesh

## The node's size across, in metres.
var size_m: float = 0.0
var _shape: MeshInstance3D
var _square_material: Material
var _round_material: Material


## A frame for a node `size` across: `square_color` built, `round_color` buildable.
func _init(size: float, square_color: Color, round_color: Color, layers: int) -> void:
	size_m = size
	_square_material = HubFlat.material(square_color)
	_round_material = HubFlat.material(round_color)
	_shape = MeshInstance3D.new()
	_shape.name = SHAPE
	_shape.layers = layers
	_shape.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_shape)


## Takes the square shape for `HubTreeView.BUILT`, the round one otherwise.
func shape_as(state: String) -> void:
	if state == HubTreeView.BUILT:
		var side: float = size_m * HubTreeView.SQUARE
		_shape.mesh = square_mesh()
		_shape.material_override = _square_material
		_shape.transform = Transform3D(Basis.from_scale(Vector3(side, side, 1.0)), Vector3(0.0, 0.0, HubTreeView.FRAME_Z_M))
		return
	# As `HubIcon` draws a ring: a torus pressed flat, facing +Z.
	var across: float = size_m * HubTreeView.ROUND
	var depth: float = HubIcon.THICK_M / (0.5 - HubIcon.RING_INNER)
	_shape.mesh = round_mesh()
	_shape.material_override = _round_material
	_shape.transform = Transform3D(Basis.from_scale(Vector3(across, across, depth)) * Basis(Vector3.RIGHT, PI * 0.5),
		Vector3(0.0, 0.0, HubTreeView.FRAME_Z_M))


## `SQUARE_KIND` or `ROUND_KIND` by the shape taken, or "" before any.
func kind() -> String:
	if _shape.mesh == null:
		return ""
	return SQUARE_KIND if _shape.mesh == square_mesh() else ROUND_KIND


func kept_meshes() -> Array[Mesh]:
	return [square_mesh(), round_mesh()]


func kept_materials() -> Array[Material]:
	return [_square_material, _round_material]


## A square frame one metre across, its bar `HubTreeView.SQUARE_BAR` of the
## side: the face the four bars drawn before #2470 showed the pilot.
static func square_mesh() -> ArrayMesh:
	if _square != null:
		return _square
	var outer: float = 0.5
	var inner: float = 0.5 - HubTreeView.SQUARE_BAR
	var z: float = HubIcon.THICK_M * 0.5
	var corners: Array[Vector2] = [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
	var points: PackedVector3Array = PackedVector3Array()
	for index: int in corners.size():
		var a: Vector2 = corners[index]
		var b: Vector2 = corners[(index + 1) % corners.size()]
		var quad: Array[Vector3] = [Vector3(a.x * outer, a.y * outer, z), Vector3(b.x * outer, b.y * outer, z),
			Vector3(b.x * inner, b.y * inner, z), Vector3(a.x * inner, a.y * inner, z)]
		# Clockwise seen from +Z, the side that faces the pilot.
		points.append_array([quad[0], quad[2], quad[1], quad[0], quad[3], quad[2]])
	var normals: PackedVector3Array = PackedVector3Array()
	for point: Vector3 in points:
		normals.append(Vector3.BACK)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	_square = ArrayMesh.new()
	_square.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return _square


## The round frame's ring, made as `HubIcon` makes one, one metre across.
static func round_mesh() -> TorusMesh:
	if _ring == null:
		_ring = TorusMesh.new()
		_ring.inner_radius = HubIcon.RING_INNER
		_ring.outer_radius = 0.5
		_ring.rings = HubIcon.SEGMENTS
		_ring.ring_segments = 4
	return _ring
