extends RefCounted

## Whether the head camera draws the red recording dot (`RemarkMark`) over all
## else it draws, in the real main scene (#2901, DEV-7, CMF-8). Used by
## `test_remark_everywhere.gd` in each place it opens, and for the talk sign (#3271)
## by `test_voice_sign_everywhere.gd`. Nothing may hide it by standing nearer either
## (#3340): `test_marks_never_hidden.gd` holds the mark over a ship to that too. The scene there is not
## in a tree, so visibility and places are worked out from the nodes.

const CAMERA_PATH: String = "XRRig/Camera"


## What keeps `mark` from being seen by `main`'s camera, or "". The nodes in `beside`
## belong to the same sign and stand next to it, so they may draw after it.
static func shown_problem(main: Node, mark: GeometryInstance3D, beside: Array[GeometryInstance3D] = []) -> String:
	var camera: Camera3D = main.get_node(CAMERA_PATH) as Camera3D
	if mark == null or not is_shown(mark):
		return "the mark is hidden while a remark records"
	if camera.cull_mask & mark.layers == 0:
		return "the camera draws layers %d and the mark is on %d" % [camera.cull_mask, mark.layers]
	var hidden: String = depth_problem(mark)
	if hidden != "":
		return hidden
	var own: Vector2 = sort_key(mark, RemarkMark.RENDER_PRIORITY, camera, main)
	if priority_of(mark) != RemarkMark.RENDER_PRIORITY:
		return "the mark draws at priority %d" % priority_of(mark)
	for each: Node in main.find_children("*", "GeometryInstance3D", true, false):
		var node: GeometryInstance3D = each as GeometryInstance3D
		if node == mark or beside.has(node) or camera.cull_mask & node.layers == 0 or not is_shown(node):
			continue
		var key: Vector2 = sort_key(node, priority_of(node), camera, main)
		if not draws_after(own, key):
			return "%s draws over the mark: priority and depth %s against %s" % [main.get_path_to(node), key, own]
	return ""


## What of `part` a wall or the cockpit in front would hide, or "": all it draws has to
## go without the depth test, as the draw order alone does not put it over what is nearer.
static func depth_problem(part: GeometryInstance3D) -> String:
	if part is Label3D:
		return "" if (part as Label3D).no_depth_test else "the words %s can be hidden by what is nearer" % part.name
	var shown: MeshInstance3D = part as MeshInstance3D
	if shown == null or shown.mesh == null or shown.mesh.get_surface_count() == 0:
		return "%s draws no mesh" % part.name
	for surface: int in shown.mesh.get_surface_count():
		var drawn: Material = shown.get_active_material(surface)
		if drawn == null:
			return "%s has no material, so it can be hidden by what is nearer" % part.name
		while drawn != null:
			if not (drawn is BaseMaterial3D and (drawn as BaseMaterial3D).no_depth_test):
				return "the picture %s can be hidden by what is nearer" % part.name
			drawn = drawn.next_pass
	return ""


## Whether `node` and all above it are visible.
static func is_shown(node: Node3D) -> bool:
	var each: Node = node
	while each is Node3D:
		if not (each as Node3D).visible:
			return false
		each = each.get_parent()
	return true


## The renderer's order for what is blended or has no depth test: priority, then
## the eye's distance to the box's centre less the node's `sorting_offset`.
static func sort_key(node: GeometryInstance3D, priority: int, camera: Camera3D, top: Node) -> Vector2:
	var at: Vector3 = HubScreenMeasure.in_space_of(node, top) * node.get_aabb().get_center()
	return Vector2(priority, at.distance_to(HubScreenMeasure.in_space_of(camera, top).origin) - node.sorting_offset)


static func draws_after(key: Vector2, other: Vector2) -> bool:
	return key.x > other.x or (key.x == other.x and key.y < other.y)


## The highest render priority `node` draws anything at.
static func priority_of(node: GeometryInstance3D) -> int:
	if node is Label3D:
		return maxi((node as Label3D).render_priority, (node as Label3D).outline_render_priority)
	if node is SpriteBase3D:
		return (node as SpriteBase3D).render_priority
	var found: int = Material.RENDER_PRIORITY_MIN
	for material: Material in _materials(node):
		var each: Material = material
		while each != null:
			found = maxi(found, each.render_priority)
			each = each.next_pass
	return found


static func _materials(node: GeometryInstance3D) -> Array[Material]:
	var found: Array[Material] = [node.material_override, node.material_overlay]
	var meshes: Array[Mesh] = []
	if node is MeshInstance3D:
		var shown: MeshInstance3D = node as MeshInstance3D
		meshes.append(shown.mesh)
		for surface: int in shown.get_surface_override_material_count():
			found.append(shown.get_surface_override_material(surface))
	elif node is MultiMeshInstance3D and (node as MultiMeshInstance3D).multimesh != null:
		meshes.append((node as MultiMeshInstance3D).multimesh.mesh)
	elif node is CPUParticles3D:
		meshes.append((node as CPUParticles3D).mesh)
	elif node is GPUParticles3D:
		for draw_pass: int in (node as GPUParticles3D).draw_passes:
			meshes.append((node as GPUParticles3D).get_draw_pass_mesh(draw_pass))
	for mesh: Mesh in meshes:
		for surface: int in (mesh.get_surface_count() if mesh != null else 0):
			found.append(mesh.surface_get_material(surface))
	return found
