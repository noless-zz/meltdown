extends RefCounted

## The `exit` skin target (#1989, part 3f of #1945; SKN-1, SKN-2, SKN-3,
## proposed SKN-6, RUN-3, PRF-4, ARC-3): one target dresses the exit iris's
## blades and lays a brightness pattern round the exit sign's ring, live;
## under `default` nothing changes and no material is added; the ring keeps
## the escape cue's colour and its text never reads the pack; the iris's open
## and shut turns are the same under any pack; the picture lies round the ring
## with its top up at the ring's top seen from inside the mine, and by
## `SkinObjectUV` on each blade. The pack checks are `test_skin_exit_pack.gd`
## and the preview's view `test_skin_exit_preview.gd`. Every test that
## applies a pack puts `default` back.

const ObjectUVTest := preload("res://tests/test_skin_object_uv.gd")
const ROOT: String = "user://skin_tests_exit"
const RING_SHADER: String = "res://view/skin_exit_ring.gdshader"
const PX: int = 16
## A ring with a tube fat enough to carry the whole test picture over its
## face, so the picture can be read where the rule lays it.
const FAT_RADIUS: float = 2.0
const FAT_TUBE: float = 0.5


## Writes pack `id` into `ROOT` with every `exit` slot filled by `colour` (or
## the test picture), and `extra` merged into the manifest.
func _write_pack(id: String, colour: Variant, extra: Dictionary = {}) -> String:
	var dir: String = ROOT.path_join(id)
	DirAccess.make_dir_recursive_absolute(dir)
	var picture: Image = SkinTestImage.image(PX * 4) if colour == null else Image.create_empty(PX, PX, false, Image.FORMAT_RGBA8)
	if colour != null:
		picture.fill(colour)
	var slots: Dictionary = {}
	for kind: String in SkinSlots.TEXTURE_KINDS:
		var file: String = "exit.%s.png" % kind
		picture.save_png(dir.path_join(file))
		slots["exit.%s" % kind] = {"file": file, "source": "test", "generator": "none", "licence": "CC0-1.0"}
	var manifest: Dictionary = {"id": id, "name": id, "slots": slots}
	manifest.merge(extra, true)
	var out: FileAccess = FileAccess.open(dir.path_join(SkinPack.MANIFEST), FileAccess.WRITE)
	out.store_string(JSON.stringify(manifest))
	out.close()
	return dir


## The exit as the game draws it: the sign with its iris standing in it.
func _exit() -> ExitMarker:
	var marker: ExitMarker = ExitMarker.new()
	marker.add_child(ExitIris.new())
	return marker


func _iris(marker: ExitMarker) -> ExitIris:
	return marker.get_child(marker.get_child_count() - 1) as ExitIris


## The two materials the pack dresses: the blades' and the ring's.
func _dressed(marker: ExitMarker) -> Array[ShaderMaterial]:
	return [(_iris(marker).blades.multimesh.mesh as BoxMesh).material as ShaderMaterial,
			marker.ring.material_override as ShaderMaterial]


func test_the_exit_slot_is_one_target_with_four_textures() -> String:
	var spec: Dictionary = Skins.slot_list()["targets"].get(Skins.EXIT_TARGET, {})
	if spec.get("material") != "exit" or not is_equal_approx(float(spec.get("tile_m", 0.0)), 0.5) \
			or int(spec.get("texture_px", 0)) != 256 or spec.get("textures") != SkinSlots.TEXTURE_KINDS:
		return "the exit target is %s" % spec
	return "" if SkinSlots.TEXTURES_ONLY.has("exit") else "the exit target may take colour values"


## Under `default` neither material reads a texture, each holds the look's
## values, every blade draws with the one material, and the ring is the cue's
## unshaded colour sized to the drawn torus (PRF-4).
func test_under_default_the_exit_reads_no_skin_and_gains_no_material() -> String:
	Skins.apply(Skins.DEFAULT_ID)
	var marker: ExitMarker = _exit()
	var look: Dictionary = ExitIrisLook.shared()
	var cue: Dictionary = EscapeCueLook.shared()
	var blades: ShaderMaterial = _dressed(marker)[0]
	var ring: ShaderMaterial = _dressed(marker)[1]
	var problem: String = ""
	var meshes: Array[Node] = _iris(marker).find_children("*", "GeometryInstance3D", true, false)
	if meshes.size() != 1 or _iris(marker).blades.material_override != null:
		problem = "the iris draws %d meshes, or its blades take a second material" % meshes.size()
	var body: Dictionary = WeaponSkin.values_of(blades)
	if problem == "" and (blades.shader != WeaponSkin.SHADER or body["albedo"] != look["blade_color"] \
			or not is_equal_approx(float(body["metallic"]), float(look["metallic"])) \
			or not is_equal_approx(float(body["roughness"]), float(look["roughness"]))):
		problem = "the blades draw %s, not the look's metal" % body
	if problem == "" and (ExitSkin.ring_color(ring) != cue["exit_color"] \
			or not ring.shader.code.contains("render_mode unshaded;")):
		problem = "the ring is not the cue's unshaded colour"
	var torus: TorusMesh = marker.ring.mesh as TorusMesh
	if problem == "" and (not is_equal_approx(float(ring.get_shader_parameter("ring_radius")),
			(torus.inner_radius + torus.outer_radius) / 2.0) or not is_equal_approx(
			float(ring.get_shader_parameter("tube_radius")), (torus.outer_radius - torus.inner_radius) / 2.0)):
		problem = "the ring's shader is not sized to the drawn torus"
	for material: ShaderMaterial in _dressed(marker):
		for kind: String in SkinSlots.TEXTURE_KINDS:
			if problem == "" and (material.get_shader_parameter("skin_use_%s" % kind) == true \
					or material.get_shader_parameter("skin_%s" % kind) != null):
				problem = "the exit reads skin_%s under default" % kind
	marker.free()
	return problem


## A pack applied after the exit is drawn dresses it with the pack's textures
## and the slot's tile; `default` takes them off again.
func test_a_pack_dresses_the_exit_live_and_default_takes_it_off() -> String:
	Skins.apply(Skins.DEFAULT_ID)
	var marker: ExitMarker = _exit()
	_write_pack("grey", Color(0.4, 0.4, 0.4))
	var problem: String = Skins.apply("grey", ROOT)
	for material: ShaderMaterial in _dressed(marker):
		for kind: String in SkinSlots.TEXTURE_KINDS:
			if problem == "" and (material.get_shader_parameter("skin_use_%s" % kind) != true \
					or material.get_shader_parameter("skin_%s" % kind) != Skins.texture("exit.%s" % kind)):
				problem = "the exit does not read the pack's exit.%s" % kind
		if problem == "" and not is_equal_approx(float(material.get_shader_parameter("skin_tile")), 0.5):
			problem = "skin_tile %s, the slot's is 0.5" % material.get_shader_parameter("skin_tile")
	Skins.apply(Skins.DEFAULT_ID)
	for material: ShaderMaterial in _dressed(marker):
		if problem == "" and material.get_shader_parameter("skin_use_albedo") == true:
			problem = "the exit still reads the pack under default"
	marker.free()
	return problem


## Everything the pack may not touch: the ring's colour and floor, the sign's
## text, and where the blades stand shut, half open and open.
func _tells(marker: ExitMarker) -> Dictionary:
	var iris: ExitIris = _iris(marker)
	var ring: ShaderMaterial = _dressed(marker)[1]
	var shown: Dictionary = {"ring": [ExitSkin.ring_color(ring), ring.get_shader_parameter("skin_floor")],
			"text": [marker.text.text, marker.text.modulate, marker.text.shaded]}
	for openness: float in [0.0, 0.5, 1.0]:
		iris.show_openness(openness)
		var turns: Array[Transform3D] = []
		for index: int in iris.blades.multimesh.instance_count:
			turns.append(iris.blades.multimesh.get_instance_transform(index))
		shown["blades %.1f" % openness] = [turns, iris.aperture_m(iris.blade_angle_deg)]
	return shown


## SKN-2, RUN-3: under a pack that is all black, all white or the test
## picture, the ring keeps the cue's colour and its floor, the text its look,
## and the iris the same blade turns and clear opening shut and open.
func test_the_cue_and_the_open_and_shut_looks_are_the_same_under_any_pack() -> String:
	Skins.apply(Skins.DEFAULT_ID)
	var marker: ExitMarker = _exit()
	var before: Dictionary = _tells(marker)
	var problem: String = ""
	if (before["blades 0.0"][1] as float) > 0.0 or (before["blades 1.0"][1] as float) < _iris(marker).radius - 0.01:
		problem = "under default the iris is not shut at 0 and clear at 1: %s" % [before]
	var packs: Dictionary = {"black": Color.BLACK, "white": Color.WHITE, "picture": null}
	for id: String in packs:
		_write_pack(id, packs[id])
		var reason: String = Skins.apply(id, ROOT)
		problem = reason if problem == "" else problem
		var after: Dictionary = _tells(marker)
		for key: String in before:
			if problem == "" and str(after.get(key)) != str(before[key]):
				problem = "under %s, %s is %s, under default %s" % [id, key, after.get(key), before[key]]
	Skins.apply(Skins.DEFAULT_ID)
	marker.free()
	return problem


## The ring's colour is the cue's and only its brightness follows the pack:
## `RING_FLOOR` at black, full at white, the hue kept; no other image reaches it.
func test_the_ring_shader_keeps_the_cue_colour_over_the_pack() -> String:
	var shader: String = FileAccess.get_file_as_string(RING_SHADER)
	for line: String in ["render_mode unshaded;", "float luma = dot(seen, vec3(0.2126, 0.7152, 0.0722));",
			"brightness = mix(skin_floor, 1.0, clamp(luma, 0.0, 1.0));", "ALBEDO = exit_color * brightness;",
			"float turn = atan(dot(p, RING_RIGHT), dot(p, RING_TOP));",
			"float over = atan(dot(off, -outward), dot(off, RING_FRONT));",
			"float repeats = max(1.0, round(TAU * ring_radius / skin_tile));",
			"vec2 skin_uv = vec2(turn / TAU * repeats, over * tube_radius / skin_tile);",
			"const vec3 RING_FRONT = vec3(0.0, -1.0, 0.0);", "const vec3 RING_TOP = vec3(0.0, 0.0, -1.0);",
			"const vec3 RING_RIGHT = vec3(-1.0, 0.0, 0.0);"]:
		if not shader.contains(line):
			return "the ring shader lacks \"%s\"" % line
	for banned: String in ["exit_color *=", "exit_color =", "EMISSION", "texture(skin_emission", "texture(skin_normal",
			"texture(skin_roughness", "ALBEDO = seen", "ALBEDO = texture"]:
		if shader.contains(banned):
			return "the ring shader uses \"%s\"; a pack may not change the cue's colour" % banned
	if ExitSkin.RING_FLOOR < RingSkin.FLOOR:
		return "a pack may dim the exit ring to %s, below the salvage ring's %s" % [ExitSkin.RING_FLOOR, RingSkin.FLOOR]
	if not is_equal_approx(ExitSkin.ring_brightness(Color.BLACK), ExitSkin.RING_FLOOR) \
			or not is_equal_approx(ExitSkin.ring_brightness(Color.WHITE), 1.0):
		return "black draws %s and white %s" % [ExitSkin.ring_brightness(Color.BLACK), ExitSkin.ring_brightness(Color.WHITE)]
	if FileAccess.get_file_as_string("res://view/exit_marker.gd").contains("text.material"):
		return "the sign's text takes a material a pack could reach"
	return ""


## The rule's mesh-space axes are the sign's: the ring's front faces the mine
## (the sign's -Z, the side the ship starts on, facing away from the wall),
## its top is the sign's up and its right is the right of a viewer in the mine.
func test_the_ring_rule_faces_the_mine_side_of_the_sign() -> String:
	var marker: ExitMarker = ExitMarker.new()
	var turn: Basis = marker.ring.basis
	var viewer: Basis = Basis.looking_at(Vector3.BACK, Vector3.UP)
	var problem: String = ""
	if not (turn * ExitSkin.RING_FRONT).is_equal_approx(Vector3.FORWARD):
		problem = "the rule's front is the sign's %s, not its mine side" % (turn * ExitSkin.RING_FRONT)
	elif not (turn * ExitSkin.RING_TOP).is_equal_approx(Vector3.UP):
		problem = "the rule's top is the sign's %s" % (turn * ExitSkin.RING_TOP)
	elif not (turn * ExitSkin.RING_RIGHT).is_equal_approx(viewer.x):
		problem = "the rule's right is the sign's %s, the viewer's %s" % [turn * ExitSkin.RING_RIGHT, viewer.x]
	marker.free()
	return problem


## The point on a ring's surface `along` metres round its centre line from the
## top to the viewer's right, and `down` metres over its tube from the face
## towards the inner edge, in the ring mesh's own space.
func _on_ring(along: float, down: float, radius: float, tube: float) -> Vector3:
	var turn: float = along / radius
	var outward: Vector3 = ExitSkin.RING_TOP * cos(turn) + ExitSkin.RING_RIGHT * sin(turn)
	var over: float = down / tube
	return outward * radius + (ExitSkin.RING_FRONT * cos(over) - outward * sin(over)) * tube


## The test picture laid round a ring by `ExitSkin.ring_uv`, read by a viewer
## in the mine looking at the ring's top: walking to their right along the
## ring and down over its face, they meet the arrow on the left pointing up and
## the F on the right, unmirrored. At the ring's bottom the picture stands on
## its head, and round the ring it meets itself without a seam.
func test_the_test_picture_stands_upright_at_the_top_of_the_ring() -> String:
	var tile: float = float(Skins.slot_list()["targets"][Skins.EXIT_TARGET]["tile_m"])
	var picture: Image = SkinTestImage.image()
	var px: float = float(picture.get_width())
	var checks: Dictionary = {
		Vector2i(128, 70): SkinTestImage.ARROW, Vector2i(60, 70): SkinTestImage.GROUND,
		Vector2i(60, 190): SkinTestImage.ARROW, Vector2i(128, 420): SkinTestImage.ARROW,
		Vector2i(440, 100): SkinTestImage.LETTER, Vector2i(440, 420): SkinTestImage.GROUND,
		Vector2i(320, 420): SkinTestImage.LETTER, Vector2i(256, 256): SkinTestImage.GROUND,
	}
	var origin: Vector2 = ExitSkin.ring_uv(_on_ring(0.0, 0.0, FAT_RADIUS, FAT_TUBE), FAT_RADIUS, FAT_TUBE, tile)
	for seen: Vector2i in checks:
		var point: Vector3 = _on_ring(seen.x / px * tile, seen.y / px * tile, FAT_RADIUS, FAT_TUBE)
		var on: Vector2 = (ExitSkin.ring_uv(point, FAT_RADIUS, FAT_TUBE, tile) - origin) * px
		var colour: Color = picture.get_pixel(posmod(roundi(on.x), int(px)), posmod(roundi(on.y), int(px)))
		var wanted: Color = checks[seen]
		if absf(colour.r - wanted.r) + absf(colour.g - wanted.g) + absf(colour.b - wanted.b) > 0.02:
			return "at the ring's top the viewer sees %s at %s of the picture, expected %s" % [colour, seen, wanted]
	# The real ring: a step right grows u alone, a step towards the outer edge
	# (up, at the top) shrinks v alone.
	var marker: ExitMarker = ExitMarker.new()
	var torus: TorusMesh = marker.ring.mesh as TorusMesh
	var radius: float = (torus.inner_radius + torus.outer_radius) / 2.0
	var tube: float = (torus.outer_radius - torus.inner_radius) / 2.0
	marker.free()
	var here: Vector2 = ExitSkin.ring_uv(_on_ring(0.0, 0.0, radius, tube), radius, tube, tile)
	var right: Vector2 = ExitSkin.ring_uv(_on_ring(0.02, 0.0, radius, tube), radius, tube, tile)
	var up: Vector2 = ExitSkin.ring_uv(_on_ring(0.0, -0.02, radius, tube), radius, tube, tile)
	if not (right.x > here.x and is_equal_approx(right.y, here.y) and up.y < here.y and is_equal_approx(up.x, here.x)):
		return "on the drawn ring, right moves (u, v) %s to %s and up to %s" % [here, right, up]
	var bottom: float = PI * radius
	var left_of: Vector2 = ExitSkin.ring_uv(_on_ring(bottom - 0.01, 0.0, radius, tube), radius, tube, tile)
	var right_of: Vector2 = ExitSkin.ring_uv(_on_ring(-bottom + 0.01, 0.0, radius, tube), radius, tube, tile)
	# The two points are 2 cm apart round the ring; past that, whole repeats.
	var gap: float = right_of.x - left_of.x
	if absf(gap - roundf(gap)) > 0.03 / tile:
		return "round the ring the picture jumps by %.3f repeats at the bottom" % gap
	var below: Vector2 = ExitSkin.ring_uv(_on_ring(bottom, 0.01, radius, tube), radius, tube, tile)
	var under: Vector2 = ExitSkin.ring_uv(_on_ring(bottom, 0.0, radius, tube), radius, tube, tile)
	if not below.y > under.y:
		return "at the ring's bottom a step to its inner edge (up) does not run down the picture"
	return ""


## On a blade's broad faces, seen from the mine side or from behind, the test
## picture reads as drawn by `SkinObjectUV` in the blade's own space, at the
## slot's size: a blade is drawn unscaled, so its box is in metres.
func test_the_test_picture_reads_right_on_a_blade() -> String:
	var iris: ExitIris = ExitIris.new()
	var checker: ObjectUVTest = ObjectUVTest.new()
	var tile: float = float(Skins.slot_list()["targets"][Skins.EXIT_TARGET]["tile_m"])
	var picture: Image = SkinTestImage.image()
	var problem: String = ""
	var box: BoxMesh = iris.blades.multimesh.mesh as BoxMesh
	for index: int in iris.blades.multimesh.instance_count:
		var placed: Basis = iris.blades.multimesh.get_instance_transform(index).basis
		if problem == "" and not placed.get_scale().is_equal_approx(Vector3.ONE):
			problem = "blade %d is drawn scaled %s" % [index, placed.get_scale()]
	for facing: Vector3 in [Vector3.FORWARD, Vector3.BACK]:
		var at: Vector3 = facing * box.size.z / 2.0
		if problem == "":
			problem = checker._seen_reads_right(picture, at, facing, checker._viewer(facing), tile,
					"blade face %s" % facing)
	iris.free()
	return problem
