class_name ExitIrisHangar
extends MeshInstance3D

## The carrier's hangar behind the exit iris (#2231, RUN-3, NAM-3, GFX-1,
## PRF-2, ARC-4): through the open iris the pilot sees a dark hangar mouth to
## fly into, its ceiling strips and deck lamps lit, instead of the mine's wall.
## An original design: a plain box with painted lights.
##
## It is a sibling of `ExitIris`, not a child, so the iris stays one mesh for
## its own cost check and skin preview. `EscapeCueWiring` places both with the
## same pose. In that space the wall is the plane Z = 0, the mine on its -Z
## side; the hangar is a box on the +Z side, in the rock, open towards the
## wall. Its shader (`exit_iris_hangar.gdshader`) keeps only what is seen
## through the exit ring and draws it at the depth of the gate plane, half the
## iris's wall clearance in front of the wall: nearer than the wall, farther
## than every blade. So the wall cannot show through the opening, and shut or
## part open the blades still hide the hangar. `gate_point` is the shader's
## test in GDScript, for the unit tests.
##
## Its side and back walls and its deck take the home base's `base_walls` and
## `base_floor` pictures from the skin pack in use (#2658, SKN-1, SKN-6), so the
## way in looks like the ship the pilot left: laid as in the base (`skin_uv`),
## with no slot or texture of their own. The ceiling and every painted lamp stay
## the hangar's, as does all of it under a pack without those pictures.
##
## One draw call of ten triangles, unshaded, no light, no shadow (PRF-2). It
## is handed a pose and reads nothing of the simulation (MP-2).

const NODE_NAME: String = "ExitIrisHangar"
const SHADER: Shader = preload("res://view/exit_iris_hangar.gdshader")
## The shader's names for the pack's wall and deck pictures start with these.
const WALL_PREFIX: String = "skin"
const DECK_PREFIX: String = "deck_skin"
## The pictures an unshaded surface has a use for.
const SKIN_KINDS: Array[String] = ["albedo", "emission"]

var look: Dictionary
## The exit ring's radius: the gate the hangar is seen through.
var gate_radius: float
## The gate plane's Z in the iris's space: in front of the wall (Z = 0),
## behind the rearmost blade.
var gate_z: float
## The box: across X within +-`half_width`, Y from `floor_y` to `ceiling_y`,
## Z from 0 to `depth`.
var half_width: float
var floor_y: float
var ceiling_y: float
var depth: float
var shader_material: ShaderMaterial


func _init(ring_radius: float = float(EscapeCueLook.shared()["exit_ring_radius_m"]),
		p_look: Dictionary = ExitIrisHangarLook.shared(), iris_look: Dictionary = ExitIrisLook.shared()) -> void:
	name = NODE_NAME
	look = p_look
	gate_radius = ring_radius
	gate_z = -float(iris_look["wall_clearance_m"]) / 2.0
	# The box always holds the ring with room round it, whatever the ring's size.
	var margin: float = ring_radius * 1.2
	half_width = maxf(float(look["half_width_m"]), margin)
	floor_y = minf(float(look["floor_m"]), -margin)
	ceiling_y = maxf(float(look["ceiling_m"]), margin)
	depth = float(look["depth_m"])
	shader_material = _material()
	mesh = box_mesh(half_width, floor_y, ceiling_y, depth)
	material_override = shader_material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Puts the hangar behind the iris at `at`, turned as `facing`, as
## `ExitIris.place` does.
func place(at: Vector3, facing: Basis) -> void:
	transform = Transform3D(facing, at)


## The point where the line of sight from `eye` to `point`, both in the
## hangar's space, crosses the gate plane, or null where the shader discards
## the pixel: the eye not in front of the gate, the point not behind it, or the
## line passing outside the ring.
func gate_point(eye: Vector3, point: Vector3) -> Variant:
	var ray: Vector3 = point - eye
	if eye.z >= gate_z or point.z <= gate_z:
		return null
	var gate: Vector3 = eye + ray * ((gate_z - eye.z) / ray.z)
	if Vector2(gate.x, gate.y).length() > gate_radius:
		return null
	return gate


## Where the line of sight from `eye` along `direction`, in the hangar's
## space, meets the hangar's inside, or null if it leaves the box through the
## open mouth or misses it.
func hit(eye: Vector3, direction: Vector3) -> Variant:
	var faces: PackedVector3Array = mesh.get_faces()
	var nearest: Variant = null
	for i: int in range(0, faces.size(), 3):
		var found: Variant = Geometry3D.ray_intersects_triangle(eye, direction, faces[i], faces[i + 1], faces[i + 2])
		if found != null and (nearest == null or eye.distance_to(found) < eye.distance_to(nearest)):
			nearest = found
	return nearest


## The pack picture's (u, v) in metres at `point` on the hangar face of inward
## normal `normal`: the home base's rule (`SkinFaceUV`), counted from the face's
## middle as there. The shader's rule in GDScript; change both together.
func skin_uv(point: Vector3, normal: Vector3) -> Vector2:
	return SkinFaceUV.uv(point - Vector3(0.0, (floor_y + ceiling_y) / 2.0, depth / 2.0), normal)


## Triangles the hangar draws.
func triangle_count() -> int:
	return mesh.get_faces().size() / 3


## Draw calls of the exit's nodes and everything under them: each visible
## mesh, multimesh or text is one.
static func draw_calls(nodes: Array[Node]) -> int:
	var count: int = 0
	var stack: Array[Node] = []
	for node: Node in nodes:
		if node != null:
			stack.append(node)
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is GeometryInstance3D and (node as GeometryInstance3D).visible:
			count += 1
		stack.append_array(node.get_children())
	return count


## The box's five inside faces (floor, ceiling, sides and back; the mouth at
## Z = 0 is open), normals pointing in, so the shader can tell them apart.
static func box_mesh(p_half_width: float, p_floor_y: float, p_ceiling_y: float, p_depth: float) -> ArrayMesh:
	var low: Vector3 = Vector3(-p_half_width, p_floor_y, 0.0)
	var high: Vector3 = Vector3(p_half_width, p_ceiling_y, p_depth)
	var vertices: PackedVector3Array = []
	var normals: PackedVector3Array = []
	# Each face as its four corners and its inward normal.
	var faces: Array[Array] = [
		[Vector3(low.x, low.y, low.z), Vector3(high.x, low.y, low.z), Vector3(high.x, low.y, high.z),
			Vector3(low.x, low.y, high.z), Vector3.UP],
		[Vector3(low.x, high.y, low.z), Vector3(low.x, high.y, high.z), Vector3(high.x, high.y, high.z),
			Vector3(high.x, high.y, low.z), Vector3.DOWN],
		[Vector3(low.x, low.y, low.z), Vector3(low.x, low.y, high.z), Vector3(low.x, high.y, high.z),
			Vector3(low.x, high.y, low.z), Vector3.RIGHT],
		[Vector3(high.x, low.y, low.z), Vector3(high.x, high.y, low.z), Vector3(high.x, high.y, high.z),
			Vector3(high.x, low.y, high.z), Vector3.LEFT],
		[Vector3(low.x, low.y, high.z), Vector3(high.x, low.y, high.z), Vector3(high.x, high.y, high.z),
			Vector3(low.x, high.y, high.z), Vector3.FORWARD],
	]
	for face: Array in faces:
		for index: int in [0, 1, 2, 0, 2, 3]:
			vertices.append(face[index])
			normals.append(face[4])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	var result: ArrayMesh = ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return result


func _material() -> ShaderMaterial:
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = SHADER
	var values: Dictionary[String, Variant] = {
		"gate_z": gate_z, "gate_radius": gate_radius, "floor_y": floor_y, "ceiling_y": ceiling_y,
		"depth_m": depth, "half_width": half_width,
		"wall_color": look["wall_color"], "far_color": look["far_color"],
		"rib_spacing": look["rib_spacing_m"], "rib_width": look["rib_width_m"],
		"strip_color": look["strip_color"], "strip_spacing": look["strip_spacing_m"],
		"strip_length": look["strip_length_m"], "strip_width": look["strip_width_m"],
		"deck_color": look["deck_color"], "deck_lane": look["deck_lane_m"],
		"deck_spacing": look["deck_spacing_m"], "deck_size": look["deck_size_m"],
		"back_band_height": look["back_band_height_m"], "back_band_width": look["back_band_width_m"],
		"skin_light": look["skin_light"],
	}
	for key: String in values:
		material.set_shader_parameter(key, values[key])
	Skins.dress_pictures(material, Skins.BASE_WALLS_TARGET, WALL_PREFIX, SKIN_KINDS)
	Skins.dress_pictures(material, Skins.BASE_FLOOR_TARGET, DECK_PREFIX, SKIN_KINDS)
	return material
