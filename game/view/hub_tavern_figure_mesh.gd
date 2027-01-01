class_name HubTavernFigureMesh
extends RefCounted

## The rescued miner's figure as one low-poly mesh and the material that
## seats it (#1769, part 2 of #1757; CRW-1, ARC-4, PRF-4), from a
## `HubTavernCrowdSpec`. Each piece is a unit primitive scaled to its size, so a
## round piece may be wider than deep; every vertex carries its paint in UV.x
## and its part in UV.y for `hub_tavern_figure.gdshader`, which reads the
## miner's role colour, seat and badge from the instance's custom data. The
## full figure also carries every role's chest badge (#2539), each vertex with
## its badge's number in UV2.x (0 on the rest of the figure), and every rank's
## bars (#2593), each vertex with the lowest rank that shows it in UV2.y (0 for
## all); the shader folds away every badge but the miner's own and every bar
## above its rank.
##
## The material takes a skin pack's `miners` target on the suit (#1990, SKN-1):
## the role-coloured uniform (jacket and trousers, #2539) and the pieces
## painted one of `SUIT_PAINTS`. The
## picture lies by `SkinObjectUV` in the standing figure's own space (feet at
## the origin, facing -Z), so it reads upright and unmirrored on the figure's
## front, back and sides; on a role-coloured piece it sets only the brightness
## of the role's colour, never its hue (CRW-1). Still one material for the
## crowd (PRF-4).

const SHADER: Shader = preload("res://view/hub_tavern_figure.gdshader")
## Few sides: sixty figures stand in one draw call on the headset.
const ROUND_SIDES: int = 8
const ROUND_RINGS: int = 4
## Twice the area, in m², below which a triangle is a line or a point: the engine's
## spheres and capsules have a ring of them at each pole (#3380, PRF-5).
const NO_AREA: float = 0.0000001
## The named paints of the suit besides the role's own two (the uniform).
const SUIT_PAINTS: Array[String] = []
## The share of the role's colour a black spot of the pack leaves.
const SUIT_FLOOR: float = 0.5


## The figure with every role's badge and every rank's bars, or with `pieces` given (the hall's
## stand-in, #2536) those pieces alone in the same codes, so one material draws
## both.
static func build(spec: HubTavernCrowdSpec, pieces: Array[Dictionary] = []) -> ArrayMesh:
	var vertices: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var uvs: PackedVector2Array = PackedVector2Array()
	var mark_uvs: PackedVector2Array = PackedVector2Array()
	var indices: PackedInt32Array = PackedInt32Array()
	var drawn: Array[Dictionary] = []
	# Each drawn piece's badge number and the lowest rank that shows it.
	var marks: PackedVector2Array = PackedVector2Array()
	for piece: Dictionary in (pieces if not pieces.is_empty() else spec.pieces):
		drawn.append(piece)
		marks.append(Vector2(0.0, 1.0 if int(piece["paint"]) == HubTavernCrowdSpec.RANK else 0.0))
	if pieces.is_empty():
		for role: String in spec.badges.order:
			for piece: Dictionary in spec.badges.pieces[role]:
				drawn.append(piece)
				marks.append(Vector2(float(spec.badges.number(role)), 0.0))
		if not spec.ranks.plate.is_empty():
			drawn.append(spec.ranks.plate)
			marks.append(Vector2(0.0, 1.0))
		for i: int in spec.ranks.bars.size():
			drawn.append(spec.ranks.bars[i])
			marks.append(Vector2(0.0, float(i + 1)))
	for p: int in drawn.size():
		var piece: Dictionary = drawn[p]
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
			mark_uvs.append(marks[p])
		var local_indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		if local_indices.is_empty():
			local_indices = PackedInt32Array(range(local_vertices.size()))
		for i: int in range(0, local_indices.size(), 3):
			var a: Vector3 = vertices[first + local_indices[i]]
			var b: Vector3 = vertices[first + local_indices[i + 1]]
			var c: Vector3 = vertices[first + local_indices[i + 2]]
			if (b - a).cross(c - a).length() > NO_AREA:
				for corner: int in 3:
					indices.append(first + local_indices[i + corner])
	var surface: Array = []
	surface.resize(Mesh.ARRAY_MAX)
	surface[Mesh.ARRAY_VERTEX] = vertices
	surface[Mesh.ARRAY_NORMAL] = normals
	surface[Mesh.ARRAY_TEX_UV] = uvs
	surface[Mesh.ARRAY_TEX_UV2] = mark_uvs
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
	var rank_colours: PackedVector3Array = PackedVector3Array()
	rank_colours.resize(HubTavernRanks.MAX_RANKS + 1)  # By rank; 0, no rank, shows none.
	for i: int in spec.ranks.colours.size():
		var colour: Color = spec.ranks.colours[i]
		rank_colours[i + 1] = Vector3(colour.r, colour.g, colour.b)
	made.set_shader_parameter("rank_paints", rank_colours)
	made.set_shader_parameter("hip_m", spec.hip)
	made.set_shader_parameter("thigh_m", spec.thigh)
	made.set_shader_parameter("sit_lift_m", spec.sit_lift)
	made.set_shader_parameter("role_dark_share", spec.role_dark_share)
	made.set_shader_parameter("badge_stride", HubTavernBadges.STRIDE)
	made.set_shader_parameter("rank_stride", float(HubTavernBadges.RANK_STRIDE))
	made.set_shader_parameter("moment_stride", float(HubTavernBadges.MOMENT_STRIDE))
	made.set_shader_parameter("suit_paints", suit_mask(spec))
	made.set_shader_parameter("suit_floor", SUIT_FLOOR)
	Skins.dress(made, Skins.MINERS_TARGET)
	return made


## The paints of the suit as bits of paint indices: the role's two always, and
## each of `SUIT_PAINTS` the spec names.
static func suit_mask(spec: HubTavernCrowdSpec) -> int:
	var mask: int = (1 << HubTavernCrowdSpec.MAX_PAINTS) | (1 << HubTavernCrowdSpec.ROLE_DARK)
	for name: String in SUIT_PAINTS:
		var index: int = spec.paint_names.find(name)
		if index >= 0:
			mask |= 1 << index
	return mask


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
