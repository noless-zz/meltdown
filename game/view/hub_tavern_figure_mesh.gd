class_name HubTavernFigureMesh
extends RefCounted

## The rescued miner's figure as one low-poly mesh and the material that
## seats it (#1769, part 2 of #1757; CRW-1, ARC-4, PRF-4), from a
## `HubTavernCrowdSpec`. Each piece is a unit primitive scaled to its size, so a
## round piece may be wider than deep; every vertex carries its paint in UV.x
## and its part in UV.y for `hub_tavern_figure.gdshader`, which reads the
## miner's role colour and seat from the instance's custom data.

const SHADER: Shader = preload("res://view/hub_tavern_figure.gdshader")
## Few sides: sixty figures stand in one draw call on the headset.
const ROUND_SIDES: int = 8
const ROUND_RINGS: int = 4


static func build(spec: HubTavernCrowdSpec) -> ArrayMesh:
	var vertices: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var uvs: PackedVector2Array = PackedVector2Array()
	var indices: PackedInt32Array = PackedInt32Array()
	for piece: Dictionary in spec.pieces:
		var arrays: Array = _unit(piece["shape"]).get_mesh_arrays()
		var size: Vector3 = piece["size"]
		var centre: Vector3 = piece["centre"]
		var first: int = vertices.size()
		var local_vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var local_normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		# The unit capsule is modelled two tall so its ends stay round; halve it.
		var unit: Vector3 = Vector3(1.0, 0.5, 1.0) if piece["shape"] == "capsule" else Vector3.ONE
		var code: Vector2 = Vector2(float(piece["paint"]), float(piece["part"]))
		for i: int in local_vertices.size():
			vertices.append(centre + local_vertices[i] * unit * size)
			normals.append((local_normals[i] / (unit * size)).normalized())
			uvs.append(code)
		var local_indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		if local_indices.is_empty():
			for i: int in local_vertices.size():
				indices.append(first + i)
		for index: int in local_indices:
			indices.append(first + index)
	var surface: Array = []
	surface.resize(Mesh.ARRAY_MAX)
	surface[Mesh.ARRAY_VERTEX] = vertices
	surface[Mesh.ARRAY_NORMAL] = normals
	surface[Mesh.ARRAY_TEX_UV] = uvs
	surface[Mesh.ARRAY_INDEX] = indices
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, surface)
	return mesh


static func material(spec: HubTavernCrowdSpec) -> ShaderMaterial:
	var made: ShaderMaterial = ShaderMaterial.new()
	made.shader = SHADER
	var colours: PackedVector3Array = PackedVector3Array()
	colours.resize(HubTavernCrowdSpec.MAX_PAINTS + 1)
	for i: int in spec.paints.size():
		colours[i] = Vector3(spec.paints[i].r, spec.paints[i].g, spec.paints[i].b)
	made.set_shader_parameter("paints", colours)
	made.set_shader_parameter("hip_m", spec.hip)
	made.set_shader_parameter("thigh_m", spec.thigh)
	made.set_shader_parameter("sit_lift_m", spec.sit_lift)
	return made


## A primitive one metre across and tall (the capsule two tall), centred on its origin.
static func _unit(shape: String) -> PrimitiveMesh:
	match shape:
		"cylinder":
			var cylinder: CylinderMesh = CylinderMesh.new()
			cylinder.top_radius = 0.5
			cylinder.bottom_radius = 0.5
			cylinder.height = 1.0
			cylinder.radial_segments = ROUND_SIDES
			cylinder.rings = 0
			return cylinder
		"sphere":
			var sphere: SphereMesh = SphereMesh.new()
			sphere.radius = 0.5
			sphere.height = 1.0
			sphere.radial_segments = ROUND_SIDES
			sphere.rings = ROUND_RINGS
			return sphere
		"capsule":
			var capsule: CapsuleMesh = CapsuleMesh.new()
			capsule.radius = 0.5
			capsule.height = 2.0
			capsule.radial_segments = ROUND_SIDES
			capsule.rings = 2
			return capsule
	var box: BoxMesh = BoxMesh.new()
	box.size = Vector3.ONE
	return box
