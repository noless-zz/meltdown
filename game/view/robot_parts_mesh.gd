class_name RobotPartsMesh
extends RefCounted

## One robot type's body and parts as a single mesh (#1855, PRF-4): the
## stress scene's 20 robots were drawn as one node per part, about 8 draw
## calls a robot, which put the scene's draw calls at 182 against a budget of
## 150. Here every part is laid out in the robot's frame once per type, and
## the parts that wear the same material share a surface, so a robot is one
## draw per material: body, eye and thrusters (`ROLES`).
##
## The vertices are where the part's node used to put them (its offset and
## size), so the skin shader's position in the robot's frame is the vertex
## itself (`part_size` 1, `part_offset` 0, its defaults) and the pattern and
## face plate fall where they did. Normals take the inverse of the size, as
## the renderer's normal matrix did for a scaled part node.

const BODY: String = "body"
const EYE: String = "eye"
const THRUSTER: String = "thruster"
## Surface order, for the roles a look has.
const ROLES: Array[String] = [BODY, EYE, THRUSTER]
## A part this thin in one axis is still given a normal that is a number.
const MIN_SIZE: float = 1e-4


## The pieces of `look` in drawing order: the body first, then its parts.
static func pieces(look: Dictionary) -> Array[Dictionary]:
	var all: Array[Dictionary] = [{"shape": look["shape"], "size": look["stretch"], "offset": Vector3.ZERO,
		"eye": false}]
	for part: Dictionary in look["parts"]:
		all.append(part)
	return all


## The material role of `piece`: an eye, a thruster, or the body's.
static func role_of(piece: Dictionary) -> String:
	if piece.get("eye", false):
		return EYE
	if piece.get("thruster", false):
		return THRUSTER
	return BODY


## The roles `look` has, in surface order: surface i of `build`'s mesh is role i.
static func roles(look: Dictionary) -> Array[String]:
	var found: Array[String] = []
	var used: Dictionary = {}
	for piece: Dictionary in pieces(look):
		used[role_of(piece)] = true
	for role: String in ROLES:
		if used.has(role):
			found.append(role)
	return found


## The mesh of `look`, one surface per entry of `roles(look)`. `mesh_for`
## gives the unit mesh of a shape name (`RobotMeshes.build_mesh`).
static func build(look: Dictionary, mesh_for: Callable) -> ArrayMesh:
	var mesh: ArrayMesh = ArrayMesh.new()
	for role: String in roles(look):
		var merged: Array = []
		for piece: Dictionary in pieces(look):
			if role_of(piece) == role:
				merged = _append(merged, (mesh_for.call(piece["shape"]) as Mesh).surface_get_arrays(0),
					piece["size"], piece["offset"])
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, merged)
	return mesh


## `into` with the triangles of `arrays` added, scaled by `size` and moved by
## `offset`. Positions, normals, tangents and UVs are kept; an unindexed
## surface is indexed in vertex order, so every merged surface is indexed.
static func _append(into: Array, arrays: Array, size: Vector3, offset: Vector3) -> Array:
	# `RobotLook` only accepts sizes above zero; the floor keeps a normal a number regardless.
	var safe: Vector3 = Vector3(maxf(size.x, MIN_SIZE), maxf(size.y, MIN_SIZE), maxf(size.z, MIN_SIZE))
	if into.is_empty():
		into.resize(Mesh.ARRAY_MAX)
		into[Mesh.ARRAY_VERTEX] = PackedVector3Array()
		into[Mesh.ARRAY_NORMAL] = PackedVector3Array()
		into[Mesh.ARRAY_TANGENT] = PackedFloat32Array()
		into[Mesh.ARRAY_TEX_UV] = PackedVector2Array()
		into[Mesh.ARRAY_INDEX] = PackedInt32Array()
	var vertices: PackedVector3Array = into[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = into[Mesh.ARRAY_NORMAL]
	var tangents: PackedFloat32Array = into[Mesh.ARRAY_TANGENT]
	var uvs: PackedVector2Array = into[Mesh.ARRAY_TEX_UV]
	var indices: PackedInt32Array = into[Mesh.ARRAY_INDEX]
	var first: int = vertices.size()
	var source: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var source_normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL] if arrays[Mesh.ARRAY_NORMAL] != null \
		else PackedVector3Array()
	var source_tangents: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT] if arrays[Mesh.ARRAY_TANGENT] != null \
		else PackedFloat32Array()
	var source_uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV] if arrays[Mesh.ARRAY_TEX_UV] != null \
		else PackedVector2Array()
	for index: int in source.size():
		vertices.append(source[index] * size + offset)
		var normal: Vector3 = source_normals[index] if index < source_normals.size() else Vector3.UP
		normals.append((normal / safe).normalized())
		if index * 4 + 3 < source_tangents.size():
			var tangent: Vector3 = Vector3(source_tangents[index * 4], source_tangents[index * 4 + 1],
				source_tangents[index * 4 + 2])
			tangent = (tangent * safe).normalized()
			tangents.append_array([tangent.x, tangent.y, tangent.z, source_tangents[index * 4 + 3]])
		else:
			tangents.append_array([1.0, 0.0, 0.0, 1.0])
		uvs.append(source_uvs[index] if index < source_uvs.size() else Vector2.ZERO)
	var source_indices: Variant = arrays[Mesh.ARRAY_INDEX]
	if source_indices != null and (source_indices as PackedInt32Array).size() > 0:
		for at: int in source_indices as PackedInt32Array:
			indices.append(first + at)
	else:
		for at: int in source.size():
			indices.append(first + at)
	into[Mesh.ARRAY_VERTEX] = vertices
	into[Mesh.ARRAY_NORMAL] = normals
	into[Mesh.ARRAY_TANGENT] = tangents
	into[Mesh.ARRAY_TEX_UV] = uvs
	into[Mesh.ARRAY_INDEX] = indices
	return into
