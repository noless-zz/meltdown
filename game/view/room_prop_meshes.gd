class_name RoomPropMeshes
extends RefCounted

## Builds a room's `RoomProps` into one mesh under its box node (#2366): one
## surface per material the room uses, so a room adds at most one draw call
## per prop material (GFX-3, PRF-4), and the props are hidden with the box
## when the visibility cull hides it. Each vertex carries the room's baked
## ambient (`AmbientBake`, GFX-5) in CUSTOM0, darkened towards the prop's base
## by `shade_low`, so the shape reads with no light or texture added (GFX-4).
## Each vertex also carries in UV where a skin pack's picture lies on it, in
## metres: the object rule (`SkinObjectUV`) from the prop's own centre, the
## level's axes being the prop's since props are never turned (#2451, SKN-6).
## The materials are dressed by the pack's `mine_props` target.
## View only: no collision, nothing written back (ARC-1, MP-2).

## The props' node under a box node.
const NODE_NAME: String = "Props"
const SHADER: Shader = preload("res://view/room_prop.gdshader")


## One material per entry of `props.materials`, fogged as the walls of `look`
## are, keyed by name. Shared by every room of a level.
static func materials(props: RoomProps, look: Dictionary) -> Dictionary[String, ShaderMaterial]:
	var made: Dictionary[String, ShaderMaterial] = {}
	for name: String in props.materials:
		var entry: Dictionary = props.materials[name]
		var material: ShaderMaterial = ShaderMaterial.new()
		material.shader = SHADER
		material.set_shader_parameter("albedo", entry["color"])
		material.set_shader_parameter("roughness_value", float(entry["roughness"]))
		material.set_shader_parameter("metallic_value", float(entry["metallic"]))
		material.set_shader_parameter("fog_color", look["fog_color"])
		material.set_shader_parameter("fog_density", float(look["fog_density"]))
		Skins.dress(material, Skins.MINE_PROPS_TARGET)
		made[name] = material
	return made


## Puts the props `list` of box `index` of `union` under `box`, unless none is
## left once those reaching into another box are dropped. Without a `bake`
## every vertex takes `global`, the look's ambient. Returns the node or null.
static func add_to(box: Node3D, list: Array[Dictionary], union: BoxUnion, index: int, props: RoomProps,
		made: Dictionary[String, ShaderMaterial], bake: AmbientBake, global: Color) -> MeshInstance3D:
	var mesh: ArrayMesh = build(list, union, index, props, made, bake, global)
	if mesh == null:
		return null
	var node: MeshInstance3D = MeshInstance3D.new()
	node.name = NODE_NAME
	node.mesh = mesh
	# The headlight's shadows stay on the walls: a prop shadow would add a draw
	# call per prop surface to the shadow pass (PRF-4).
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	box.add_child(node)
	return node


## The mesh of `list` in box `index`, one surface per material in the order
## the materials are first used, or null when no prop fits.
static func build(list: Array[Dictionary], union: BoxUnion, index: int, props: RoomProps,
		made: Dictionary[String, ShaderMaterial], bake: AmbientBake, global: Color) -> ArrayMesh:
	var by_material: Dictionary[String, Array] = {}
	var order: Array[String] = []
	for number: int in list.size():
		var prop: Dictionary = list[number]
		var room: Dictionary = RoomProps.placed(prop, union.boxes[index])
		if RoomProps.reaches_out(room["min"], room["max"], union, index):
			continue
		var name: String = prop["material"]
		if not by_material.has(name):
			by_material[name] = [PackedVector3Array(), PackedVector3Array(), PackedFloat32Array(), PackedVector2Array()]
			order.append(name)
		_append(by_material[name], prop, room, index * 1000 + number, props.shade_low, bake, index, global)
	if order.is_empty():
		return null
	var mesh: ArrayMesh = ArrayMesh.new()
	for name: String in order:
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = by_material[name][0]
		arrays[Mesh.ARRAY_NORMAL] = by_material[name][1]
		arrays[Mesh.ARRAY_CUSTOM0] = by_material[name][2]
		arrays[Mesh.ARRAY_TEX_UV] = by_material[name][3]
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, LevelViewMeshes.AMBIENT_FORMAT)
		mesh.surface_set_material(mesh.get_surface_count() - 1, made[name])
		mesh.surface_set_name(mesh.get_surface_count() - 1, name)
	return mesh


static func _append(into: Array, prop: Dictionary, room: Dictionary, salt: int, shade_low: float,
		bake: AmbientBake, index: int, global: Color) -> void:
	var low: Vector3 = room["min"]
	var high: Vector3 = room["max"]
	var vertices: PackedVector3Array = into[0]
	var normals: PackedVector3Array = into[1]
	var ambient: PackedFloat32Array = into[2]
	var skin_uv: PackedVector2Array = into[3]
	var centre: Vector3 = (low + high) * 0.5
	for part: PackedVector3Array in RoomPropShapes.parts(prop["shape"], low, high, int(prop["axis"]), salt):
		for start: int in range(0, part.size(), 3):
			var a: Vector3 = part[start]
			var b: Vector3 = part[start + 1]
			var c: Vector3 = part[start + 2]
			# Corners run clockwise seen from outside, so this points out.
			var normal: Vector3 = (c - a).cross(b - a).normalized()
			for point: Vector3 in [a, b, c]:
				vertices.append(point)
				normals.append(normal)
				skin_uv.append(SkinObjectUV.uv(point - centre, normal))
				var lift: float = clampf((point.y - low.y) / maxf(high.y - low.y, 0.001), 0.0, 1.0)
				var light: Color = (bake.at(point, index) if bake != null else global) \
						* lerpf(shade_low, 1.0, lift)
				ambient.append_array([light.r, light.g, light.b])
	into[0] = vertices
	into[1] = normals
	into[2] = ambient
	into[3] = skin_uv


## Draw calls the props of `node` add: one per surface; none without props.
static func surfaces(node: MeshInstance3D) -> int:
	return node.mesh.get_surface_count() if node != null and node.mesh != null else 0
