class_name DevMenuCover
extends RefCounted

## Hides what would show through the dev menu's plate (#1548, CRW-2, CMF-8).
## The plate is opaque and drawn without a depth test after the scene, so it
## covers whatever is drawn the usual way. What it cannot cover is drawn the
## same way it is, over everything at a top render priority: the shaft panel,
## the end screens, the flat hub panel, control labels, the aim reticle, the
## secondaries' sight. Those would draw on top of the menu wherever they fall behind it.
##
## So while the menu shows outside the mine (base, shaft choice, end screens),
## each such node that is farther from the eye than the plate and whose box,
## seen from the eye, falls on the plate is hidden, and shown again as soon as
## it no longer does or the menu closes. Hiding clears the node's render
## layers and closing gives them back, so nothing that shows or hides these
## nodes for its own reasons is overridden. Nodes in front of the plate, as
## the controllers' labels and the aim ray are, stay. In flight nothing is
## hidden, so the mine's scene is never walked.
##
## The scene is walked once, as the menu opens. What comes into it after that, a
## co-op pilot's vote on a shaft's card (#3302), the tree tells of (`node_added`), so
## no later frame walks it. `follow` is the frame's last work, after everything that
## writes, moves or adds words, whose size `DevMenuCoverBox` measures.
##
## Presentation only: reads no input or comfort setting and writes no
## simulation state (ARC-3, MP-2); it moves nothing (CMF-8).

## Instance id -> the node, for each node that draws over the plate, found at open.
var _candidates: Dictionary[int, GeometryInstance3D] = {}
## Instance id -> the node's own layers, for each node hidden now.
var _kept_layers: Dictionary[int, int] = {}
var _collected: bool = false
## How big each candidate is.
var _boxes: DevMenuCoverBox = DevMenuCoverBox.new()
## Instance ids of the nodes that came into the tree since the last `follow`.
var _added: Array[int] = []
## The tree that tells of them, or null outside one.
var _tree: SceneTree = null


## Once a frame while `menu` shows: hides what falls behind its `plate` as seen
## from `eye` (a pose in the menu's parent space), outside the mine only.
func follow(menu: Node3D, plate: MeshInstance3D, eye: Transform3D, place: String) -> void:
	if place == DevMenuPlaces.MINE or not plate.visible:
		uncover()
		return
	var top: Node = top_of(menu)
	if not _collected:
		_collect(top, menu)
	_take_added(menu)
	var parent: Node = menu.get_parent()
	var into_top: Transform3D = HubScreenMeasure.in_space_of(parent as Node3D, top) \
		if parent is Node3D else Transform3D.IDENTITY
	var eye_at: Vector3 = (into_top * eye).origin
	var plate_at: Transform3D = HubScreenMeasure.in_space_of(plate, top)
	for id: int in _candidates.keys():
		var node: GeometryInstance3D = _candidates[id]
		if not is_instance_valid(node):
			_candidates.erase(id)
			_kept_layers.erase(id)
			_boxes.forget(id)
			continue
		var covered: bool = falls_behind(eye_at, plate_at, corners_in(node, top, _boxes.of(node)))
		if covered and not _kept_layers.has(id):
			_kept_layers[id] = node.layers
			node.layers = 0
		elif not covered and _kept_layers.has(id):
			node.layers = _kept_layers[id]
			_kept_layers.erase(id)


## Shows again everything hidden, with its own layers; the next `follow` looks afresh.
func uncover() -> void:
	for id: int in _kept_layers:
		var node: GeometryInstance3D = _candidates.get(id) as GeometryInstance3D
		if is_instance_valid(node):
			node.layers = _kept_layers[id]
	_kept_layers.clear()
	_candidates.clear()
	_boxes.clear()
	_added.clear()
	if _tree != null and _tree.node_added.is_connected(_on_node_added):
		_tree.node_added.disconnect(_on_node_added)
	_tree = null
	_collected = false


## Whether `node` is hidden behind the plate now.
func is_hidden(node: GeometryInstance3D) -> bool:
	return node != null and _kept_layers.has(node.get_instance_id())


## The nodes hidden now.
func hidden() -> Array[GeometryInstance3D]:
	var found: Array[GeometryInstance3D] = []
	for id: int in _kept_layers:
		var node: GeometryInstance3D = _candidates.get(id) as GeometryInstance3D
		if is_instance_valid(node):
			found.append(node)
	return found


## True for a node drawn without a depth test, so over the plate wherever it is.
static func draws_over(node: GeometryInstance3D) -> bool:
	if node is Label3D:
		return (node as Label3D).no_depth_test
	if node is SpriteBase3D:
		return (node as SpriteBase3D).no_depth_test
	if _no_depth(node.material_override):
		return true
	if node is MeshInstance3D:
		var mesh_node: MeshInstance3D = node as MeshInstance3D
		var mesh: Mesh = mesh_node.mesh
		for surface: int in (mesh.get_surface_count() if mesh != null else 0):
			if _no_depth(mesh_node.get_surface_override_material(surface)) or _no_depth(mesh.surface_get_material(surface)):
				return true
	return false


## Whether a box with `corners` (in one space with `eye` and `plate`) falls
## behind the plate: its centre farther from the eye than the plate's plane and
## its outline, seen from the eye, on the plate.
static func falls_behind(eye: Vector3, plate: Transform3D, corners: Array[Vector3]) -> bool:
	if corners.is_empty():
		return false
	var centre: Vector3 = Vector3.ZERO
	for corner: Vector3 in corners:
		centre += corner
	centre /= float(corners.size())
	return farther(eye, plate, centre) and overlaps(eye, plate, corners)


## Whether `point` lies beyond the plate's plane, seen from `eye`.
static func farther(eye: Vector3, plate: Transform3D, point: Vector3) -> bool:
	var normal: Vector3 = plate.basis.z.normalized()
	var to_plane: float = (plate.origin - eye).dot(normal)
	var to_point: float = (point - eye).dot(normal)
	return absf(to_plane) > 0.0001 and signf(to_point) == signf(to_plane) and absf(to_point) > absf(to_plane)


## Where the line from `eye` through `point` meets the plate's plane, in the
## plate's units (its face is -0.5..0.5 on both axes), or null when it never
## does in front of the eye.
static func on_plate(eye: Vector3, plate: Transform3D, point: Vector3) -> Variant:
	var normal: Vector3 = plate.basis.z.normalized()
	var along: float = (point - eye).dot(normal)
	var to_plane: float = (plate.origin - eye).dot(normal)
	if absf(along) < 0.0001 or to_plane / along <= 0.0:
		return null
	var hit: Vector3 = eye + (point - eye) * (to_plane / along)
	var local: Vector3 = plate.affine_inverse() * hit
	return Vector2(local.x, local.y)


## Whether the outline of `corners`, seen from `eye`, touches the plate's face.
static func overlaps(eye: Vector3, plate: Transform3D, corners: Array[Vector3]) -> bool:
	var low: Vector2 = Vector2(INF, INF)
	var high: Vector2 = Vector2(-INF, -INF)
	for corner: Vector3 in corners:
		var at: Variant = on_plate(eye, plate, corner)
		if at is Vector2:
			low = low.min(at as Vector2)
			high = high.max(at as Vector2)
	if low.x > high.x:
		return false
	return low.x < 0.5 and high.x > -0.5 and low.y < 0.5 and high.y > -0.5


## The corners of `node`'s box in `top`'s space; its origin alone when the box is empty.
static func corners_of(node: VisualInstance3D, top: Node) -> Array[Vector3]:
	return corners_in(node, top, DevMenuCoverBox.new().of(node))


## The corners in `top`'s space of `box`, which is in `node`'s.
static func corners_in(node: VisualInstance3D, top: Node, box: AABB) -> Array[Vector3]:
	var at: Transform3D = HubScreenMeasure.in_space_of(node, top)
	if box.size == Vector3.ZERO:
		return [at * box.position]
	var found: Array[Vector3] = []
	for index: int in 8:
		found.append(at * box.get_endpoint(index))
	return found


## The highest ancestor of `node`, or `node` itself.
static func top_of(node: Node) -> Node:
	var each: Node = node
	while each.get_parent() != null:
		each = each.get_parent()
	return each


func _collect(top: Node, menu: Node) -> void:
	_collected = true
	for child: Node in top.find_children("*", "GeometryInstance3D", true, false):
		_consider(child as GeometryInstance3D, menu)
	if menu.is_inside_tree():
		_listen(menu.get_tree())


## Hears of every node that comes into `tree` until `uncover`.
func _listen(tree: SceneTree) -> void:
	_tree = tree
	_tree.node_added.connect(_on_node_added)


func _consider(node: GeometryInstance3D, menu: Node) -> void:
	if node != menu and not menu.is_ancestor_of(node) and draws_over(node):
		_candidates[node.get_instance_id()] = node


func _on_node_added(node: Node) -> void:
	if node is GeometryInstance3D:
		_added.append(node.get_instance_id())


## Looks at what was added only now, as its maker may set its look after adding it.
func _take_added(menu: Node) -> void:
	for id: int in _added:
		var node: GeometryInstance3D = instance_from_id(id) as GeometryInstance3D
		if node != null and not _candidates.has(id):
			_consider(node, menu)
	_added.clear()


static func _no_depth(material: Material) -> bool:
	if material is BaseMaterial3D:
		return (material as BaseMaterial3D).no_depth_test
	if material is ShaderMaterial:
		var shader: Shader = (material as ShaderMaterial).shader
		return shader != null and shader.code.contains("depth_test_disabled")
	return false
