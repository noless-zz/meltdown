class_name MaterialWarm
extends Node3D

## One tiny piece of every kind of surface a scene draws (#1953, PRF-1,
## PRF-2), so the renderer compiles each kind's shader and pipelines before
## the frames that count rather than on the first frame it meets one. The
## owner's m1 run had a 109 ms CPU frame and GPU spikes near 20 ms in an empty
## tunnel: what a first-use compile looks like. `HubWarm` does the same for
## the home base's stations.
##
## A kind is what decides the shader and the pipeline: the material's shader
## (for a `BaseMaterial3D`, every switch and mode it is built from; for a
## `ShaderMaterial`, its shader), its next pass, the mesh's vertex format and
## whether it is drawn instanced. Two surfaces of one kind compile once, so one
## piece each is enough. A piece shares the source's mesh and material and is
## scaled down to `piece_m`. A `Label3D` builds its material from its own
## switches, so a label is a kind of its own and its piece is a small label
## with the same switches (`LabelWarm`, #2378). The reactor's particles are
## not surfaces of this kind and are left out.
##
## Presentation only (ARC-3, MP-2): it reads the scene's nodes and adds its own.

const NODE_NAME: String = "MaterialWarm"
const PIECES_PER_ROW: int = 12
## The `BaseMaterial3D` properties that do not change its shader.
const NOT_SHADER: Array[String] = ["render_priority", "resource_local_to_scene"]

## Kind to [material, mesh, source multimesh or null, layers, cast_shadow], in the order found;
## for a label, [its `LabelWarm.settings_of`, null, null, layers, cast_shadow].
var kinds: Dictionary[String, Array] = {}


func _init() -> void:
	name = NODE_NAME


## Adds every kind drawn by `root` and the nodes below it, shown or hidden;
## this node's own pieces are passed by.
func add_sources(root: Node) -> void:
	if root == self:
		return
	var geometry: GeometryInstance3D = root as GeometryInstance3D
	if geometry != null:
		_add_geometry(geometry)
	for child: Node in root.get_children():
		add_sources(child)


## The kinds of `root` not among the kinds here.
func missing(root: Node) -> PackedStringArray:
	var theirs: MaterialWarm = MaterialWarm.new()
	theirs.add_sources(root)
	var gone: PackedStringArray = PackedStringArray()
	for kind: String in theirs.kinds:
		if not kinds.has(kind):
			gone.append(kind)
	theirs.free()
	return gone


## Builds one piece per kind, `piece_m` across, in rows `distance_m` in front
## of this node, facing it.
func build(distance_m: float, piece_m: float) -> void:
	var index: int = 0
	for kind: String in kinds:
		var entry: Array = kinds[kind]
		var column: int = index % PIECES_PER_ROW
		var row: int = index / PIECES_PER_ROW
		var at: Vector3 = Vector3((column - PIECES_PER_ROW / 2.0) * piece_m * 1.5, (row - 2) * piece_m * 1.5,
			-distance_m)
		var piece: GeometryInstance3D = _placed_piece(entry, at, piece_m)
		piece.layers = entry[3]
		piece.cast_shadow = entry[4]
		piece.name = "Piece%d" % index
		add_child(piece)
		index += 1


## The piece for one kind's `entry`, `piece_m` across at `at`.
static func _placed_piece(entry: Array, at: Vector3, piece_m: float) -> GeometryInstance3D:
	var mesh: Mesh = entry[1]
	if mesh == null:
		var label: Label3D = LabelWarm.piece(entry[0], piece_m)  # Sized by its pixel size; turns to the camera.
		label.position = at
		return label
	var piece: GeometryInstance3D = _piece(entry[0], mesh, entry[2])
	var size: float = maxf(mesh.get_aabb().get_longest_axis_size(), 0.000001)
	var basis: Basis = Basis.IDENTITY.scaled(Vector3.ONE * piece_m / size)
	if piece is MultiMeshInstance3D:
		(piece as MultiMeshInstance3D).multimesh.set_instance_transform(0, Transform3D(basis, Vector3.ZERO))
		piece.position = at
	else:
		piece.transform = Transform3D(basis, at)
	return piece


## The kind of `material` drawn on `mesh`'s `surface`, alone or by `multimesh`
## (its colours and custom data are part of the shader too).
static func kind_of(material: Material, mesh: Mesh, surface: int, multimesh: MultiMesh = null) -> String:
	var array_mesh: ArrayMesh = mesh as ArrayMesh
	var format: String = "array %d %d" % [array_mesh.surface_get_format(surface),
		array_mesh.surface_get_primitive_type(surface)] if array_mesh != null else "primitive"
	var instanced: String = "" if multimesh == null else " | instanced %s %s" % [multimesh.use_colors,
		multimesh.use_custom_data]
	return "%s | %s%s" % [material_key(material), format, instanced]


## What decides `material`'s shader: its class, its shader or the switches a
## `BaseMaterial3D`'s shader is generated from, and its next pass.
static func material_key(material: Material) -> String:
	var parts: PackedStringArray = PackedStringArray([material.get_class()])
	var shader_material: ShaderMaterial = material as ShaderMaterial
	if shader_material != null:
		var shader: Shader = shader_material.shader
		parts.append("no shader" if shader == null else (shader.resource_path if shader.resource_path != ""
			else "shader %d" % shader.get_instance_id()))
	elif material is BaseMaterial3D:
		for property: Dictionary in material.get_property_list():
			var switch: bool = property["type"] == TYPE_BOOL or property["type"] == TYPE_INT
			if switch and property["usage"] & PROPERTY_USAGE_STORAGE and not NOT_SHADER.has(property["name"]):
				parts.append("%s=%s" % [property["name"], material.get(property["name"])])
	if material.next_pass != null:
		parts.append("next (%s)" % material_key(material.next_pass))
	return " ".join(parts)


func _add_geometry(geometry: GeometryInstance3D) -> void:
	var mesh: Mesh = null
	var multimesh: MultiMesh = null
	var label: Label3D = geometry as Label3D
	if label != null:
		var kind: String = LabelWarm.kind_of(label)
		if not kinds.has(kind):
			kinds[kind] = [LabelWarm.settings_of(label), null, null, label.layers, label.cast_shadow]
		return
	var drawn: MeshInstance3D = geometry as MeshInstance3D
	var many: MultiMeshInstance3D = geometry as MultiMeshInstance3D
	if drawn != null:
		mesh = drawn.mesh
	elif many != null and many.multimesh != null:
		mesh = many.multimesh.mesh
		multimesh = many.multimesh
	if mesh == null:
		return
	for surface: int in mesh.get_surface_count():
		var material: Material = geometry.material_override
		if material == null and drawn != null:
			material = drawn.get_surface_override_material(surface)
		if material == null:
			material = mesh.surface_get_material(surface)
		_add(material, mesh, surface, multimesh, geometry)
		_add(geometry.material_overlay, mesh, surface, multimesh, geometry)


func _add(material: Material, mesh: Mesh, surface: int, multimesh: MultiMesh, source: GeometryInstance3D) -> void:
	if material == null:
		return
	var kind: String = kind_of(material, mesh, surface, multimesh)
	if not kinds.has(kind):
		kinds[kind] = [material, mesh, multimesh, source.layers, source.cast_shadow]


static func _piece(material: Material, mesh: Mesh, source: MultiMesh) -> GeometryInstance3D:
	if source == null:
		var drawn: MeshInstance3D = MeshInstance3D.new()
		drawn.mesh = mesh
		drawn.material_override = material
		return drawn
	var many: MultiMeshInstance3D = MultiMeshInstance3D.new()
	var multimesh: MultiMesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = source.use_colors
	multimesh.use_custom_data = source.use_custom_data
	multimesh.mesh = mesh
	multimesh.instance_count = 1
	many.multimesh = multimesh
	many.material_override = material
	return many
