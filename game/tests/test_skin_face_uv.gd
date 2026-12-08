extends RefCounted

## `SkinFaceUV` and the home base surface shader (#1954, part 1 of #1945;
## SKN-1, SKN-2, GFX-2): seen from the room's centre, a pack's picture lies the
## right way up and unmirrored on every wall and on the floor, whose top points
## to the hangar door; the shader uses the same rule; the test picture makes a
## pack the loader takes.

const STEP_M: float = 0.1
const WEAR: String = "res://view/hub_room_wear.gdshaderinc"


## "" when, looking at the point `at` of a face of normal `normal` (both in the
## part's space) with the viewer's right `right` and up `up`, a step to the
## right grows u and a step up shrinks v (the picture's rows run down).
func _reads_right(at: Vector3, normal: Vector3, right: Vector3, up: Vector3, what: String) -> String:
	var here: Vector2 = SkinFaceUV.uv(at, normal)
	var to_right: Vector2 = SkinFaceUV.uv(at + right * STEP_M, normal)
	var above: Vector2 = SkinFaceUV.uv(at + up * STEP_M, normal)
	if not to_right.x > here.x + STEP_M * 0.5:
		return "%s: a point to the viewer's right has u %.3f, not more than %.3f (mirrored)" % [what, to_right.x, here.x]
	if not absf(to_right.y - here.y) < 0.001:
		return "%s: a point to the viewer's right moves v from %.3f to %.3f (turned)" % [what, here.y, to_right.y]
	if not above.y < here.y - STEP_M * 0.5:
		return "%s: a point above has v %.3f, not less than %.3f (upside down)" % [what, above.y, here.y]
	return ""


## The six facings, each seen from the side its normal points to: walls with
## up up, the floor and the ceiling with the picture's top to +Z.
func test_each_facing_reads_right_from_the_side_it_faces() -> String:
	var facings: Dictionary = {"+x": Vector3.RIGHT, "-x": Vector3.LEFT, "+z": Vector3.BACK, "-z": Vector3.FORWARD,
		"floor": Vector3.UP, "ceiling": Vector3.DOWN}
	for what: String in facings:
		var normal: Vector3 = facings[what]
		var up_hint: Vector3 = SkinFaceUV.FLAT_UP if absf(normal.y) > 0.5 else Vector3.UP
		var eye: Basis = Basis.looking_at(-normal, up_hint)
		var problem: String = _reads_right(normal * 0.05, normal, eye.x, eye.y, what)
		if problem != "":
			return problem
	return ""


## Opposite walls no longer share one layout: the same point read on a +x and a
## -x face gives opposite u.
func test_opposite_walls_are_not_mirror_copies() -> String:
	var at: Vector3 = Vector3(0.0, 0.4, 0.7)
	var plus: Vector2 = SkinFaceUV.uv(at, Vector3.RIGHT)
	var minus: Vector2 = SkinFaceUV.uv(at, Vector3.LEFT)
	return "" if is_equal_approx(plus.x, -minus.x) and is_equal_approx(plus.y, minus.y) \
			else "+x reads %s, -x reads %s" % [plus, minus]


## The home base room as built: from the room's centre at eye height, every
## wall's inner face reads right, and the floor reads right to someone facing
## the hangar door.
func test_the_home_base_walls_and_floor_read_right_from_inside() -> String:
	var spec: HubRoomSpec = HubRoomSpec.load_shipped()
	if spec.error != "":
		return spec.error
	var plain: StandardMaterial3D = StandardMaterial3D.new()
	var parts: Array[MeshInstance3D] = HubRoomParts.shell(spec, {"walls": plain, "floor": plain, "ceiling": plain}, 1)
	var eye: Vector3 = Vector3(spec.centre.x, 0.0, spec.centre.y)
	# The floor's picture lies square to the room, its top to the wall the door is in.
	var door_offset: Vector3 = _door(spec) - eye
	door_offset.y = 0.0
	var door: Vector3 = Vector3.ZERO
	var door_axis: int = Vector3.AXIS_X if absf(door_offset.x) > absf(door_offset.z) else Vector3.AXIS_Z
	door[door_axis] = signf(door_offset[door_axis])
	var problem: String = ""
	var seen: int = 0
	for part: MeshInstance3D in parts:
		if problem != "" or not ["WallLeft", "WallRight", "WallFront", "WallBack", "Floor"].has(String(part.name)):
			continue
		seen += 1
		var size: Vector3 = (part.mesh as BoxMesh).size
		var centre: Vector3 = part.position
		var to_eye: Vector3 = eye - centre
		var thin: int = size.min_axis_index()
		var normal: Vector3 = Vector3.ZERO
		normal[thin] = signf(to_eye[thin])
		var face: Vector3 = normal * size[thin] * 0.5
		var look: Basis
		if part.name == "Floor":
			if not door.is_equal_approx(SkinFaceUV.FLAT_UP):
				problem = "the hangar door is not in the +Z wall, where the floor picture's top points: %s" % door_offset
				continue
			look = Basis.looking_at(Vector3.DOWN, door)
		else:
			look = Basis.looking_at((centre + face) - eye, Vector3.UP)
		problem = _reads_right(face, normal, look.x, look.y, String(part.name))
	for part: MeshInstance3D in parts:
		part.free()
	if problem == "" and seen != 5:
		problem = "%d of 4 walls and the floor found" % seen
	return problem


## The shader lays the picture with the same rule, and the old shared layout
## (`p.zy` / `p.xz` / `p.xy`) is gone.
func test_the_shader_uses_the_face_rule() -> String:
	var wear: String = FileAccess.get_file_as_string(WEAR)
	var rule: String = FileAccess.get_file_as_string(SkinFaceUV.SHADER_INCLUDE)
	if not wear.contains("#include \"%s\"" % SkinFaceUV.SHADER_INCLUDE):
		return "the home base surface does not include %s" % SkinFaceUV.SHADER_INCLUDE
	if not wear.contains("skin_face_uv(p, local_normal) / skin_tile"):
		return "the home base surface does not lay its skin with skin_face_uv"
	if wear.contains("p.zy"):
		return "the old shared face layout is still in %s" % WEAR
	for line: String in ["up = vec3(0.0, 0.0, 1.0);", "up = vec3(0.0, 1.0, 0.0);",
			"right = cross(up, face);", "return vec2(dot(p, right), -dot(p, up));"]:
		if not rule.contains(line):
			return "%s lacks \"%s\", which SkinFaceUV follows" % [SkinFaceUV.SHADER_INCLUDE, line]
	return ""


## The test picture's arrow is on the left and points up (red at its top
## centre, ground beside the tip), and its F is on the right.
func test_the_test_picture_shows_an_up_arrow_left_and_an_f_right() -> String:
	var picture: Image = SkinTestImage.image()
	if picture.get_width() != SkinTestImage.SIZE_PX or picture.get_height() != SkinTestImage.SIZE_PX:
		return "the picture is %dx%d" % [picture.get_width(), picture.get_height()]
	var checks: Dictionary = {
		Vector2i(128, 70): SkinTestImage.ARROW, Vector2i(128, 420): SkinTestImage.ARROW,
		Vector2i(60, 70): SkinTestImage.GROUND, Vector2i(60, 190): SkinTestImage.ARROW,
		Vector2i(440, 100): SkinTestImage.LETTER, Vector2i(440, 420): SkinTestImage.GROUND,
		Vector2i(320, 420): SkinTestImage.LETTER, Vector2i(256, 256): SkinTestImage.GROUND,
	}
	for at: Vector2i in checks:
		var colour: Color = picture.get_pixelv(at)
		var wanted: Color = checks[at]
		if absf(colour.r - wanted.r) + absf(colour.g - wanted.g) + absf(colour.b - wanted.b) > 0.02:
			return "pixel %s is %s, expected %s" % [at, colour, wanted]
	return ""


## The test pack is written outside the build's packs and the dev menu's
## storage, and the loader takes it with the picture on the base walls and floor.
func test_the_test_pack_loads_and_fills_the_base_targets() -> String:
	var written: String = SkinTestImage.write_pack()
	if written != "":
		return written
	if SkinTestImage.ROOT == SkinRoots.STORAGE_ROOT or SkinTestImage.ROOT == Skins.ROOT:
		return "the test pack would be listed as a pack to pick"
	var pack: Dictionary = SkinPack.load_dir(SkinTestImage.ROOT.path_join(SkinTestImage.ID), Skins.slot_list())
	if pack.has("error"):
		return "the test pack was refused: %s" % pack["error"]
	for target: String in [Skins.BASE_WALLS_TARGET, Skins.BASE_FLOOR_TARGET]:
		if not (pack["images"] as Dictionary).has("%s.albedo" % target):
			return "the test pack does not fill %s.albedo" % target
	return ""


## The preview's `--test-image` opens the test pack and shows it on the base views.
func test_the_preview_shows_the_test_image() -> String:
	var preview: SkinPreview = (load("res://view/skin_preview.tscn") as PackedScene).instantiate() as SkinPreview
	var problem: String = preview.open(PackedStringArray([SkinPreview.TEST_IMAGE_ARG]))
	if problem == "" and Skins.active_id() != SkinTestImage.ID:
		problem = "the preview shows %s, not the test image (%s)" % [Skins.active_id(), preview.refusal]
	var base_views: int = 0
	for index: int in preview.views().size():
		if problem == "" and preview.views()[index]["place"] == SkinPreviewViews.PLACE_BASE:
			base_views += 1
			problem = preview.show_view(index, SkinPreviewViews.NORMAL)
	preview.free()
	Skins.apply(Skins.DEFAULT_ID)
	if problem == "" and base_views < 2:
		problem = "%d base views: one view cannot show all four walls" % base_views
	return problem


## The hangar door prop's place in the room.
func _door(spec: HubRoomSpec) -> Vector3:
	for prop: Dictionary in spec.props:
		if prop["id"] == "hangar_door":
			return prop["position"]
	return Vector3(spec.centre.x, 0.0, spec.centre.y)
