class_name BasePilotMesh
extends RefCounted

## A teammate's body in a home base as one mesh, and its materials (#3298; MP-10,
## SKN-1, PRF-4, PRF-5), from a `BasePilotLook`. Every vertex names its paint in
## UV.x and its bone (`BasePilotPose`) in UV.y, and `base_pilot.gdshaderinc` puts it
## where that bone is. So a pilot whose head, arms and hands move is one draw call.
##
## The number on the chest and on the back is seven bars, each with its place among
## `SEGMENTS` in UV2.x; the shader folds away the bars the pilot's number lacks. So
## all pilots share the one mesh.

const SOLID: Shader = preload("res://view/base_pilot.gdshader")
const FADING: Shader = preload("res://view/base_pilot_fading.gdshader")
## Sides and rings of a round piece, and of one thinner than `THIN_M`, whose corners
## are too small to see.
const ROUND: Vector2i = Vector2i(14, 7)
const ROUND_THIN: Vector2i = Vector2i(8, 4)
const THIN_M: float = 0.18
## A digit's bars: the middle of each and its size, in halves of the digit's width and
## height: top, upper right, lower right, bottom, lower left, upper left, middle.
const SEGMENTS: Array[Vector2] = [Vector2(0, 1), Vector2(1, 0.5), Vector2(1, -0.5), Vector2(0, -1), Vector2(-1, -0.5),
	Vector2(-1, 0.5), Vector2(0, 0)]
## The bars of 0 to 9, the first segment in the lowest bit.
const DIGITS: Array[int] = [0x3F, 0x06, 0x5B, 0x4F, 0x66, 0x6D, 0x7D, 0x07, 0x7F, 0x6F]
const NUMBER_DEEP_M: float = 0.006
## The share of the pilot's colour a black spot of a skin pack leaves, as on the crew.
const SUIT_FLOOR: float = HubTavernFigureMesh.SUIT_FLOOR


static func build(look: BasePilotLook) -> ArrayMesh:
	var surface: Array = []
	surface.resize(Mesh.ARRAY_MAX)
	surface[Mesh.ARRAY_VERTEX] = PackedVector3Array()
	surface[Mesh.ARRAY_NORMAL] = PackedVector3Array()
	surface[Mesh.ARRAY_TEX_UV] = PackedVector2Array()
	surface[Mesh.ARRAY_TEX_UV2] = PackedVector2Array()
	surface[Mesh.ARRAY_INDEX] = PackedInt32Array()
	for piece: Dictionary in look.pieces:
		var bones: Array = BasePilotPose.BONES_OF[piece["bone"]]
		for side: int in 2:
			if side == 1 and bones.size() == 1 and not piece["both"]:
				continue
			# Side 0 is the right, as the file has it; the left is its mirror image.
			var centre: Vector3 = piece["centre"] * Vector3(1.0 if side == 0 else -1.0, 1.0, 1.0)
			_add(surface, piece["shape"], piece["size"], centre, Vector2(piece["paint"], bones[side % bones.size()]), 0)
	var paint: int = (BasePilotLook.SUIT_PAINTS + BasePilotLook.PAINTS).find("number")
	for number: Dictionary in look.numbers:
		_add_number(surface, number, Vector2(paint, BasePilotPose.TORSO))
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, surface)
	return mesh


## A pilot's material: solid, or `fading` by the shader's `opacity`. `paint` colours it.
static func material(look: BasePilotLook, fading: bool) -> ShaderMaterial:
	var made: ShaderMaterial = ShaderMaterial.new()
	made.shader = FADING if fading else SOLID
	made.set_shader_parameter("visor_paint", (BasePilotLook.SUIT_PAINTS + BasePilotLook.PAINTS).find("visor"))
	made.set_shader_parameter("visor_glow", look.visor_glow)
	made.set_shader_parameter("suit_floor", SUIT_FLOOR)
	var rest: PackedVector4Array = PackedVector4Array()
	for bone: Transform3D in BasePilotPose.rest(look):
		rest.append(Vector4(bone.origin.x, bone.origin.y, bone.origin.z, bone.basis.y.length()))
	made.set_shader_parameter("rest", rest)
	Skins.dress(made, Skins.MINERS_TARGET)
	return made


## Gives `made` the colour and number of pilot `number`.
static func paint(made: ShaderMaterial, look: BasePilotLook, number: int) -> void:
	var suit: Color = look.colour(number)
	var colours: PackedVector3Array = PackedVector3Array([Vector3(suit.r, suit.g, suit.b),
		Vector3(suit.r, suit.g, suit.b) * look.suit_dark_share])
	for colour: Color in look.paints:
		colours.append(Vector3(colour.r, colour.g, colour.b))
	made.set_shader_parameter("paints", colours)
	made.set_shader_parameter("number_bars", DIGITS[posmod(number, DIGITS.size())])


## The seven bars, their digit's right on the reader's right: he looks at a chest
## from ahead (+x on his left) and at a back from behind.
static func _add_number(surface: Array, number: Dictionary, code: Vector2) -> void:
	var half: Vector2 = (number["size"] as Vector2 - Vector2.ONE * float(number["thick"])) * 0.5
	var right: float = 1.0 if number["back"] else -1.0
	for i: int in SEGMENTS.size():
		var level: bool = SEGMENTS[i].x == 0.0
		var size: Vector3 = Vector3(half.x * 2.0 if level else number["thick"], number["thick"] if level else half.y, NUMBER_DEEP_M)
		var at: Vector3 = Vector3(SEGMENTS[i].x * half.x * right, SEGMENTS[i].y * half.y, 0.0)
		_add(surface, "box", size, number["centre"] + at, code, i + 1)


static func _add(surface: Array, shape: String, size: Vector3, centre: Vector3, code: Vector2, segment: int) -> void:
	var arrays: Array = _unit(shape, ROUND_THIN if size.x < THIN_M else ROUND).get_mesh_arrays()
	var first: int = (surface[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var outward: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	# The unit capsule is modelled two tall so its ends stay round; halve it.
	var scaled: Vector3 = size * (Vector3(1.0, 0.5, 1.0) if shape == "capsule" else Vector3.ONE)
	for i: int in points.size():
		surface[Mesh.ARRAY_VERTEX].append(centre + points[i] * scaled)
		surface[Mesh.ARRAY_NORMAL].append((outward[i] / scaled).normalized())
		surface[Mesh.ARRAY_TEX_UV].append(code)
		surface[Mesh.ARRAY_TEX_UV2].append(Vector2(segment, 0.0))
	for index: int in arrays[Mesh.ARRAY_INDEX] as PackedInt32Array:
		surface[Mesh.ARRAY_INDEX].append(first + index)


static func _unit(shape: String, round_by: Vector2i) -> PrimitiveMesh:
	match shape:
		"cylinder":
			var cylinder: CylinderMesh = CylinderMesh.new()
			cylinder.top_radius = 0.5
			cylinder.bottom_radius = 0.5
			cylinder.height = 1.0
			cylinder.radial_segments = round_by.x
			cylinder.rings = 0
			return cylinder
		"sphere":
			var sphere: SphereMesh = SphereMesh.new()
			sphere.radial_segments = round_by.x
			sphere.rings = round_by.y
			return sphere
		"capsule":
			var capsule: CapsuleMesh = CapsuleMesh.new()
			capsule.radial_segments = round_by.x
			capsule.rings = maxi(round_by.y / 2, 2)
			return capsule
	return BoxMesh.new()
