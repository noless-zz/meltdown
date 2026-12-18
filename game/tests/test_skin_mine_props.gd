extends RefCounted

## The `mine_props` skin target (#2451; SKN-1, SKN-2, SKN-3, SKN-6, GFX-2,
## ARC-3): the mine rooms' girders, pipes, machinery and rock outcrops take a
## pack's images; under `default` their materials hold exactly the values they
## had before and no image; a pack dresses them live and adds no material; the
## picture lies by `SkinObjectUV` in each prop's own space, so the arrow of the
## test picture points up and the F reads unmirrored on every side of a box
## prop, and its top points to -Z on the top and the bottom. The picture's
## tint is `test_skin_mine_props_tint.gd`, the pack checks
## `test_skin_mine_props_pack.gd`, the preview's view
## `test_skin_mine_props_preview.gd`. Every test that applies a pack puts
## `default` back.

const ROOT: String = "user://skin_tests_mine_props"
const PX: int = 16
const TARGET: String = Skins.MINE_PROPS_TARGET
const SHADER: String = "res://view/room_prop.gdshader"
## A room with a box prop stretched differently on every axis and set off the
## room's centre, so a picture laid from the wrong centre or by the wrong
## axis's size would show; and one of each other shape.
const ROOM: String = '{"shade_low": 0.5, "materials": {"steel": {"color": [0.5, 0.52, 0.55], "roughness": 0.55, "metallic": 0.2}, "rock": {"color": [0.4, 0.35, 0.29], "roughness": 0.95, "metallic": 0.0}}, "modules": {"room": [{"part": 0, "shape": "box", "material": "steel", "at": [0.3, -0.2, 0.5], "size": [3.0, 2.0, 4.0], "axis": "y"}, {"part": 0, "shape": "beam", "material": "steel", "at": [-0.6, 0.6, 0.0], "size": [1.0, 1.0, 12.0], "axis": "z"}, {"part": 0, "shape": "cylinder", "material": "steel", "at": [0.0, 0.7, -0.6], "size": [10.0, 1.2, 1.2], "axis": "x"}, {"part": 0, "shape": "rock", "material": "rock", "at": [-0.7, -1.0, -0.7], "size": [3.0, 2.0, 3.0], "axis": "y"}]}}'
const FACES: Dictionary = {"front": Vector3(0.0, 0.0, -1.0), "back": Vector3(0.0, 0.0, 1.0),
		"left": Vector3(-1.0, 0.0, 0.0), "right": Vector3(1.0, 0.0, 0.0), "top": Vector3.UP, "bottom": Vector3.DOWN}


func _props() -> RoomProps:
	return RoomProps.parse(ROOM)


## The room's mesh: its one box, 20 m each way about the origin.
func _mesh(props: RoomProps, made: Dictionary[String, ShaderMaterial]) -> ArrayMesh:
	var boxes: Array[BoxBounds] = [BoxBounds.new(Vector3(-10, -10, -10), Vector3(10, 10, 10))]
	return RoomPropMeshes.build(props.props_for("room", 0), BoxUnion.new(boxes), 0, props, made, null, Color.WHITE)


## Writes pack `id` into `ROOT` with every `mine_props` slot filled by
## `colour` (or the test picture), and `extra` merged into the manifest.
func _write_pack(id: String, colour: Variant, extra: Dictionary = {}) -> String:
	var dir: String = ROOT.path_join(id)
	DirAccess.make_dir_recursive_absolute(dir)
	var picture: Image = SkinTestImage.image(PX * 4) if colour == null else Image.create_empty(PX, PX, false, Image.FORMAT_RGBA8)
	if colour != null:
		picture.fill(colour)
	var slots: Dictionary = {}
	for kind: String in SkinSlots.TEXTURE_KINDS:
		var file: String = "%s.%s.png" % [TARGET, kind]
		picture.save_png(dir.path_join(file))
		slots["%s.%s" % [TARGET, kind]] = {"file": file, "source": "test", "generator": "none", "licence": "CC0-1.0"}
	var manifest: Dictionary = {"id": id, "name": id, "slots": slots}
	manifest.merge(extra, true)
	var out: FileAccess = FileAccess.open(dir.path_join(SkinPack.MANIFEST), FileAccess.WRITE)
	out.store_string(JSON.stringify(manifest))
	out.close()
	return dir


func test_the_mine_props_slot_is_one_target_with_four_textures() -> String:
	var spec: Dictionary = Skins.slot_list()["targets"].get(TARGET, {})
	if spec.get("material") != "mine_prop" or not is_equal_approx(float(spec.get("tile_m", 0.0)), 1.0) \
			or int(spec.get("texture_px", 0)) != 256 or spec.get("textures") != SkinSlots.TEXTURE_KINDS:
		return "the mine_props target is %s" % spec
	if not SkinSlots.TEXTURES_ONLY.has("mine_prop"):
		return "a pack may give the mine props values"
	var pack: Dictionary = Skins.check(Skins.DEFAULT_ID)
	for kind: String in SkinSlots.TEXTURE_KINDS:
		if (pack["images"] as Dictionary).has("%s.%s" % [TARGET, kind]):
			return "default fills %s.%s" % [TARGET, kind]
	return "" if pack["values"].get(TARGET) == {} else "default gives the props values %s" % pack["values"].get(TARGET)


## SKN-3, GFX-2: under `default` each prop material holds the values it had
## before skins reached it, from the data and the level's look, and no image.
func test_default_leaves_the_props_materials_as_they_were() -> String:
	Skins.apply(Skins.DEFAULT_ID)
	var props: RoomProps = RoomProps.load_file()
	var look: Dictionary = LevelView.FALLBACK_LOOK
	var made: Dictionary[String, ShaderMaterial] = RoomPropMeshes.materials(props, look)
	if made.size() != props.materials.size():
		return "%d materials for %d in the file" % [made.size(), props.materials.size()]
	for name: String in props.materials:
		var entry: Dictionary = props.materials[name]
		var material: ShaderMaterial = made[name]
		var wanted: Dictionary = {"albedo": entry["color"], "roughness_value": entry["roughness"],
			"metallic_value": entry["metallic"], "fog_color": look["fog_color"], "fog_density": float(look["fog_density"])}
		for param: String in wanted:
			if material.get_shader_parameter(param) != wanted[param]:
				return "%s's %s is %s, was %s" % [name, param, material.get_shader_parameter(param), wanted[param]]
		for kind: String in SkinSlots.TEXTURE_KINDS:
			if material.get_shader_parameter("skin_use_%s" % kind) != false \
					or material.get_shader_parameter("skin_%s" % kind) != null:
				return "%s takes a %s image under default" % [name, kind]
	return ""


## A pack's images reach the prop materials already built and those built
## after it, at the slot's tile, and leave every own value; `default` takes
## them off again. The materials are the same objects, one per name (PRF-4).
func test_a_pack_dresses_the_props_live_and_default_undresses_them() -> String:
	Skins.apply(Skins.DEFAULT_ID)
	_write_pack("grey", Color.GRAY)
	var props: RoomProps = _props()
	var before: Dictionary[String, ShaderMaterial] = RoomPropMeshes.materials(props, LevelView.FALLBACK_LOOK)
	var reason: String = Skins.apply("grey", ROOT)
	var after: Dictionary[String, ShaderMaterial] = RoomPropMeshes.materials(props, LevelView.FALLBACK_LOOK)
	var problem: String = "" if reason == "" else "the pack was refused: %s" % reason
	for made: Dictionary in [before, after]:
		for name: String in made:
			var material: ShaderMaterial = made[name]
			for kind: String in SkinSlots.TEXTURE_KINDS:
				if problem == "" and (material.get_shader_parameter("skin_use_%s" % kind) != true
						or material.get_shader_parameter("skin_%s" % kind) != Skins.texture("%s.%s" % [TARGET, kind])):
					problem = "%s does not take the pack's %s" % [name, kind]
			if problem == "" and not is_equal_approx(float(material.get_shader_parameter("skin_tile")), 1.0):
				problem = "%s lays the pack at %s m" % [name, material.get_shader_parameter("skin_tile")]
			if problem == "" and material.get_shader_parameter("albedo") != props.materials[name]["color"]:
				problem = "the pack changed %s's own colour" % name
	var mesh: ArrayMesh = _mesh(props, before)
	if problem == "" and mesh.get_surface_count() != props.materials.size():
		problem = "the props drew %d surfaces under the pack" % mesh.get_surface_count()
	Skins.apply(Skins.DEFAULT_ID)
	if problem == "" and before["steel"].get_shader_parameter("skin_use_albedo") != false:
		problem = "default left the pack's image on the steel"
	return problem


## SKN-6: every corner of every prop carries in UV the object rule's (u, v),
## in metres from its own prop's centre, under its face's outward normal.
func test_every_props_uv_is_the_object_rule_from_its_centre() -> String:
	var props: RoomProps = _props()
	var boxes: Array[BoxBounds] = [BoxBounds.new(Vector3(-10, -10, -10), Vector3(10, 10, 10))]
	var made: Dictionary[String, ShaderMaterial] = RoomPropMeshes.materials(props, LevelView.FALLBACK_LOOK)
	var mesh: ArrayMesh = _mesh(props, made)
	var centres: Array[Vector3] = []
	for prop: Dictionary in props.props_for("room", 0):
		var room: Dictionary = RoomProps.placed(prop, boxes[0])
		centres.append(((room["min"] as Vector3) + (room["max"] as Vector3)) * 0.5)
	for surface: int in mesh.get_surface_count():
		var arrays: Array = mesh.surface_get_arrays(surface)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		if uvs.size() != points.size():
			return "surface %d has %d UVs for %d corners" % [surface, uvs.size(), points.size()]
		for index: int in points.size():
			var matched: bool = false
			for centre: Vector3 in centres:
				if uvs[index].is_equal_approx(SkinObjectUV.uv(points[index] - centre, normals[index])):
					matched = true
			if not matched:
				return "corner %s of surface %d has UV %s, no prop's rule" % [points[index], surface, uvs[index]]
	return ""


## SKN-6, #1905: the test picture, sampled through the mesh's own UVs, reads
## as drawn on each face of the box prop seen from outside: the arrow on the
## left pointing up and the F on the right, on the top and bottom the arrow
## pointing to -Z.
func test_the_test_picture_reads_right_on_every_face_of_a_prop() -> String:
	var props: RoomProps = _props()
	var mesh: ArrayMesh = _mesh(props, RoomPropMeshes.materials(props, LevelView.FALLBACK_LOOK))
	var arrays: Array = mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var tile: float = float(Skins.slot_list()["targets"][TARGET]["tile_m"])
	var picture: Image = SkinTestImage.image()
	# The box prop is the room's first, so its 12 triangles lead the steel surface.
	for what: String in FACES:
		var facing: Vector3 = FACES[what]
		var start: int = -1
		for triangle: int in 12:
			# The mesh stores normals packed, so they come back a hair off the axis.
			if normals[triangle * 3].dot(facing) > 0.999:
				start = triangle * 3
		if start < 0:
			return "the box prop has no %s face" % what
		var corners: Array[Vector3] = [points[start], points[start + 1], points[start + 2]]
		var laid: Array[Vector2] = [uvs[start], uvs[start + 1], uvs[start + 2]]
		var problem: String = _reads_as_drawn(picture, corners, laid, facing, tile, what)
		if problem != "":
			return problem
	return ""


## The room prop shader lays the pack from the mesh's UV by the object rule's
## axes, and under `default` its colour, roughness and glow are the old lines.
func test_the_shader_lays_the_pack_by_the_rule_and_keeps_the_old_look() -> String:
	var shader: String = FileAccess.get_file_as_string(SHADER)
	for line: String in ["#include \"%s\"" % SkinObjectUV.SHADER_INCLUDE, "vec2 skin_uv = UV / skin_tile;",
			"vec3 base = albedo;", "ALBEDO = base;",
			"ROUGHNESS = skin_use_roughness ? texture(skin_roughness, skin_uv).g : roughness_value;",
			"METALLIC = metallic_value;", "EMISSION = base * (1.0 - metallic_value) * ambient;",
			"skin_object_axes(normalize(prop_normal), skin_right, skin_up);", "prop_normal = NORMAL;"]:
		if not shader.contains(line):
			return "%s lacks \"%s\"" % [SHADER, line]
	return ""


## "" when the picture a viewer outside the face of outward normal `normal`
## sees about the triangle's first corner, through the triangle's UVs `laid`,
## is the test picture as drawn: one tile seen square, its pixel (x, y) at x
## to the viewer's right and y down.
func _reads_as_drawn(picture: Image, corners: Array[Vector3], laid: Array[Vector2], normal: Vector3, tile: float,
		what: String) -> String:
	var eye: Basis = Basis.looking_at(-normal, SkinObjectUV.FLAT_UP if absf(normal.y) > 0.5 else Vector3.UP)
	var checks: Dictionary = {
		Vector2i(128, 70): SkinTestImage.ARROW, Vector2i(60, 70): SkinTestImage.GROUND,
		Vector2i(60, 190): SkinTestImage.ARROW, Vector2i(128, 420): SkinTestImage.ARROW,
		Vector2i(440, 100): SkinTestImage.LETTER, Vector2i(440, 420): SkinTestImage.GROUND,
		Vector2i(320, 420): SkinTestImage.LETTER, Vector2i(256, 256): SkinTestImage.GROUND,
	}
	var px: float = float(picture.get_width())
	var at: Vector3 = corners[0]
	var origin: Vector2 = _uv_at(at, corners, laid)
	for seen: Vector2i in checks:
		var point: Vector3 = at + eye.x * (seen.x / px * tile) - eye.y * (seen.y / px * tile)
		var on: Vector2 = (_uv_at(point, corners, laid) - origin) / tile * px
		var colour: Color = picture.get_pixel(posmod(roundi(on.x), int(px)), posmod(roundi(on.y), int(px)))
		var wanted: Color = checks[seen]
		if absf(colour.r - wanted.r) + absf(colour.g - wanted.g) + absf(colour.b - wanted.b) > 0.02:
			return "%s face: the viewer sees %s at %s of the picture, expected %s (the arrow or F lies wrong)" % [
					what, colour, seen, wanted]
	return ""


## The UV at `point` on the plane of triangle `corners`, carried on from the
## corners' UVs `laid` as the GPU does across the face.
func _uv_at(point: Vector3, corners: Array[Vector3], laid: Array[Vector2]) -> Vector2:
	var side_a: Vector3 = corners[1] - corners[0]
	var side_b: Vector3 = corners[2] - corners[0]
	var to_point: Vector3 = point - corners[0]
	var aa: float = side_a.dot(side_a)
	var ab: float = side_a.dot(side_b)
	var bb: float = side_b.dot(side_b)
	var pa: float = to_point.dot(side_a)
	var pb: float = to_point.dot(side_b)
	var denominator: float = aa * bb - ab * ab
	var along_a: float = (bb * pa - ab * pb) / denominator
	var along_b: float = (aa * pb - ab * pa) / denominator
	return laid[0] + (laid[1] - laid[0]) * along_a + (laid[2] - laid[0]) * along_b
