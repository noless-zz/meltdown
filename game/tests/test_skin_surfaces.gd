extends "res://tests/skin_surface_checks.gd"

## Skin slots past the mine walls (SKN-1, SKN-2, SKN-3, ARC-3, ARC-4, #1648):
## the cockpit frame and console surfaces, the own ship's hull on its cradle,
## and the home base walls and floor. Under `default` each surface holds its
## own data file's values and no texture, so it draws as before; the test pack
## `swap` puts its textures on every one, live, and `apply("default")` takes
## them off again. Every test that applies a pack puts `default` back. The
## value overrides of these targets are tested in `test_skin_values.gd`.
## The refusals, the budget and the shader uniforms are `test_skin_surfaces_pack.gd`.


func _surface(frame: CockpitFrame, part_name: String) -> ShaderMaterial:
	return frame.part(part_name).material_override as ShaderMaterial


## The surface parts cockpit `frame` has; not every cockpit has a dash or pillars.
func _parts(frame: CockpitFrame) -> Array[String]:
	return SURFACE_PARTS.filter(func(part_name: String) -> bool: return frame.part(part_name) != null)


## Under default the cockpit's surfaces hold the colours and finish of their
## cockpit file, on all four cockpits, and no texture.
func test_cockpit_under_default_holds_its_files_values() -> String:
	Skins.apply(Skins.DEFAULT_ID)
	for number: int in range(1, 5):
		var spec: CockpitSpec = FrameTests.spec_for(number)
		var frame: CockpitFrame = CockpitFrame.new(spec)
		var problem: String = ""
		for part_name: String in SURFACE_PARTS:
			if frame.part(part_name) == null:
				continue  # Not every cockpit has a dash or pillars.
			var material: ShaderMaterial = _surface(frame, part_name)
			problem = _bare_shader(material, "cockpit %d %s" % [number, part_name])
			var expected: Color = spec.interior_color if part_name == "Solid" else spec.structure_color
			if problem == "" and material.get_shader_parameter("base_color") != expected:
				problem = "cockpit %d %s: base_color %s, its file has %s" % [number, part_name,
						material.get_shader_parameter("base_color"), expected]
			var rough: float = spec.finish.value(part_name, "roughness")
			if problem == "" and not is_equal_approx(float(material.get_shader_parameter("roughness")), rough):
				problem = "cockpit %d %s: roughness differs from its file's %s" % [number, part_name, rough]
			if problem != "":
				break
		frame.free()
		if problem != "":
			return problem
	return ""


func test_cockpit_takes_the_test_pack_live_and_gives_it_back() -> String:
	Skins.apply(Skins.DEFAULT_ID)
	var spec: CockpitSpec = FrameTests.spec_for(1)
	var frame: CockpitFrame = CockpitFrame.new(spec)
	var reason: String = Skins.apply("swap", FIXTURES)
	var problem: String = reason
	if _parts(frame).size() < 3:
		problem = "cockpit 1 has only %s" % [_parts(frame)]
	for part_name: String in _parts(frame):
		if problem == "":
			problem = _swapped_shader(_surface(frame, part_name), Skins.COCKPIT_TARGET, "cockpit %s" % part_name)
	if problem == "" and _surface(frame, "Ledge").get_shader_parameter("base_color") != spec.structure_color:
		problem = "the pack gives no cockpit values, yet the cockpit's own colour changed"
	Skins.apply(Skins.DEFAULT_ID)
	for part_name: String in _parts(frame):
		if problem == "":
			problem = _bare_shader(_surface(frame, part_name), "cockpit %s after apply(\"default\")" % part_name)
	frame.free()
	return problem


## The pack reaches the frame's surfaces only: the glass keeps its own look.
func test_cockpit_glass_is_not_a_skin_surface() -> String:
	Skins.apply("swap", FIXTURES)
	var frame: CockpitFrame = CockpitFrame.new(FrameTests.spec_for(1))
	var glass: MultiMeshInstance3D = frame.part("Glass")
	var problem: String = ""
	if glass != null and glass.material_override is ShaderMaterial:
		if (glass.material_override as ShaderMaterial).get_shader_parameter("skin_use_albedo") == true:
			problem = "the glass took a skin texture"
	frame.free()
	Skins.apply(Skins.DEFAULT_ID)
	return problem


func _cradle_ship() -> ShipModel:
	return HubRoomShip.build({"position": Vector3(2.0, -1.0, -3.0), "facing_deg": 35.0, "scale": 1.0}, 1)


## "" when `hull` holds the shipped hull values of `ship_look.json` and no texture.
func _plain_hull(hull: StandardMaterial3D, label: String) -> String:
	var shipped: Dictionary = ShipLook.load_file().look["materials"][ShipModel.HULL]
	if hull.albedo_color != shipped["albedo"] or not is_equal_approx(hull.roughness, float(shipped["roughness"])) \
			or not is_equal_approx(hull.metallic, float(shipped["metallic"])):
		return "%s: hull is %s / %s / %s, ship_look.json has %s" % [label, hull.albedo_color, hull.roughness,
				hull.metallic, shipped]
	if hull.albedo_texture != null or hull.normal_enabled or hull.roughness_texture != null \
			or hull.emission_texture != null or hull.emission_enabled or hull.uv1_triplanar:
		return "%s: the hull carries a texture" % label
	return ""


func test_ship_hull_under_default_holds_the_ship_files_values() -> String:
	Skins.apply(Skins.DEFAULT_ID)
	var ship: ShipModel = _cradle_ship()
	var problem: String = _plain_hull(ship.hull_material(), "default")
	ship.free()
	return problem


func test_ship_hull_takes_the_test_pack_live_and_gives_it_back() -> String:
	Skins.apply(Skins.DEFAULT_ID)
	var ship: ShipModel = _cradle_ship()
	var hull: StandardMaterial3D = ship.hull_material()
	var problem: String = Skins.apply("swap", FIXTURES)
	if problem == "" and (hull.albedo_texture == null or hull.albedo_color != Color.WHITE):
		problem = "the hull's colour is not the pack's albedo texture"
	if problem == "":
		problem = _pixel(hull.albedo_texture, "hull")
	if problem == "" and not (hull.normal_enabled and hull.roughness_texture != null and hull.emission_enabled
			and hull.emission_texture != null):
		problem = "the hull misses one of the pack's textures"
	if problem == "" and hull.uv1_triplanar:
		problem = "the hull's textures are laid triplanar, not along the ship (#1905)"
	var tile: float = float(Skins.slot_list()["targets"][Skins.SHIP_TARGET]["tile_m"])
	if problem == "" and not hull.uv1_scale.is_equal_approx(Vector3.ONE / tile):
		problem = "the hull's texture does not repeat every %s m" % tile
	Skins.apply(Skins.DEFAULT_ID)
	if problem == "":
		problem = _plain_hull(hull, "after apply(\"default\")")
	ship.free()
	return problem


## Only the own ship is skinned: another ship's model keeps its plain hull.
func test_other_ships_keep_their_hull() -> String:
	Skins.apply("swap", FIXTURES)
	var other: ShipModel = ShipModel.create()
	var problem: String = "" if other.hull_material().albedo_texture == null else "another ship took the pack"
	other.free()
	Skins.apply(Skins.DEFAULT_ID)
	return problem


func _shell_material(room: HubRoom, node_name: String) -> ShaderMaterial:
	return (room.get_node(node_name) as MeshInstance3D).material_override as ShaderMaterial


func test_base_walls_and_floor_under_default_hold_the_room_files_values() -> String:
	Skins.apply(Skins.DEFAULT_ID)
	var spec: HubRoomSpec = HubRoomSpec.load_shipped()
	var room: HubRoom = HubRoom.new(spec)
	var problem: String = ""
	for node_name: String in ["Floor", "WallLeft", "WallRight", "WallFront", "WallBack"]:
		var material: ShaderMaterial = _shell_material(room, node_name)
		var look: Dictionary = spec.materials[spec.surfaces["floor" if node_name == "Floor" else "walls"]]
		problem = _bare_shader(material, node_name)
		for key: String in ["wear", "edge", "panel_m", "roughness", "metallic"]:
			if problem == "" and not is_equal_approx(float(material.get_shader_parameter(key)), float(look[key])):
				problem = "%s: %s is %s, room.json has %s" % [node_name, key, material.get_shader_parameter(key), look[key]]
		if problem == "" and material.get_shader_parameter("albedo") != look["color"]:
			problem = "%s: albedo differs from room.json" % node_name
		if problem != "":
			break
	room.free()
	return problem


func test_base_walls_and_floor_take_the_test_pack_live_and_give_it_back() -> String:
	Skins.apply(Skins.DEFAULT_ID)
	var room: HubRoom = HubRoom.new()
	var problem: String = Skins.apply("swap", FIXTURES)
	var shell: Dictionary = {"Floor": Skins.BASE_FLOOR_TARGET, "WallLeft": Skins.BASE_WALLS_TARGET,
			"WallBack": Skins.BASE_WALLS_TARGET}
	for node_name: String in shell:
		if problem == "":
			problem = _swapped_shader(_shell_material(room, node_name), shell[node_name], node_name)
	if problem == "" and _bare_shader(_shell_material(room, "Ceiling"), "Ceiling") != "":
		problem = "the ceiling took the pack; only walls and floor are slots"
	Skins.apply(Skins.DEFAULT_ID)
	for node_name: String in shell:
		if problem == "":
			problem = _bare_shader(_shell_material(room, node_name), "%s after apply(\"default\")" % node_name)
	room.free()
	return problem


## A wall or floor look without wear is a plain material; it takes the pack too.
func test_a_plain_base_surface_takes_the_pack_and_gives_it_back() -> String:
	var look: Dictionary = {"color": Color(0.3, 0.3, 0.3), "metallic": 0.2, "roughness": 0.6, "emission": Color.BLACK,
			"emission_energy": 0.0, "wear": 0.0, "edge": 0.0, "panel_m": 0.0}
	var plain: StandardMaterial3D = HubRoomParts.material(look) as StandardMaterial3D
	Skins.dress(plain, Skins.BASE_FLOOR_TARGET)
	Skins.apply("swap", FIXTURES)
	var problem: String = "no albedo texture" if plain.albedo_texture == null else _pixel(plain.albedo_texture, "plain floor")
	Skins.apply(Skins.DEFAULT_ID)
	if problem == "" and (plain.albedo_texture != null or plain.albedo_color != look["color"]
			or not is_equal_approx(plain.roughness, 0.6) or plain.uv1_triplanar):
		problem = "the plain floor did not come back to its own values"
	return problem
