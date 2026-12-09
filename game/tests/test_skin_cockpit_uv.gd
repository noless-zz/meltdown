extends RefCounted

## The cockpit lays a skin pack's image one known way from the seat (#2026,
## part 3i of #1945; SKN-1, SKN-2, SKN-6, GFX-2): the object rule
## (`SkinObjectUV`) in the cockpit's own space with each face's normal taken
## towards the seat. On a face ahead of or beside the pilot the image's top is
## the cockpit's up and it reads unmirrored from the seat; on the roof and floor
## its top points ahead (-Z). The test picture's arrow and F are laid on real
## pieces of every preset's frame and read from the eye point.

const FrameTests := preload("res://tests/test_cockpit_frame.gd")
const SHADER: String = "res://xr/cockpit_surface.gdshader"
const STEP_M: float = 0.02
## The parts whose faces take the pack, and whether each is a box.
const SKINNED_PARTS: Dictionary = {"Solid": false, "Ledge": true, "Rim": true, "Pillars": true}
## Each face a pilot sees, by the axis its normal towards the seat runs along.
const FACES: Dictionary = {
	"front": Vector3(0.0, 0.0, 1.0),
	"left side": Vector3(1.0, 0.0, 0.0),
	"right side": Vector3(-1.0, 0.0, 0.0),
	"roof": Vector3(0.0, -1.0, 0.0),
	"floor": Vector3(0.0, 1.0, 0.0),
}
const AHEAD: Vector3 = Vector3(0.0, 0.0, -1.0)


## Every face of the skinned parts the eye looks at, as [point, normal] in the
## frame's space: a shell quad itself, a box's face towards the eye.
static func _faces(frame: CockpitFrame) -> Array:
	var result: Array = []
	for part_name: String in SKINNED_PARTS:
		var deep: bool = SKINNED_PARTS[part_name]
		for placed: Transform3D in frame.instance_transforms(part_name):
			var point: Vector3 = placed * Vector3(0.0, 0.0, 0.5 if deep else 0.0)
			result.append([point, placed.basis.z.normalized()])
	return result


## The face among `faces` whose normal towards the seat leans most along
## `axis`, or [] when none leans that way.
static func _facing(faces: Array, axis: Vector3) -> Array:
	var best: Array = []
	var best_dot: float = 0.0
	for face: Array in faces:
		var lean: float = CockpitMaterials.seat_normal(face[0], face[1]).dot(axis)
		if lean > best_dot:
			best_dot = lean
			best = face
	return best


## Up for a viewer at the seat: the cockpit's up on a front or side face,
## straight ahead on the roof and floor.
static func _up_hint(axis: Vector3) -> Vector3:
	return AHEAD if absf(axis.y) > 0.5 else Vector3.UP


## "" when, seen from the seat at `point` on a face of normal `normal`, a step
## to the viewer's right grows u and a step up shrinks v.
static func _reads_right(point: Vector3, normal: Vector3, up_hint: Vector3, what: String) -> String:
	var eye: Basis = Basis.looking_at(point, up_hint)
	var here: Vector2 = CockpitMaterials.skin_uv(point, normal)
	var to_right: Vector2 = CockpitMaterials.skin_uv(point + eye.x * STEP_M, normal)
	var above: Vector2 = CockpitMaterials.skin_uv(point + eye.y * STEP_M, normal)
	if not to_right.x > here.x + STEP_M * 0.5:
		return "%s: a point to the right seen from the seat has u %.4f, not more than %.4f (mirrored)" % [
				what, to_right.x, here.x]
	if not absf(to_right.y - here.y) < STEP_M * 0.3:
		return "%s: a point to the right moves v from %.4f to %.4f (turned)" % [what, here.y, to_right.y]
	if not above.y < here.y - STEP_M * 0.5:
		return "%s: a point above seen from the seat has v %.4f, not less than %.4f (upside down)" % [
				what, above.y, here.y]
	return ""


## "" when the picture seen from the seat around `point` is the test picture
## as drawn: one tile seen square to the face, pixel (x, y) at x to the right
## and y down. `eye` looks from the seat at the face.
static func _seen_reads_right(picture: Image, point: Vector3, normal: Vector3, eye: Basis, tile: float,
		what: String) -> String:
	var origin: Vector2 = CockpitMaterials.skin_uv(point, normal)
	var checks: Dictionary = {
		Vector2i(128, 70): SkinTestImage.ARROW, Vector2i(60, 70): SkinTestImage.GROUND,
		Vector2i(60, 190): SkinTestImage.ARROW, Vector2i(128, 420): SkinTestImage.ARROW,
		Vector2i(440, 100): SkinTestImage.LETTER, Vector2i(440, 420): SkinTestImage.GROUND,
		Vector2i(320, 420): SkinTestImage.LETTER, Vector2i(256, 256): SkinTestImage.GROUND,
	}
	var px: float = float(picture.get_width())
	for seen: Vector2i in checks:
		var at: Vector3 = point + eye.x * (seen.x / px * tile) - eye.y * (seen.y / px * tile)
		var on: Vector2 = (CockpitMaterials.skin_uv(at, normal) - origin) / tile * px
		var colour: Color = picture.get_pixel(posmod(roundi(on.x), int(px)), posmod(roundi(on.y), int(px)))
		var wanted: Color = checks[seen]
		if absf(colour.r - wanted.r) + absf(colour.g - wanted.g) + absf(colour.b - wanted.b) > 0.02:
			return "%s: from the seat the pilot sees %s at %s of the picture, expected %s (the arrow or F lies wrong)" % [
					what, colour, seen, wanted]
	return ""


## Every face of every preset's skinned parts reads right from the seat, from
## either side of the mesh. Presets 1 and 2 have a front face, a side face on
## each hand, a roof and a floor; a wider window has fewer (preset 3 nothing
## ahead that faces the seat more than it faces up or down, preset 4 only roof
## and floor), but every frame has a roof and a floor.
func test_every_face_reads_right_from_the_seat() -> String:
	for number: int in range(1, 5):
		var frame: CockpitFrame = CockpitFrame.new(FrameTests.spec_for(number))
		var faces: Array = _faces(frame)
		frame.free()
		var kinds: Dictionary = {}
		for face: Array in faces:
			var axis: Vector3 = SkinObjectUV.axes(CockpitMaterials.seat_normal(face[0], face[1]))["face"]
			kinds[FACES.find_key(axis)] = true
			for normal: Vector3 in [face[1], -face[1]]:
				var problem: String = _reads_right(face[0], normal, _up_hint(axis),
						"preset %d face at %s" % [number, face[0]])
				if problem != "":
					return problem
		for what: String in FACES:
			if not kinds.has(what) and (number <= 2 or what in ["roof", "floor"]):
				return "preset %d: no %s face" % [number, what]
	return ""


## The test picture's arrow points up and the F is unmirrored on each of those
## faces of the first preset's frame, seen from the seat; on the roof and floor
## the arrow points ahead.
func test_the_test_picture_reads_right_from_the_seat() -> String:
	var frame: CockpitFrame = CockpitFrame.new(FrameTests.spec_for(1))
	var faces: Array = _faces(frame)
	frame.free()
	var tile: float = float(Skins.slot_list()["targets"][Skins.COCKPIT_TARGET]["tile_m"])
	var picture: Image = SkinTestImage.image()
	for what: String in FACES:
		var axis: Vector3 = FACES[what]
		var face: Array = _facing(faces, axis)
		if face.is_empty():
			return "no %s face" % what
		# Seen square to the face the picture lies on, from the seat's side.
		var eye: Basis = Basis.looking_at(-axis, _up_hint(axis))
		for normal: Vector3 in [face[1], -face[1]]:
			var problem: String = _seen_reads_right(picture, face[0], normal, eye, tile, what)
			if problem != "":
				return problem
	return ""


## Seen from the seat, a step ahead on the floor or roof is a step up the picture.
func test_on_the_roof_and_floor_the_picture_points_ahead() -> String:
	for point: Vector3 in [Vector3(0.1, -0.6, -0.2), Vector3(-0.1, 0.6, -0.2)]:
		var normal: Vector3 = Vector3(0.0, signf(point.y), 0.0)
		var here: Vector2 = CockpitMaterials.skin_uv(point, normal)
		var ahead: Vector2 = CockpitMaterials.skin_uv(point + AHEAD * STEP_M, normal)
		if not (ahead.y < here.y - STEP_M * 0.5 and is_equal_approx(ahead.x, here.x)):
			return "at %s a step ahead moves (u, v) from %s to %s, not up the picture" % [point, here, ahead]
	return ""


## The shader lays the pack by the same rule: the object rule's include, the
## point and normal in the cockpit's frame, the normal turned to the seat. No
## third rule: the include's lines are the ones `SkinObjectUV` follows.
func test_the_surface_shader_uses_the_object_rule_towards_the_seat() -> String:
	var shader: String = FileAccess.get_file_as_string(SHADER)
	if not shader.contains("#include \"%s\"" % SkinObjectUV.SHADER_INCLUDE):
		return "the cockpit shader does not include %s" % SkinObjectUV.SHADER_INCLUDE
	for line: String in ["mat4 view_to_cockpit = inverse(MODEL_MATRIX) * INV_VIEW_MATRIX;",
			"if (dot(seat_normal, seat_metres) > 0.0) {", "seat_normal = -seat_normal;",
			"skin_uv = skin_object_uv(seat_metres, seat_normal) / skin_tile;",
			"skin_object_axes(seat_normal, skin_right, skin_up);"]:
		if not shader.contains(line):
			return "the cockpit shader lacks \"%s\"" % line
	if shader.contains("metres / skin_tile") or shader.contains("NORMAL_MAP"):
		return "the cockpit shader still lays the pack along each piece's own face"
	var rule: String = FileAccess.get_file_as_string(SkinObjectUV.SHADER_INCLUDE)
	for line: String in ["up = vec3(0.0, 0.0, -1.0);", "up = vec3(0.0, 1.0, 0.0);",
			"right = cross(up, face);", "return vec2(dot(p, right), -dot(p, up));"]:
		if not rule.contains(line):
			return "%s lacks \"%s\", which SkinObjectUV follows" % [SkinObjectUV.SHADER_INCLUDE, line]
	return ""


## One shared material per surface part, as before (PRF-4), and the glass
## never reads the pack (SKN-2).
func test_one_material_per_part_and_the_glass_takes_no_pack() -> String:
	var frame: CockpitFrame = CockpitFrame.new(FrameTests.spec_for(1))
	var problem: String = ""
	for part_name: String in CockpitFrame.PARTS:
		var node: MultiMeshInstance3D = frame.part(part_name)
		if node == null:
			continue
		if node.multimesh.mesh.surface_get_material(0) != null:
			problem = "%s's mesh carries a material of its own" % part_name
		elif part_name == "Glass":
			var glass: ShaderMaterial = node.material_override as ShaderMaterial
			if glass == null or glass.shader.code.contains("skin_"):
				problem = "the glass reads the skin pack"
		elif (node.material_override as ShaderMaterial).shader.resource_path != CockpitMaterials.SURFACE_SHADER:
			problem = "%s is not drawn by the one surface shader" % part_name
	frame.free()
	return problem


## The test pack fills the cockpit, and the preview's cockpit view shows it.
func test_the_preview_shows_the_test_image_in_the_cockpit() -> String:
	if not SkinTestImage.TARGETS.has(Skins.COCKPIT_TARGET):
		return "the test pack leaves the cockpit empty"
	var views: Dictionary = SkinPreviewViews.load_file(SkinPreviewViews.DEFAULT_FILE)
	if views.has("error"):
		return views["error"]
	for view: Dictionary in views["views"]:
		if (view["targets"] as Array).has(Skins.COCKPIT_TARGET):
			if int(view["cockpit_preset"]) < 1:
				return "the %s view seats no cockpit" % view["id"]
			return "" if SkinTestImage.shows_on(view) else "the test picture is not put on the cockpit"
	return "no preview view shows the cockpit"
