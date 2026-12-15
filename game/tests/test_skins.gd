extends RefCounted

## Skin packs on the mine walls (SKN-1, SKN-2, SKN-3, GFX-2, ARC-3, ARC-4,
## #1561): the shipped look is the pack `default` and draws exactly as before;
## the tiny test pack under `tests/fixtures/skins/swap` swaps the walls'
## textures and values, live, and `apply("default")` brings them back; a
## refused pack leaves `default`; only mine walls are reachable from a pack.
## Every test that applies a pack puts `default` back before it returns.

const FIXTURES: String = "res://tests/fixtures/skins"
const WALL: String = Skins.WALL_TARGET


func _wall() -> ShaderMaterial:
	return LevelLookMaterials.wall_material(LevelLook.FALLBACK, LevelLook.FALLBACK["wall_color"])


func _flags(material: ShaderMaterial) -> Array[bool]:
	var flags: Array[bool] = []
	for kind: String in SkinSlots.TEXTURE_KINDS:
		flags.append(material.get_shader_parameter("skin_use_%s" % kind) == true)
	return flags


## "" when every surface uniform of `material` holds `values`.
func _holds(material: ShaderMaterial, values: Dictionary) -> String:
	for key: String in LevelWallMaterial.UNIFORMS:
		var got: float = float(material.get_shader_parameter(LevelWallMaterial.UNIFORMS[key]))
		if not is_equal_approx(got, float(values[key])):
			return "%s is %s, expected %s" % [key, got, values[key]]
	return ""


## "" when `material` is dressed as under `default`: no texture, theme values.
func _plain(material: ShaderMaterial) -> String:
	if _flags(material).has(true):
		return "a texture flag is set under default: %s" % [_flags(material)]
	for kind: String in SkinSlots.TEXTURE_KINDS:
		if material.get_shader_parameter("skin_%s" % kind) != null:
			return "skin_%s holds a texture under default" % kind
	return _holds(material, LevelWallMaterial.load_theme())


func test_default_loads_with_every_wall_slot_empty() -> String:
	var pack: Dictionary = SkinPack.load_dir(Skins.ROOT.path_join(Skins.DEFAULT_ID), Skins.slot_list())
	if pack.has("error"):
		return "default refused: %s" % pack["error"]
	if not (pack["images"] as Dictionary).is_empty():
		return "default fills a texture slot: %s" % [(pack["images"] as Dictionary).keys()]
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(
			Skins.ROOT.path_join(Skins.DEFAULT_ID).path_join(SkinPack.MANIFEST)))
	for slot: String in Skins.slot_list()["slots"]:
		if not (manifest["slots"] as Dictionary).has(slot):
			return "default does not list slot %s" % slot
	return ""


func test_default_holds_the_shipped_wall_theme() -> String:
	var pack: Dictionary = SkinPack.load_dir(Skins.ROOT.path_join(Skins.DEFAULT_ID), Skins.slot_list())
	var shipped: Dictionary = LevelWallMaterial.load_theme()
	var theme: String = String(Skins.slot_list()["targets"][WALL]["theme"])
	var parsed: Dictionary = LevelWallMaterial.parse(FileAccess.get_file_as_string(LevelWallMaterial.DEFAULT_FILE))
	if parsed["default_theme"] != theme:
		return "slot list names theme %s, the theme file's default is %s" % [theme, parsed["default_theme"]]
	for key: String in shipped:
		if not is_equal_approx(float(pack["values"][WALL][key]), float(shipped[key])):
			return "default's %s is %s, level_wall_material.json has %s" % [key, pack["values"][WALL][key], shipped[key]]
	return ""


func test_walls_under_default_draw_as_before() -> String:
	Skins.apply(Skins.DEFAULT_ID)
	if Skins.active_id() != Skins.DEFAULT_ID:
		return "active pack is %s" % Skins.active_id()
	return _plain(_wall())


func test_the_test_pack_swaps_live_walls_and_default_brings_them_back() -> String:
	Skins.apply(Skins.DEFAULT_ID)
	var material: ShaderMaterial = _wall()
	var reason: String = Skins.apply("swap", FIXTURES)
	var problem: String = _swapped(material, reason)
	Skins.apply(Skins.DEFAULT_ID)
	if problem != "":
		return problem
	var back: String = _plain(material)
	return "" if back == "" else "after apply(\"default\"): %s" % back


func _swapped(material: ShaderMaterial, reason: String) -> String:
	if reason != "":
		return "test pack refused: %s" % reason
	if Skins.active_id() != "swap":
		return "active pack is %s" % Skins.active_id()
	if _flags(material).has(false):
		return "not every texture flag is set after apply: %s" % [_flags(material)]
	var albedo: Texture2D = material.get_shader_parameter("skin_albedo")
	if albedo == null or albedo != Skins.texture("%s.albedo" % WALL):
		return "skin_albedo is not the pack's texture"
	var pixel: Color = albedo.get_image().get_pixel(0, 0)
	if absf(pixel.r - 0.8) > 0.01 or absf(pixel.g - 0.3) > 0.01:
		return "the albedo texture reads %s, the test pack's is (0.8, 0.3, 0.2)" % pixel
	if not is_equal_approx(float(material.get_shader_parameter("metallic_value")), 0.0):
		return "the pack's metallic 0 did not reach the wall"
	if not is_equal_approx(float(material.get_shader_parameter("skin_tile")), float(Skins.slot_list()["targets"][WALL]["tile_m"])):
		return "skin_tile is not the slot list's tile_m"
	return ""


func test_a_wall_built_after_apply_carries_the_pack() -> String:
	Skins.apply("swap", FIXTURES)
	var flags: Array[bool] = _flags(_wall())
	Skins.apply(Skins.DEFAULT_ID)
	return "" if not flags.has(false) else "a new wall misses the pack's textures: %s" % [flags]


func test_a_refused_pack_leaves_default_in_use() -> String:
	Skins.apply("swap", FIXTURES)
	var material: ShaderMaterial = _wall()
	var reason: String = Skins.apply("nowhere", FIXTURES)
	var problem: String = ""
	if reason == "" or not reason.contains("nowhere"):
		problem = "no reason naming the pack: \"%s\"" % reason
	elif Skins.active_id() != Skins.DEFAULT_ID:
		problem = "active pack is %s after a refusal" % Skins.active_id()
	else:
		problem = _plain(material)
	Skins.apply(Skins.DEFAULT_ID)
	return problem


func test_a_wall_with_its_own_theme_keeps_its_values_under_a_pack() -> String:
	var own: Dictionary = LevelWallMaterial.NEUTRAL.duplicate()
	own["metallic"] = 0.9
	var material: ShaderMaterial = LevelLookMaterials.wall_material(LevelLook.FALLBACK,
			LevelLook.FALLBACK["wall_color"], own)
	Skins.apply("swap", FIXTURES)
	var problem: String = _holds(material, own)
	var flags: Array[bool] = _flags(material)
	Skins.apply(Skins.DEFAULT_ID)
	if problem != "":
		return problem
	return "" if not flags.has(false) else "textures did not follow the pack: %s" % [flags]


## SKN-2, GFX-5: a pack can only reach the listed surfaces (mine walls, the
## cockpit, the own ship's hull, the base walls and floor, #1648, and the
## robots' hulls, #1984, the reactor machine, #1985, the guns and shots,
## #1986, the other pickups, #1987, the hazards, #1988, the exit, #1989, the miners, #1990, the base props, #1991, and the mine props, #2451);
## icons have no slot, and a pack naming one is refused. Only the robot material's target reaches a robot.
func test_only_the_listed_surfaces_are_reachable() -> String:
	var expected: Array[String] = []
	for target: String in [WALL, Skins.COCKPIT_TARGET, Skins.SHIP_TARGET, Skins.BASE_WALLS_TARGET,
			Skins.BASE_FLOOR_TARGET, Skins.ROBOTS_TARGET, Skins.REACTOR_TARGET, Skins.WEAPONS_TARGET,
			Skins.PICKUPS_TARGET, Skins.HAZARDS_TARGET, Skins.EXIT_TARGET, Skins.MINERS_TARGET, Skins.BASE_PROPS_TARGET,
			Skins.MINE_PROPS_TARGET]:
		for kind: String in SkinSlots.TEXTURE_KINDS:
			expected.append("%s.%s" % [target, kind])
	var slots: Array = Skins.slot_list()["slots"]
	if slots != expected:
		return "slots are %s, expected %s" % [slots, expected]
	var targets: Dictionary = Skins.slot_list()["targets"]
	for target: String in targets:
		if not SkinSlots.MATERIALS.has(targets[target]["material"]):
			return "target %s dresses %s" % [target, targets[target]["material"]]
		if target.contains("robot") != (targets[target]["material"] == "robot"):
			return "target %s reaches a robot through material %s" % [target, targets[target]["material"]]
	for slot: String in slots:
		for word: String in ["icon"]:
			if slot.contains(word):
				return "slot %s reaches a %s" % [slot, word]
	return ""


func test_a_pack_naming_a_robot_slot_is_refused() -> String:
	var dir: String = "user://skin_tests/robots"
	DirAccess.make_dir_recursive_absolute(dir)
	var out: FileAccess = FileAccess.open(dir.path_join(SkinPack.MANIFEST), FileAccess.WRITE)
	out.store_string(JSON.stringify({"id": "robots", "name": "Robots", "slots": {"robot.albedo": ""}}))
	out.close()
	var reason: String = Skins.apply("robots", "user://skin_tests")
	var active: String = Skins.active_id()
	Skins.apply(Skins.DEFAULT_ID)
	if not reason.contains("unknown slot \"robot.albedo\""):
		return "refusal was \"%s\"" % reason
	return "" if active == Skins.DEFAULT_ID else "active pack is %s" % active


## ARC-3: skins are view only; the simulation layers never name them, in any
## subfolder either (#1633's review, #1648).
func test_core_and_gen_never_touch_skins() -> String:
	var folders: Array[String] = ["res://core", "res://gen"]
	var scanned: int = 0
	while not folders.is_empty():
		var folder: String = folders.pop_back()
		for sub: String in DirAccess.get_directories_at(folder):
			folders.append(folder.path_join(sub))
		for file: String in DirAccess.get_files_at(folder):
			if not file.ends_with(".gd"):
				continue
			scanned += 1
			var text: String = FileAccess.get_file_as_string(folder.path_join(file))
			for name: String in ["Skins", "SkinPack", "SkinSlots", "SkinStandard", "SkinValues"]:
				if text.contains(name):
					return "%s uses %s" % [folder.path_join(file), name]
	return "" if scanned > 0 else "no script found under core/ or gen/"
