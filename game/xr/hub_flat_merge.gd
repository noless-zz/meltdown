class_name HubFlatMerge
extends RefCounted

## Makes one mesh of the flat, unshaded pieces of a picture (#3337, PRF-2): each piece of a
## `HubIcon` or a rank mark is a draw call of its own, and the transfer terminal shows up
## to 16 of both at once. The pieces keep their places, their depths and their colours,
## which go into the vertices.

static var _material: StandardMaterial3D = null


## The `MeshInstance3D`s under `picture` as one mesh, in the space `picture` stands in.
static func mesh_of(picture: Node3D) -> ArrayMesh:
	var points: PackedVector3Array = PackedVector3Array()
	var colors: PackedColorArray = PackedColorArray()
	for node: Node in picture.find_children("*", "MeshInstance3D", true, false):
		var piece: MeshInstance3D = node as MeshInstance3D
		var at: Transform3D = piece.transform
		var above: Node3D = piece.get_parent() as Node3D
		while above != picture:
			at = above.transform * at
			above = above.get_parent() as Node3D
		var faces: PackedVector3Array = picture.transform * (at * piece.mesh.get_faces())
		var color: PackedColorArray = PackedColorArray()
		color.resize(faces.size())
		color.fill((piece.material_override as StandardMaterial3D).albedo_color)
		points.append_array(faces)
		colors.append_array(color)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_COLOR] = colors
	var made: ArrayMesh = ArrayMesh.new()
	made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	made.surface_set_material(0, _look())
	return made


static func _look() -> StandardMaterial3D:
	if _material == null:
		_material = StandardMaterial3D.new()
		_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_material.vertex_color_use_as_albedo = true
		_material.vertex_color_is_srgb = true
		_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _material
