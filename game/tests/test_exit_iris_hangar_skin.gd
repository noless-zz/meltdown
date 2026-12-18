extends RefCounted

## The hangar behind the exit iris in a skin pack (#2658, part of #1945; SKN-1,
## SKN-2, SKN-6, RUN-3, PRF-4): its walls and deck borrow the home base's
## `base_walls` and `base_floor` pictures, live, and give them back; `default`
## and a pack without those pictures leave every uniform as it was; seen from
## the iris the arrow-and-letter picture reads upright and unmirrored on both
## sides, the back wall and the deck; and it costs no slot, texture or draw
## call more. Every test that applies a pack puts `default` back.

const FIXTURES: String = "res://tests/fixtures/skins"
const PREFIXES: Dictionary[String, String] = {
	ExitIrisHangar.WALL_PREFIX: Skins.BASE_WALLS_TARGET,
	ExitIrisHangar.DECK_PREFIX: Skins.BASE_FLOOR_TARGET,
}
## What the picture shows at some of its pixels (`SkinTestImage`).
const SEEN: Dictionary[Vector2i, Color] = {
	Vector2i(128, 70): SkinTestImage.ARROW, Vector2i(60, 70): SkinTestImage.GROUND,
	Vector2i(60, 190): SkinTestImage.ARROW, Vector2i(128, 420): SkinTestImage.ARROW,
	Vector2i(440, 100): SkinTestImage.LETTER, Vector2i(440, 420): SkinTestImage.GROUND,
	Vector2i(320, 420): SkinTestImage.LETTER, Vector2i(256, 256): SkinTestImage.GROUND,
}


## Every uniform of the hangar's shader, by name.
func _uniforms(hangar: ExitIrisHangar) -> Dictionary:
	var values: Dictionary = {}
	for uniform: Dictionary in hangar.shader_material.shader.get_shader_uniform_list():
		values[uniform["name"]] = hangar.shader_material.get_shader_parameter(uniform["name"])
	return values


func test_a_pack_dresses_the_walls_and_deck_live_and_default_takes_it_off() -> String:
	Skins.apply(Skins.DEFAULT_ID)
	var hangar: ExitIrisHangar = ExitIrisHangar.new()
	var before: Dictionary = _uniforms(hangar)
	var problem: String = "" if before.size() > 20 else "the shader lists only %d uniforms" % before.size()
	for prefix: String in PREFIXES:
		for kind: String in ExitIrisHangar.SKIN_KINDS:
			if problem == "" and before["%s_use_%s" % [prefix, kind]] != false:
				problem = "under default the hangar reads %s_%s" % [prefix, kind]
	if problem == "":
		problem = Skins.apply("swap", FIXTURES)
	for prefix: String in PREFIXES:
		var target: String = PREFIXES[prefix]
		var dressed: Dictionary = _uniforms(hangar)
		for kind: String in ExitIrisHangar.SKIN_KINDS:
			# The very texture the base draws with, so it adds no texture memory.
			var picture: Texture2D = Skins.texture("%s.%s" % [target, kind])
			if problem == "" and (picture == null or dressed["%s_%s" % [prefix, kind]] != picture \
					or dressed["%s_use_%s" % [prefix, kind]] != true):
				problem = "%s.%s does not reach the hangar" % [target, kind]
		if problem == "" and not is_equal_approx(float(dressed["%s_tile" % prefix]),
				float(Skins.slot_list()["targets"][target]["tile_m"])):
			problem = "%s repeats every %s m" % [target, dressed["%s_tile" % prefix]]
	for key: String in before:
		if problem == "" and not key.contains("skin") and _uniforms(hangar)[key] != before[key]:
			problem = "the pack changed the hangar's own %s" % key
	Skins.apply(Skins.DEFAULT_ID)
	if problem == "" and _uniforms(hangar) != before:
		problem = "default did not give the hangar its look back"
	hangar.free()
	return problem


## The fixture `tint` gives the base walls and floor colour values and no
## picture: the hangar keeps its own look.
func test_a_pack_without_base_pictures_changes_nothing() -> String:
	Skins.apply(Skins.DEFAULT_ID)
	var hangar: ExitIrisHangar = ExitIrisHangar.new()
	var before: Dictionary = _uniforms(hangar)
	var problem: String = Skins.apply("tint", FIXTURES)
	if problem == "" and _uniforms(hangar) != before:
		problem = "a pack without base pictures changed the hangar"
	Skins.apply(Skins.DEFAULT_ID)
	hangar.free()
	return problem


## From a ship in front of the iris, facing it: each face is found by a real
## line of sight through the iris, and read along the way the ship sees it.
func test_the_test_picture_reads_right_seen_from_the_iris() -> String:
	var hangar: ExitIrisHangar = ExitIrisHangar.new()
	var eye: Vector3 = Vector3(0.0, 0.0, -1.0)
	var ahead: Basis = Basis.looking_at(Vector3.BACK, Vector3.UP)
	var right: Vector3 = ahead.x
	# Each face: a line of sight to it, its inward normal, and the way its
	# picture's right and top run for the pilot.
	var faces: Dictionary[String, Array] = {
		"back wall": [Vector3(0.02, 0.01, 1.0), Vector3.FORWARD, right, Vector3.UP],
		"right wall": [right + Vector3.BACK, -right, Vector3.FORWARD, Vector3.UP],
		"left wall": [-right + Vector3.BACK, right, Vector3.BACK, Vector3.UP],
		"deck": [Vector3.DOWN + Vector3.BACK, Vector3.UP, right, Vector3.BACK],
	}
	var problem: String = ""
	for face: String in faces:
		var sight: Vector3 = (faces[face][0] as Vector3).normalized()
		var normal: Vector3 = faces[face][1]
		var found: Variant = hangar.hit(eye, sight)
		if problem == "" and (found == null or hangar.gate_point(eye, found) == null):
			problem = "the %s is not seen through the iris" % face
		elif problem == "" and not _has_face(hangar, found, normal):
			problem = "the line of sight meets another face than the %s" % face
		elif problem == "":
			problem = _reads(hangar, found, normal, faces[face][2], faces[face][3], face)
	hangar.free()
	return problem


func test_the_shader_lays_it_by_the_same_rule_and_spares_the_ceiling() -> String:
	var code: String = ExitIrisHangar.SHADER.code
	if not code.contains("#include \"%s\"" % SkinFaceUV.SHADER_INCLUDE):
		return "the hangar does not include %s" % SkinFaceUV.SHADER_INCLUDE
	if not code.contains("skin_face_uv(local_pos - vec3(0.0, (floor_y + ceiling_y) * 0.5, depth_m * 0.5), local_normal)"):
		return "the shader does not lay the picture as ExitIrisHangar.skin_uv does"
	return "" if code.contains("} else if (local_normal.y > -0.5) {") else "the ceiling may take the walls' picture"


## A white picture is dimmer than every painted lamp, so the way in still
## reads as lit (SKN-2).
func test_a_white_picture_stays_under_the_lamps() -> String:
	var look: Dictionary = ExitIrisHangarLook.shared()
	for key: String in ["strip_color", "deck_color"]:
		var lamp: float = (look[key] as Color).srgb_to_linear().get_luminance()
		if float(look["skin_light"]) >= lamp:
			return "a white picture is drawn at %.2f, the %s at %.2f" % [look["skin_light"], key, lamp]
	return ""


func test_the_preview_looks_into_the_hangar_with_the_test_picture_on() -> String:
	var preview: SkinPreview = (load("res://view/skin_preview.tscn") as PackedScene).instantiate() as SkinPreview
	var problem: String = preview.open(PackedStringArray([SkinPreview.TEST_IMAGE_ARG]))
	var seen: bool = false
	for index: int in preview.views().size():
		if problem != "" or preview.views()[index]["id"] != "exit_hangar":
			continue
		problem = preview.show_view(index, SkinPreviewViews.NORMAL)
		for node: Node in preview.find_children("*", "ExitIrisHangar", true, false):
			seen = true
			for prefix: String in PREFIXES:
				if problem == "" and (Skins.texture("%s.albedo" % PREFIXES[prefix]) == null or _uniforms(node)[
						"%s_albedo" % prefix] != Skins.texture("%s.albedo" % PREFIXES[prefix])):
					problem = "the preview's hangar does not show the test picture as %s" % prefix
	preview.free()
	Skins.apply(Skins.DEFAULT_ID)
	return problem if problem != "" or seen else "no exit_hangar view with a hangar in it"


## Whether the box has a triangle of inward normal `normal` in whose plane
## `point` lies.
func _has_face(hangar: ExitIrisHangar, point: Vector3, normal: Vector3) -> bool:
	var arrays: Array = hangar.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	for index: int in vertices.size():
		if normals[index].dot(normal) > 0.99 and absf((vertices[index] - point).dot(normal)) < 0.001:
			return true
	return false


## "" when the picture laid round `at` shows what it should at each of `SEEN`,
## stepping along the pilot's `right` and against his `up`.
func _reads(hangar: ExitIrisHangar, at: Vector3, normal: Vector3, right: Vector3, up: Vector3, face: String) -> String:
	var tile: float = 2.0
	var picture: Image = SkinTestImage.image()
	var px: float = float(picture.get_width())
	# The picture's top left corner nearest `at`.
	var into: Vector2 = hangar.skin_uv(at, normal).posmod(tile)
	var corner: Vector3 = at - right * into.x + up * into.y
	for pixel: Vector2i in SEEN:
		var point: Vector3 = corner + right * (pixel.x / px * tile) - up * (pixel.y / px * tile)
		var on: Vector2 = hangar.skin_uv(point, normal) / tile * px
		var colour: Color = picture.get_pixel(posmod(roundi(on.x), int(px)), posmod(roundi(on.y), int(px)))
		var wanted: Color = SEEN[pixel]
		if absf(colour.r - wanted.r) + absf(colour.g - wanted.g) + absf(colour.b - wanted.b) > 0.02:
			return "on the %s the pilot sees %s at %s of the picture, expected %s" % [face, colour, pixel, wanted]
	return ""
