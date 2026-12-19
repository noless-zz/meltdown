extends RefCounted

## The mine walls lay a skin pack's picture by the face rule (#1955, part 2 of
## #1945; SKN-1, SKN-2, GFX-2): seen from inside a tunnel or room, the picture
## reads the right way up and unmirrored on every wall, and on floors and
## ceilings its top points to the level's +Z; the wall shader uses that rule
## for the picture only, so the plating is untouched; the test picture fills
## the mine walls and the skin preview shows it on the mine tunnel and room.

const STEP_M: float = 0.1
const WALL_SHADER: String = "res://view/level_wall.gdshader"


## "" when, at `at` on a face of normal `normal`, a step to the viewer's
## `right` grows u and leaves v, and a step to the viewer's `up` shrinks v
## (the picture's rows run down): the picture reads right and unmirrored.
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


## The skin preview's tunnel and room, as the mine draws them.
func _preview_union() -> BoxUnion:
	var views: Dictionary = SkinPreviewViews.load_file(SkinPreviewViews.DEFAULT_FILE)
	var boxes: Array[BoxBounds] = []
	boxes.assign(views.get("mine_boxes", []))
	return BoxUnion.new(boxes)


## Every face kind of the mine: from the middle of its box, each of the four
## walls of the tunnel and of the room reads right; the floor and the ceiling
## read right to someone facing +Z, the level's fixed direction for them.
## The mine's quads carry the normal into the box, the pilot's side.
func test_the_six_facings_of_the_tunnel_and_room_read_right_from_inside() -> String:
	var union: BoxUnion = _preview_union()
	if union.boxes.size() < 2:
		return "the preview has %d mine boxes, not a tunnel and a room" % union.boxes.size()
	var seen: Dictionary = {}
	for quad: Dictionary in LevelFaces.quads(union):
		var box: BoxBounds = union.boxes[int(quad["box"])]
		var eye: Vector3 = (box.min_corner + box.max_corner) * 0.5
		var normal: Vector3 = quad["normal"]
		var at: Vector3 = ((quad["min"] as Vector3) + (quad["max"] as Vector3)) * 0.5
		if (eye - at).dot(normal) <= 0.0:
			return "box %d: a quad's normal %s points away from the inside" % [quad["box"], normal]
		var look: Basis
		var what: String = "box %d, normal %s" % [quad["box"], normal]
		if absf(normal.y) > 0.5:
			# Lying on the floor or hanging under the ceiling, head to +Z, looking at the face.
			look = Basis.looking_at(-normal, SkinFaceUV.FLAT_UP)
		else:
			look = Basis.looking_at(at - eye, Vector3.UP)
		var problem: String = _reads_right(at, normal, look.x, look.y, what)
		if problem != "":
			return problem
		seen[normal] = true
	return "" if seen.size() == 6 else "only the facings %s found in the tunnel and room" % [seen.keys()]


## Walls facing each other across a tunnel are not mirror copies, and the
## picture is the same size on every face (one repeat per `tile_m`).
func test_facing_walls_are_not_mirrored_and_keep_scale() -> String:
	var at: Vector3 = Vector3(0.3, -0.7, -9.0)
	for pair: Array in [[Vector3.RIGHT, Vector3.LEFT], [Vector3.BACK, Vector3.FORWARD], [Vector3.UP, Vector3.DOWN]]:
		var a: Vector2 = SkinFaceUV.uv(at, pair[0])
		var b: Vector2 = SkinFaceUV.uv(at, pair[1])
		if not is_equal_approx(a.x, -b.x) or not is_equal_approx(a.y, b.y):
			return "%s reads %s, %s reads %s" % [pair[0], a, pair[1], b]
	for normal: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD, Vector3.UP, Vector3.DOWN]:
		var axes: Dictionary = SkinFaceUV.axes(normal)
		var right: Vector3 = axes["right"]
		var up: Vector3 = axes["up"]
		if not is_equal_approx(right.length(), 1.0) or not is_zero_approx(right.dot(up)) \
				or not is_zero_approx(right.dot(normal)) or not is_zero_approx(up.dot(normal)):
			return "%s: the picture's right %s and top %s do not lie square on the face" % [normal, right, up]
	return ""


## The wall shader lays the picture with `skin_face_uv` in the level's space
## and leans a normal image along the picture's own axes; the plating keeps
## its axes, so the `default` look is untouched.
func test_the_wall_shader_lays_the_skin_by_the_face_rule() -> String:
	var shader: String = FileAccess.get_file_as_string(WALL_SHADER)
	var wanted: Array[String] = [
		"#include \"%s\"" % SkinFaceUV.SHADER_INCLUDE,
		"vec2 skin_uv = skin_face_uv(world_position, world_normal) / skin_tile;",
		"skin_face_axes(world_normal, skin_right, skin_up);",
		"slope -= lean.x * skin_right + lean.y * skin_up;",
		"vec2 cell = along / plate;",
		"vec2 to_line = abs(fract(along / grid_spacing + 0.5) - 0.5) * grid_spacing;",
	]
	for line: String in wanted:
		if not shader.contains(line):
			return "%s lacks \"%s\"" % [WALL_SHADER, line]
	for old: String in ["along / skin_tile", "lean.x * axis_u"]:
		if shader.contains(old):
			return "the old skin layout \"%s\" is still in %s" % [old, WALL_SHADER]
	var rule: String = FileAccess.get_file_as_string(SkinFaceUV.SHADER_INCLUDE)
	if not rule.contains("right = cross(up, face);") or not rule.contains("return vec2(dot(p, right), -dot(p, up));"):
		return "%s no longer lays u along up x normal and v down the picture" % SkinFaceUV.SHADER_INCLUDE
	var compiled: Shader = load(WALL_SHADER) as Shader
	if compiled == null or compiled.get_shader_uniform_list().is_empty():
		return "%s does not load" % WALL_SHADER
	return ""


## The test pack fills the mine walls' colour image, and only the targets it lists.
func test_the_test_pack_fills_the_mine_walls() -> String:
	if not SkinTestImage.TARGETS.has(Skins.WALL_TARGET):
		return "the test picture does not cover %s" % Skins.WALL_TARGET
	var written: String = SkinTestImage.write_pack()
	if written != "":
		return written
	var pack: Dictionary = SkinPack.load_dir(SkinTestImage.ROOT.path_join(SkinTestImage.ID), Skins.slot_list())
	if pack.has("error"):
		return "the test pack was refused: %s" % pack["error"]
	var images: Dictionary = pack["images"]
	if not images.has("%s.albedo" % Skins.WALL_TARGET):
		return "the test pack does not fill %s.albedo" % Skins.WALL_TARGET
	return "" if images.size() == SkinTestImage.TARGETS.size() else "the test pack fills %s" % [images.keys()]


## Which preview views the test picture is seen on: the mine tunnel and room,
## the robots (#1984), the reactor (#1985), the guns and shots (#1986), the
## other pickups (#1987), the hazards (#1988), the exit (#1989), the hangar behind it (#2658), the miners (#1990), the mine room's props (#2451), the
## cockpit (#2026) and the base views (the props, #1991), never the ship.
func test_the_test_picture_shows_on_the_mine_robot_and_base_views_only() -> String:
	var views: Dictionary = SkinPreviewViews.load_file(SkinPreviewViews.DEFAULT_FILE)
	if views.has("error"):
		return views["error"]
	var shown: Array[String] = []
	for view: Dictionary in views["views"]:
		if SkinTestImage.shows_on(view):
			shown.append(String(view["id"]))
	var wanted: Array[String] = ["mine_tunnel", "robots", "reactor", "weapons", "pickups", "hazards", "exit", "exit_hangar", "miners", "mine_room", "mine_props", "cockpit", "base_walls_and_floor",
			"base_door_walls_and_floor", "base_props", "dig_hangar", "end_screen_room", "launch_wall"]
	return "" if shown == wanted else "the test picture shows on %s, expected %s" % [shown, wanted]


## `--test-image` puts the picture on the mine walls of the tunnel and room views.
func test_the_preview_shows_the_test_image_on_the_mine_walls() -> String:
	var preview: SkinPreview = (load("res://view/skin_preview.tscn") as PackedScene).instantiate() as SkinPreview
	var problem: String = preview.open(PackedStringArray([SkinPreview.TEST_IMAGE_ARG]))
	if problem == "" and Skins.active_id() != SkinTestImage.ID:
		problem = "the preview shows %s, not the test image (%s)" % [Skins.active_id(), preview.refusal]
	if problem == "" and Skins.texture("%s.albedo" % Skins.WALL_TARGET) == null:
		problem = "the test image gives the mine walls no colour image"
	var mine_views: int = 0
	for index: int in preview.views().size():
		var view: Dictionary = preview.views()[index]
		if problem == "" and view["place"] == SkinPreviewViews.PLACE_MINE and SkinTestImage.shows_on(view):
			mine_views += 1
			problem = preview.show_view(index, SkinPreviewViews.NORMAL)
	preview.free()
	Skins.apply(Skins.DEFAULT_ID)
	if problem == "" and mine_views < 2:
		problem = "%d mine views show the test image, not the tunnel and the room" % mine_views
	return problem
