extends RefCounted

## The `robots` skin target (#1984, part 3a of #1945; SKN-1, SKN-2, SKN-3,
## CMB-3, PRF-4, PRF-6, ARC-3): one target dresses every robot type's hull,
## live; under `default` nothing changes; the type's lines, face, eye,
## thrusters and tells are drawn over any pack and never read from it; a broken,
## oversized or colour-giving pack is refused with the reason; a full pack fits
## the budget; the skin preview shows the target. Every test that applies a pack
## puts `default` back.

const ROOT: String = "user://skin_tests_robots"
const ROBOTS_DIR: String = "res://data/robots"
const PX: int = 16


func _types() -> Array[RobotDef]:
	var defs: Array[RobotDef] = []
	for file: String in DirAccess.get_files_at(ROBOTS_DIR):
		if file.ends_with(".json"):
			defs.append(RobotDef.parse_json(FileAccess.get_file_as_string(ROBOTS_DIR.path_join(file))))
	return defs


## A view drawing one robot of every type, awake, the first one just hit.
func _view() -> RobotView:
	var view: RobotView = RobotView.new()
	view.clock_s = 10.0
	_show(view)
	return view


func _show(view: RobotView) -> void:
	var robots: Array[RobotState] = []
	var x: float = 0.0
	for def: RobotDef in _types():
		var robot: RobotState = RobotState.new(def, Vector3(x, 0.0, 0.0), Basis.IDENTITY)
		robot.awake = true
		robot.velocity = Vector3(0.0, 0.0, -4.0)
		robots.append(robot)
		x += 5.0
	view.show_robots(robots, robots, 1.0)


## Writes pack `id` into `ROOT` with every `robots` slot filled by `colour`
## (or the test picture), and `extra` merged into the manifest.
func _write_pack(id: String, colour: Variant, extra: Dictionary = {}) -> String:
	var dir: String = ROOT.path_join(id)
	DirAccess.make_dir_recursive_absolute(dir)
	var picture: Image = SkinTestImage.image(PX * 4) if colour == null else Image.create_empty(PX, PX, false, Image.FORMAT_RGBA8)
	if colour != null:
		picture.fill(colour)
	var slots: Dictionary = {}
	for kind: String in SkinSlots.TEXTURE_KINDS:
		var file: String = "robots.%s.png" % kind
		picture.save_png(dir.path_join(file))
		slots["robots.%s" % kind] = {"file": file, "source": "test", "generator": "none", "licence": "CC0-1.0"}
	var manifest: Dictionary = {"id": id, "name": id, "slots": slots}
	manifest.merge(extra, true)
	var out: FileAccess = FileAccess.open(dir.path_join(SkinPack.MANIFEST), FileAccess.WRITE)
	out.store_string(JSON.stringify(manifest))
	out.close()
	return dir


func test_the_robots_slot_is_one_target_with_four_textures() -> String:
	var spec: Dictionary = Skins.slot_list()["targets"].get(Skins.ROBOTS_TARGET, {})
	if spec.get("material") != "robot" or not is_equal_approx(float(spec.get("tile_m", 0.0)), 0.5) \
			or int(spec.get("texture_px", 0)) != 512 or spec.get("textures") != SkinSlots.TEXTURE_KINDS:
		return "the robots target is %s" % spec
	var robot_targets: int = 0
	for target: String in Skins.slot_list()["targets"]:
		if Skins.slot_list()["targets"][target]["material"] == "robot":
			robot_targets += 1
	return "" if robot_targets == 1 else "%d robot targets; one is shared by every type" % robot_targets


## Under `default` every type's body reads no texture, and each robot still
## draws one material per role: nothing new per instance (PRF-4).
func test_under_default_robots_read_no_skin_and_gain_no_material() -> String:
	Skins.apply(Skins.DEFAULT_ID)
	var view: RobotView = _view()
	var problem: String = ""
	for index: int in view.node_count():
		var body: ShaderMaterial = view.body_material(index)
		for kind: String in SkinSlots.TEXTURE_KINDS:
			if problem == "" and (body.get_shader_parameter("skin_use_%s" % kind) == true \
					or body.get_shader_parameter("skin_%s" % kind) != null):
				problem = "robot %d reads skin_%s under default" % [index, kind]
		var node: MeshInstance3D = view.node(index)
		var roles: Array[String] = view.surface_roles(index)
		var seen: Dictionary = {}
		for surface: int in node.mesh.get_surface_count():
			seen[node.get_surface_override_material(surface)] = true
		if problem == "" and (node.mesh.get_surface_count() != roles.size() or seen.size() != roles.size()):
			problem = "robot %d draws %d surfaces with %d materials for roles %s" % [index,
					node.mesh.get_surface_count(), seen.size(), roles]
	view.free()
	return problem


## A pack applied after the robots are built dresses every type's body with
## the pack's textures and the slot's tile; `default` takes them off again.
func test_a_pack_dresses_every_type_live_and_default_takes_it_off() -> String:
	Skins.apply(Skins.DEFAULT_ID)
	var view: RobotView = _view()
	_write_pack("grey", Color(0.4, 0.4, 0.4))
	var reason: String = Skins.apply("grey", ROOT)
	var problem: String = reason
	for index: int in view.node_count():
		var body: ShaderMaterial = view.body_material(index)
		for kind: String in SkinSlots.TEXTURE_KINDS:
			if problem == "" and (body.get_shader_parameter("skin_use_%s" % kind) != true \
					or body.get_shader_parameter("skin_%s" % kind) != Skins.texture("robots.%s" % kind)):
				problem = "robot %d does not read the pack's robots.%s" % [index, kind]
		if problem == "" and not is_equal_approx(float(body.get_shader_parameter("skin_tile")), 0.5):
			problem = "robot %d: skin_tile %s, the slot's is 0.5" % [index, body.get_shader_parameter("skin_tile")]
	Skins.apply(Skins.DEFAULT_ID)
	for index: int in view.node_count():
		if problem == "" and view.body_material(index).get_shader_parameter("skin_use_albedo") == true:
			problem = "robot %d still reads the pack under default" % index
	view.free()
	return problem


## Everything but the skin: each body uniform not named skin_*, and the eye's
## and thrusters' materials.
func _tells(view: RobotView) -> Dictionary:
	var shown: Dictionary = {}
	for index: int in view.node_count():
		var body: ShaderMaterial = view.body_material(index)
		for uniform: Dictionary in body.shader.get_shader_uniform_list():
			var name: String = uniform["name"]
			if not name.begins_with("skin_"):
				shown["%d.%s" % [index, name]] = body.get_shader_parameter(name)
		var eye: StandardMaterial3D = view.node(index).get_surface_override_material(
				view.surface_roles(index).find(RobotPartsMesh.EYE)) as StandardMaterial3D
		if eye != null:
			shown["%d.eye" % index] = [eye.emission, eye.albedo_color, eye.emission_energy_multiplier]
		var thruster: StandardMaterial3D = view.thruster_material(index)
		shown["%d.thruster" % index] = [thruster.emission, thruster.albedo_color, thruster.emission_energy_multiplier]
	return shown


## SKN-2, CMB-3: under a pack that is all black, all white or the test
## picture, every type's accent, face, lights, flash, dim and glow are what
## they are under `default`.
func test_tells_and_lights_are_the_same_under_any_pack() -> String:
	Skins.apply(Skins.DEFAULT_ID)
	var view: RobotView = _view()
	var before: Dictionary = _tells(view)
	var problem: String = ""
	var packs: Dictionary = {"black": Color.BLACK, "white": Color.WHITE, "picture": null}
	for id: String in packs:
		_write_pack(id, packs[id])
		var reason: String = Skins.apply(id, ROOT)
		_show(view)
		var after: Dictionary = _tells(view)
		if problem == "" and reason != "":
			problem = reason
		for key: String in before:
			if problem == "" and str(after.get(key)) != str(before[key]):
				problem = "under %s, %s is %s, under default %s" % [id, key, after.get(key), before[key]]
	Skins.apply(Skins.DEFAULT_ID)
	view.free()
	return problem


## The shader draws the type's lines and face over the pack's metal, takes its
## glow from the type alone, and a body without a lit finish ignores the pack.
func test_the_shader_draws_the_tells_over_the_pack() -> String:
	var text: String = FileAccess.get_file_as_string("res://view/robot_skin.gdshader")
	var lit: String = text.substr(text.find("void lit_fragment"), text.find("void fragment()") - text.find("void lit_fragment"))
	var hull: int = lit.find("vec3 hull = skin_use_albedo")
	for line: String in ["metal = mix(metal, accent_color, lines);", "metal = mix(metal, face_color, face);"]:
		if hull < 0 or lit.find(line) < hull:
			return "\"%s\" is not drawn after the pack's hull" % line
	var tells: String = "vec3 tells = mix(base_color * lines * (1.0 - face) * brightness, flash_color, flash) * energy;"
	if not lit.contains(tells):
		return "the tells' glow is not the type's alone: \"%s\" is missing" % tells
	if not lit.contains("* (1.0 - lines) * (1.0 - face) * brightness * (1.0 - flash);"):
		return "the pack's glow is not kept off the lines and face"
	var plain: String = text.substr(text.find("} else {", text.find("void fragment()")))
	return "the unlit body reads the pack" if plain.contains("skin_") else ""


func test_a_pack_giving_robots_colours_is_refused() -> String:
	_write_pack("painted", Color.GRAY, {"values": {"robots": {"albedo": [1.0, 0.0, 0.0]}}})
	var pack: Dictionary = Skins.check("painted", ROOT)
	if not String(pack.get("error", "")).contains("values for \"robots\" must be {}"):
		return "the pack was not refused for its robot colours: %s" % pack.get("error", "taken")
	if pack.get("check") != SkinPack.CHECK_SURFACES:
		return "the refusal is not the surfaces check: %s" % pack.get("check")
	_write_pack("unpainted", Color.GRAY, {"values": {"robots": {}}})
	var taken: Dictionary = Skins.check("unpainted", ROOT)
	return "an empty robots value was refused: %s" % taken["error"] if taken.has("error") else ""


## SKN-3: a broken image, an image over the size limit and a pack over the
## budget are refused, each naming the robots slot or the budget.
func test_a_broken_or_oversized_robots_texture_is_refused() -> String:
	var dir: String = _write_pack("broken", Color.GRAY)
	var file: FileAccess = FileAccess.open(dir.path_join("robots.normal.png"), FileAccess.WRITE)
	file.store_string("not a png")
	file.close()
	var reason: String = String(Skins.check("broken", ROOT).get("error", ""))
	if not reason.contains("slot \"robots.normal\": file \"robots.normal.png\" is not a readable PNG"):
		return "a broken robots image: \"%s\"" % reason
	_write_pack("big", Color.GRAY)
	var list: Dictionary = Skins.slot_list().duplicate(true)
	list["max_texture_px"] = PX / 2
	reason = String(SkinPack.load_dir(ROOT.path_join("big"), list).get("error", ""))
	if not reason.contains("slot \"robots.albedo\": \"robots.albedo.png\" is %dx%d, must be square" % [PX, PX]):
		return "an oversized robots image: \"%s\"" % reason
	list = Skins.slot_list().duplicate(true)
	list["max_pack_bytes"] = SkinPack.texture_bytes(PX) * 3
	var refused: Dictionary = SkinPack.load_dir(ROOT.path_join("big"), list)
	if refused.get("check") != SkinPack.CHECK_BUDGET or not String(refused["error"]).contains("over the budget"):
		return "four robots images over a three-image budget: %s" % refused.get("error", "taken")
	return ""


## PRF-6: a pack filling every slot at the sizes the pack script makes loads
## within `max_pack_bytes`, robots included.
func test_a_full_pack_at_the_scripts_sizes_fits_the_budget() -> String:
	var list: Dictionary = Skins.slot_list()
	var dir: String = ROOT.path_join("full")
	DirAccess.make_dir_recursive_absolute(dir)
	var slots: Dictionary = {}
	var pictures: Dictionary = {}
	for slot: String in list["slots"]:
		var px: int = int(list["targets"][slot.get_slice(".", 0)]["texture_px"])
		if not pictures.has(px):
			var picture: Image = Image.create_empty(px, px, false, Image.FORMAT_RGBA8)
			picture.fill(Color(0.5, 0.5, 0.5))
			pictures[px] = picture
		(pictures[px] as Image).save_png(dir.path_join("%s.png" % slot))
		slots[slot] = {"file": "%s.png" % slot, "source": "test", "generator": "none", "licence": "CC0-1.0"}
	var out: FileAccess = FileAccess.open(dir.path_join(SkinPack.MANIFEST), FileAccess.WRITE)
	out.store_string(JSON.stringify({"id": "full", "name": "Full", "slots": slots}))
	out.close()
	var pack: Dictionary = SkinPack.load_dir(dir, list)
	if pack.has("error"):
		return "a full pack was refused: %s" % pack["error"]
	if (pack["images"] as Dictionary).size() != (list["slots"] as Array).size():
		return "the full pack filled %d of %d slots" % [(pack["images"] as Dictionary).size(), (list["slots"] as Array).size()]
	return "" if int(pack["bytes"]) <= int(list["max_pack_bytes"]) \
			else "a full pack needs %d bytes, over %d" % [pack["bytes"], list["max_pack_bytes"]]


## The preview has a mine view of the robots target under both lightings with
## every type in it and a drone's sides and back; the test picture reaches it.
func test_the_preview_has_a_robots_view_with_every_type() -> String:
	var views: Dictionary = SkinPreviewViews.load_file()
	if views.has("error"):
		return views["error"]
	for view: Dictionary in views["views"]:
		if not view["targets"].has(Skins.ROBOTS_TARGET):
			continue
		if view["place"] != SkinPreviewViews.PLACE_MINE or view["lightings"] != SkinPreviewViews.LIGHTINGS:
			return "the robots view is %s under %s" % [view["place"], view["lightings"]]
		if not SkinTestImage.shows_on(view):
			return "the test picture does not show on the robots view"
		var ids: Dictionary = {}
		var turns: Dictionary = {}
		for prop: Dictionary in view["props"]:
			ids[prop["id"]] = true
			turns[prop["turn_deg"]] = true
		for def: RobotDef in _types():
			if not ids.has(def.id):
				return "the robots view has no %s" % def.id
		return "" if turns.has(90.0) and turns.has(180.0) and turns.has(-90.0) \
				else "the robots view turns no robot to show both sides and its back: %s" % [turns.keys()]
	return "no preview view shows the robots target"


## Robots and, since #1986, pickups (and components, #1987) turn; a hazard does not.
func test_turn_deg_is_for_robots_and_pickups_only() -> String:
	var bad: Variant = SkinPreviewProps.parse([{"kind": "hazard", "id": "fire", "position": [0, 0, 0], "turn_deg": 90}])
	return "" if bad is String and String(bad).contains("\"turn_deg\" is only for a robot, a pickup or a component") else "a turned hazard was taken: %s" % [bad]


## `--test-image` puts the test picture on the robots in the preview's robots
## view, under both lightings.
func test_the_preview_shows_the_test_image_on_the_robots() -> String:
	var preview: SkinPreview = (load("res://view/skin_preview.tscn") as PackedScene).instantiate() as SkinPreview
	var problem: String = preview.open(PackedStringArray([SkinPreview.TEST_IMAGE_ARG]))
	var shown: int = 0
	for index: int in preview.views().size():
		if problem == "" and preview.views()[index]["targets"].has(Skins.ROBOTS_TARGET):
			for lighting: String in SkinPreviewViews.LIGHTINGS:
				problem = preview.show_view(index, lighting) if problem == "" else problem
			var robots: Array[Node] = preview.find_children("*", "RobotView", true, false)
			var body: ShaderMaterial = (robots.back() as RobotView).body_material(0) if not robots.is_empty() else null
			if problem == "" and (body == null or body.get_shader_parameter("skin_albedo") != Skins.texture("robots.albedo")):
				problem = "the robots in the preview do not wear the test picture"
			shown += 1
	preview.free()
	Skins.apply(Skins.DEFAULT_ID)
	return problem if problem != "" or shown > 0 else "the preview shows no robots view"
