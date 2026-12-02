extends RefCounted

## Material values a skin pack gives the cockpit, the own ship's hull and the
## home base walls and floor (SKN-1, SKN-3, ARC-3, #1648, `SkinValues`): each
## key overrides the surface's own value from its data file, live, and
## `apply("default")` puts the file's value back. The test pack `tint` gives
## values only, no texture; its floor gives roughness alone. Every test that
## applies a pack puts `default` back.

const FIXTURES: String = "res://tests/fixtures/skins"
const FrameTests := preload("res://tests/test_cockpit_frame.gd")
const SURFACE_PARTS: Array[String] = ["Solid", "Ledge", "Pillars", "Rim", "Dash", "Knobs"]
const NEW_TARGETS: Array[String] = [Skins.COCKPIT_TARGET, Skins.SHIP_TARGET, Skins.BASE_WALLS_TARGET,
		Skins.BASE_FLOOR_TARGET]


func _tint(target: String) -> Dictionary:
	var json: Variant = JSON.parse_string(FileAccess.get_file_as_string(FIXTURES.path_join("tint/skin.json")))
	return SkinValues.check(json["values"][target], target)


## "" when the shader parameters `params` of `material` hold `expected` ({key: value}).
func _holds(material: ShaderMaterial, params: Dictionary, expected: Dictionary, label: String) -> String:
	for key: String in expected:
		var got: Variant = material.get_shader_parameter(params[key])
		var same: bool = (got as Color).is_equal_approx(expected[key]) if expected[key] is Color \
				else is_equal_approx(float(got), float(expected[key]))
		if not same:
			return "%s: %s is %s, expected %s" % [label, params[key], got, expected[key]]
	return ""


## `default` pins every new target's values as no override at all, so each
## surface keeps its own file's values (checked per surface in `test_skin_surfaces.gd`).
func test_default_overrides_nothing_on_the_new_targets() -> String:
	Skins.apply(Skins.DEFAULT_ID)
	for target: String in NEW_TARGETS:
		if not Skins.surface_values(target).is_empty():
			return "default overrides %s: %s" % [target, Skins.surface_values(target)]
	var json: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/skins/default/skin.json"))
	for target: String in NEW_TARGETS:
		if not (json["values"] as Dictionary).has(target) or not (json["values"][target] as Dictionary).is_empty():
			return "default/skin.json must pin %s as {}" % target
	return ""


func test_cockpit_takes_the_packs_values_live_and_gives_them_back() -> String:
	Skins.apply(Skins.DEFAULT_ID)
	var spec: CockpitSpec = FrameTests.spec_for(1)
	var frame: CockpitFrame = CockpitFrame.new(spec)
	var params: Dictionary = SkinValues.SHADER_PARAMS["cockpit"]
	var problem: String = Skins.apply("tint", FIXTURES)
	var parts: Array[String] = SURFACE_PARTS.filter(func(part_name: String) -> bool: return frame.part(part_name) != null)
	for part_name: String in parts:
		if problem == "":
			problem = _holds(frame.part(part_name).material_override, params, _tint(Skins.COCKPIT_TARGET),
					"cockpit %s under tint" % part_name)
	Skins.apply(Skins.DEFAULT_ID)
	for part_name: String in parts:
		var own: Dictionary = {"albedo": spec.interior_color if part_name == "Solid" else spec.structure_color,
				"roughness": spec.finish.value(part_name, "roughness"), "metallic": spec.finish.value(part_name, "metallic")}
		if problem == "":
			problem = _holds(frame.part(part_name).material_override, params, own, "cockpit %s after default" % part_name)
	frame.free()
	return problem


func test_ship_hull_takes_the_packs_values_live_and_gives_them_back() -> String:
	Skins.apply(Skins.DEFAULT_ID)
	var ship: ShipModel = HubRoomShip.build({"position": Vector3(2.0, -1.0, -3.0), "facing_deg": 35.0, "scale": 1.0}, 1)
	var hull: StandardMaterial3D = ship.hull_material()
	var tint: Dictionary = _tint(Skins.SHIP_TARGET)
	var problem: String = Skins.apply("tint", FIXTURES)
	var tinted: Color = tint["albedo"]
	if problem == "" and not (hull.albedo_color.is_equal_approx(Color(tinted.r, tinted.g, tinted.b, hull.albedo_color.a))
			and is_equal_approx(hull.roughness, tint["roughness"]) and is_equal_approx(hull.metallic, tint["metallic"])):
		problem = "hull under tint is %s / %s / %s, the pack gives %s" % [hull.albedo_color, hull.roughness, hull.metallic, tint]
	if problem == "" and (hull.albedo_texture != null or hull.uv1_triplanar):
		problem = "a values-only pack put a texture on the hull"
	Skins.apply(Skins.DEFAULT_ID)
	var shipped: Dictionary = ShipLook.load_file().look["materials"][ShipModel.HULL]
	if problem == "" and not (hull.albedo_color == shipped["albedo"] and is_equal_approx(hull.roughness, shipped["roughness"])
			and is_equal_approx(hull.metallic, shipped["metallic"])):
		problem = "hull after default is %s / %s / %s, ship_look.json has %s" % [hull.albedo_color, hull.roughness,
				hull.metallic, shipped]
	ship.free()
	return problem


## The walls take all three values; the floor takes only its roughness and
## keeps its own colour and metallic.
func test_base_walls_and_floor_take_the_packs_values_live_and_give_them_back() -> String:
	Skins.apply(Skins.DEFAULT_ID)
	var spec: HubRoomSpec = HubRoomSpec.load_shipped()
	var room: HubRoom = HubRoom.new(spec)
	var params: Dictionary = SkinValues.SHADER_PARAMS["base_room"]
	var walls: ShaderMaterial = (room.get_node("WallLeft") as MeshInstance3D).material_override
	var floor_look: ShaderMaterial = (room.get_node("Floor") as MeshInstance3D).material_override
	var own_walls: Dictionary = spec.materials[spec.surfaces["walls"]]
	var own_floor: Dictionary = spec.materials[spec.surfaces["floor"]]
	var problem: String = Skins.apply("tint", FIXTURES)
	if problem == "":
		problem = _holds(walls, params, _tint(Skins.BASE_WALLS_TARGET), "walls under tint")
	if problem == "":
		problem = _holds(floor_look, params, {"albedo": own_floor["color"], "roughness": 0.15,
				"metallic": own_floor["metallic"]}, "floor under tint")
	Skins.apply(Skins.DEFAULT_ID)
	for pair: Array in [[walls, own_walls, "walls"], [floor_look, own_floor, "floor"]]:
		var own: Dictionary = pair[1]
		if problem == "":
			problem = _holds(pair[0], params, {"albedo": own["color"], "roughness": own["roughness"],
					"metallic": own["metallic"]}, "%s after default" % pair[2])
	room.free()
	return problem


## A plain floor material takes the values and gives them back, its own normal
## map and roughness channel included (the Reviewer's note on #1714).
func test_a_plain_surface_takes_values_and_gives_back_all_its_own() -> String:
	var plain: StandardMaterial3D = StandardMaterial3D.new()
	plain.albedo_color = Color(0.3, 0.3, 0.3, 0.9)
	plain.metallic = 0.2
	plain.roughness = 0.6
	var own_normal: ImageTexture = ImageTexture.create_from_image(Image.create(4, 4, false, Image.FORMAT_RGBA8))
	plain.normal_enabled = true
	plain.normal_texture = own_normal
	plain.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	Skins.dress(plain, Skins.BASE_WALLS_TARGET)
	var problem: String = Skins.apply("tint", FIXTURES)
	if problem == "" and not (plain.albedo_color.is_equal_approx(Color(0.2, 0.7, 0.3, 0.9))
			and is_equal_approx(plain.metallic, 0.55) and is_equal_approx(plain.roughness, 0.44)):
		problem = "the plain wall under tint is %s / %s / %s" % [plain.albedo_color, plain.roughness, plain.metallic]
	Skins.apply("swap", FIXTURES)
	if problem == "" and plain.normal_texture == own_normal:
		problem = "the swap pack's normal texture did not replace the wall's own"
	Skins.apply(Skins.DEFAULT_ID)
	if problem == "" and not (plain.albedo_color == Color(0.3, 0.3, 0.3, 0.9) and is_equal_approx(plain.metallic, 0.2)
			and is_equal_approx(plain.roughness, 0.6) and plain.normal_enabled and plain.normal_texture == own_normal
			and plain.roughness_texture_channel == BaseMaterial3D.TEXTURE_CHANNEL_RED and plain.albedo_texture == null):
		problem = "the plain wall did not come back to all its own values"
	return problem


## A texture stands in for the value it replaces: under an albedo texture the
## colour stays white, whatever colour the pack gives.
func test_an_albedo_texture_wins_over_an_albedo_value() -> String:
	var plain: StandardMaterial3D = StandardMaterial3D.new()
	var own: Dictionary = SkinValues.over_standard(SkinStandard.plain(plain), {"albedo": Color.RED, "metallic": 0.7})
	var albedo: ImageTexture = ImageTexture.create_from_image(Image.create(4, 4, false, Image.FORMAT_RGBA8))
	SkinStandard.dress(plain, {"albedo": albedo}, 1.0, own)
	if plain.albedo_color != Color.WHITE or plain.albedo_texture != albedo:
		return "the colour value showed under the albedo texture: %s" % plain.albedo_color
	if not is_equal_approx(plain.metallic, 0.7):
		return "metallic has no texture, so its value must apply: %s" % plain.metallic
	return ""


## SKN-3: bad values refuse the pack with the reason.
func test_bad_values_are_refused_with_the_reason() -> String:
	var cases: Dictionary = {
		"\"ship_hull.roughness\" must be a number within 0..1": {"roughness": 1.5},
		"\"ship_hull.metallic\" must be a number within 0..1": {"metallic": "shiny"},
		"\"ship_hull.albedo\" must be [red, green, blue]": {"albedo": [0.1, 0.2]},
		"unknown key \"glow\"": {"glow": 0.2},
	}
	for expected: String in cases:
		var checked: Variant = SkinValues.check(cases[expected], Skins.SHIP_TARGET)
		if typeof(checked) != TYPE_STRING or not String(checked).contains(expected):
			return "%s: got %s" % [expected, checked]
	if typeof(SkinValues.check([0.5], "cockpit")) != TYPE_STRING:
		return "a list of values was taken"
	return ""
