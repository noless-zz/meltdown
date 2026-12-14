extends RefCounted

## The rock soften test (#2274, CMF-1, CMF-6, ARC-3, GFX-1, GFX-6, PRF-1): the
## owner's question whether rock grain that softens in fast flight, with plain
## industrial surfaces kept clear, feels better. With the dev switch on, rock
## detail falls with speed and more at the edges of the view than in its
## middle, metal plates keep theirs; with it off nothing changes. The switch is
## off by default, its row lives in `xr/` and no comfort preset names it, the
## shader weakens detail without reading the screen, and the ship flies to the
## same hash with it on and off.

const FRAME: float = 1.0 / 90.0
const WALL_DETAIL: String = "res://view/level_wall_detail.gdshaderinc"
const THEME_FILE: String = "res://view/level_wall_material.json"
const PRESETS_DIR: String = "res://xr/presets"


static func _shipped() -> Dictionary:
	return LevelWallMaterial.load_theme("", THEME_FILE)


static func _material() -> ShaderMaterial:
	return LevelLookMaterials.wall_material(LevelLook.FALLBACK, LevelLook.FALLBACK["wall_color"], _shipped())


static func _soften_of(material: ShaderMaterial) -> float:
	var value: Variant = material.get_shader_parameter(WallDetailFade.ROCK_PARAMETER)
	return float(value) if value != null else 0.0


func test_with_the_switch_on_rock_detail_falls_with_speed_and_most_at_the_edges() -> String:
	var values: Dictionary = _shipped()
	var was: bool = WallDetailFade.rock_soften_on
	WallDetailFade.rock_soften_on = true
	var problem: String = ""
	var last_soften: float = -1.0
	for speed: float in [0.0, 3.0, 6.0, 9.0, 12.0, 15.0, 18.0, 30.0, 60.0]:
		var soften: float = WallDetailFade.rock_soften(values, speed)
		if soften < last_soften:
			problem = "the soften fell from %s to %s at %s m/s" % [last_soften, soften, speed]
			break
		last_soften = soften
		var middle: float = WallDetailFade.rock_detail(soften, 0.0, false)
		var edge: float = WallDetailFade.rock_detail(soften, 1.0, false)
		if soften > 0.0 and not (edge < middle and middle < 1.0):
			problem = "at %s m/s the middle keeps %s and the edge %s" % [speed, middle, edge]
			break
		if not is_equal_approx(WallDetailFade.rock_detail(soften, 1.0, true), 1.0):
			problem = "a metal plate lost detail at %s m/s" % speed
			break
	WallDetailFade.rock_soften_on = was
	if problem != "":
		return problem
	WallDetailFade.rock_soften_on = true
	var at_rest: float = WallDetailFade.rock_soften(values, 0.0)
	WallDetailFade.rock_soften_on = was
	if at_rest != 0.0:
		return "the rock softens at rest: %s" % at_rest
	if not is_equal_approx(last_soften, WallDetailFade.ROCK_MOST):
		return "at full speed the soften is %s, not %s" % [last_soften, WallDetailFade.ROCK_MOST]
	# Monotonic from the middle out at full speed.
	var kept: float = 1.0
	for step: int in 11:
		var now: float = WallDetailFade.rock_detail(WallDetailFade.ROCK_MOST, step / 10.0, false)
		if now > kept + 1e-6:
			return "detail rose from %s to %s moving out to %s of the view" % [kept, now, step / 10.0]
		kept = now
	return ""


func test_with_the_switch_off_nothing_changes() -> String:
	var values: Dictionary = _shipped()
	var was: bool = WallDetailFade.rock_soften_on
	WallDetailFade.rock_soften_on = false
	var on_material: ShaderMaterial = _material()
	var off_material: ShaderMaterial = _material()
	var problem: String = ""
	for speed: float in [0.0, 10.0, 40.0, 80.0]:
		if WallDetailFade.rock_soften(values, speed) != 0.0:
			problem = "off still softens at %s m/s" % speed
	for frame: int in 180:
		WallDetailFade.ease_material(off_material, 40.0, FRAME)
	if off_material.get_shader_parameter(WallDetailFade.ROCK_PARAMETER) not in [null, 0.0]:
		problem = "off set the shader's soften to %s" % off_material.get_shader_parameter(WallDetailFade.ROCK_PARAMETER)
	# The veins' own fade (#1715) is the same with the switch on or off.
	WallDetailFade.rock_soften_on = true
	for frame: int in 180:
		WallDetailFade.ease_material(on_material, 40.0, FRAME)
	var on_fine: float = float(on_material.get_shader_parameter(WallDetailFade.PARAMETER))
	var on_soften: float = _soften_of(on_material)
	# Off again: the soften eases back to exactly 0.
	WallDetailFade.rock_soften_on = false
	for frame: int in 360:
		WallDetailFade.ease_material(on_material, 40.0, FRAME)
	var back: float = _soften_of(on_material)
	WallDetailFade.rock_soften_on = was
	if problem != "":
		return problem
	if not is_equal_approx(on_fine, float(off_material.get_shader_parameter(WallDetailFade.PARAMETER))):
		return "the switch changed the veins' own fade"
	if absf(on_soften - WallDetailFade.ROCK_MOST) > 0.01:
		return "two seconds at 40 m/s with it on left the soften at %s" % on_soften
	if back != 0.0:
		return "switched off, the soften stayed at %s" % back
	for at: float in [0.0, 0.5, 1.0]:
		if WallDetailFade.rock_detail(0.0, at, false) != 1.0:
			return "with no soften the shader's sum keeps %s" % WallDetailFade.rock_detail(0.0, at, false)
	return ""


## The shader does the sum `rock_detail` does, on rock only, and reads nothing
## from the screen (GFX-6): `SCREEN_UV` is where the pixel is, not a pass.
func test_the_shader_mirrors_the_sum_and_reads_no_screen() -> String:
	var include: String = FileAccess.get_file_as_string(WALL_DETAIL)
	var shader: String = FileAccess.get_file_as_string(LevelLook.WALL_SHADER)
	var expected: Dictionary = {"ROCK_CENTRE": WallDetailFade.ROCK_CENTRE,
		"ROCK_EDGE_FROM": WallDetailFade.ROCK_EDGE_FROM, "ROCK_EDGE_TO": WallDetailFade.ROCK_EDGE_TO}
	for name: String in expected:
		var found: RegExMatch = RegEx.create_from_string("const float %s = ([0-9.]+);" % name).search(include)
		if found == null or not is_equal_approx(float(found.get_string(1)), float(expected[name])):
			return "the shader's %s is not %s" % [name, expected[name]]
	if not include.contains("uniform float rock_soften = 0.0;"):
		return "the shader's soften does not default to 0"
	for needle: String in ["rock_keep(SCREEN_UV, metal)", "grain *= rock;", "normal_strength * rock;",
			"kind.y * rock;", "fine_detail * rock;"]:
		if not shader.contains(needle):
			return "the wall shader does not use %s" % needle
	# Plating, seams, bevels, metal and dots keep theirs.
	for line: String in shader.split("\n"):
		if (line.contains("on_seam") or line.contains("dot_glow *") or line.contains("bevel_strength *")) \
				and line.contains("rock"):
			return "industrial detail is softened: %s" % line.strip_edges()
	var hits: Array[Dictionary] = ScreenPassScan.scan_text(include) + ScreenPassScan.scan_text(shader)
	if not hits.is_empty():
		return "the wall shader reads the screen: %s" % [hits]
	return ""


func test_the_switch_is_off_by_default_lives_in_xr_and_in_no_preset() -> String:
	if WallDetailFade.rock_soften_on:
		return "the switch starts on"
	var spec: DevMenuSpec = DevMenuSpec.load_file()
	if spec.error != "":
		return spec.error
	var in_display: bool = false
	for section: Dictionary in spec.sections:
		if section["label"] == "Display" and (section["kinds"] as Array).has(DevMenuSpec.KIND_ROCK_SOFTEN):
			in_display = true
	if not in_display:
		return "the switch is not in the Display section"
	var model: DevMenuModel = DevMenuModel.new(spec, ["res://data/levels/g2_level.json"])
	var value: DevMenuValueToggle = model.value(DevMenuSpec.KIND_ROCK_SOFTEN) as DevMenuValueToggle
	if value == null or value.on:
		return "the menu's switch is missing or on"
	var entry: DevMenuRockSoften = DevMenuRockSoften.new()
	entry.choose(DevMenuRockSoften.PREFIX + DevMenuRockSoften.ON)
	var turned_on: bool = WallDetailFade.rock_soften_on
	entry.show_on(model)
	var shown_on: bool = value.on
	entry.choose(DevMenuRockSoften.PREFIX + DevMenuRockSoften.OFF)
	if not turned_on or not shown_on or WallDetailFade.rock_soften_on:
		return "choosing on and off gave %s, shown %s, then %s" % [turned_on, shown_on, WallDetailFade.rock_soften_on]
	for file: String in DirAccess.get_files_at(PRESETS_DIR):
		if FileAccess.get_file_as_string(PRESETS_DIR.path_join(file)).contains("rock_soften"):
			return "comfort preset %s names the switch" % file
	for path: String in ["res://xr/comfort_preset.gd", "res://xr/comfort_preset_files.gd"]:
		if FileAccess.get_file_as_string(path).contains("rock_soften"):
			return "%s names the switch" % path
	return ""


## View only (CMF-6, ARC-3): the ship flies to the same hash with the switch
## off and on, through a fast stretch and a stop.
func test_the_ship_flies_the_same_with_it_on_and_off() -> String:
	var was: bool = WallDetailFade.rock_soften_on
	var hashes: Array[int] = []
	for on: bool in [false, true]:
		WallDetailFade.reset()
		WallDetailFade.rock_soften_on = on
		var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
		for i: int in 240:
			var values: Dictionary = ControllerSampler.idle_values()
			var forward: float = 1.0 if i < 150 else (-1.0 if i < 200 else 0.0)
			values["left_stick"] = Vector2(0.0, forward)
			main.call("apply_controls", values)
			main.call("advance_frame", FRAME)
		var session: LocalSession = main.get("session")
		hashes.append(session.sim.state_hash())
		main.free()
	WallDetailFade.rock_soften_on = was
	WallDetailFade.reset()
	if hashes[0] != hashes[1]:
		return "off flew to %d, on to %d" % [hashes[0], hashes[1]]
	return ""
