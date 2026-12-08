extends RefCounted

## The held map's open sweep (#1996, part 1 of #614; MAP-1, GFX-6, CMF-3,
## CMF-8, ARC-3): one band of light crosses the lines as the map opens, only
## ever adding light, and leaves today's map at the end. It never moves,
## scales or turns the map, plays again only on the next open, sweeps lower
## on preset 1, and off in data leaves today's map. The main scene hands the
## map the active preset.

const LEVEL_FILE: String = "res://data/levels/g2_level.json"
const FRAME: float = 1.0 / 60.0
const GOOD: String = "{\"sweep_seconds\": 0.6, \"sweep_band\": 0.2, \"sweep_strength\": 0.8, \"preset_1_strength\": 0.4, \"draw_in_seconds\": 0.8, \"shimmer_depth\": 0.05, \"shimmer_hz\": 0.6, \"sweep_on\": {\"1\": true, \"2\": true, \"3\": true, \"4\": true, \"custom\": true}, \"draw_in_on\": {\"1\": true, \"2\": true, \"3\": true, \"4\": true, \"custom\": true}, \"shimmer_on\": {\"1\": false, \"2\": false, \"3\": true, \"4\": true, \"custom\": false}}"
## Heights sampled across the lines, bottom to top.
const SAMPLES: int = 41


func _g2() -> BoxUnion:
	return LevelDef.parse_json(FileAccess.get_file_as_string(LEVEL_FILE)).union


func _all(union: BoxUnion) -> Array[int]:
	var indices: Array[int] = []
	for i: int in union.boxes.size():
		indices.append(i)
	return indices


static func _sweep(text: String = GOOD) -> MapSweep:
	var sweep: MapSweep = MapSweep.new(MapEffects.parse(text))
	sweep.fit(-0.1, 0.1, 0.25)
	return sweep


## The largest boost over the lines' heights now.
static func _peak(sweep: MapSweep) -> float:
	var peak: float = 0.0
	for i: int in SAMPLES:
		peak = maxf(peak, sweep.boost_at(lerpf(-0.1, 0.1, float(i) / float(SAMPLES - 1))))
	return peak


## The lines' mesh, its explored material's glow and the node's and the
## lines' transforms: what today's map is drawn from.
static func _today(map: MapHologram) -> String:
	var lines: MeshInstance3D = map.get_node(MapHologram.LINES_NAME) as MeshInstance3D
	var glow: StandardMaterial3D = (lines.mesh as ArrayMesh).surface_get_material(0) as StandardMaterial3D
	return var_to_str([lines.mesh.get_instance_id(), glow.emission, glow.emission_energy_multiplier,
		map.transform, lines.transform])


static func _overlay(map: MapHologram) -> Material:
	return (map.get_node(MapHologram.LINES_NAME) as MeshInstance3D).material_overlay


func test_brightness_never_drops_below_today_and_returns_to_it() -> String:
	var sweep: MapSweep = _sweep()
	sweep.set_preset(2)
	sweep.advance(true, FRAME)
	if not sweep.sweeping() or _peak(sweep) != 0.0:
		return "the opening frame adds %s, or no sweep began" % _peak(sweep)
	var brightest: float = 0.0
	var frames: int = 0
	while sweep.sweeping() and frames < 600:
		sweep.advance(true, FRAME)
		frames += 1
		for i: int in SAMPLES:
			var boost: float = sweep.boost_at(lerpf(-0.12, 0.12, float(i) / float(SAMPLES - 1)))
			if boost < 0.0 or boost > sweep.strength() + 1e-6:
				return "frame %d adds %s, outside 0..%s" % [frames, boost, sweep.strength()]
		brightest = maxf(brightest, _peak(sweep))
	if absf(float(frames) * FRAME - 0.6) > 2.0 * FRAME:
		return "the sweep lasted %d frames, want 0.6 s" % frames
	if brightest < 0.79:
		return "the band peaked at %s, want the data's 0.8" % brightest
	if _peak(sweep) != 0.0:
		return "after the sweep the lines still gain %s" % _peak(sweep)
	return ""


func test_every_line_is_passed_once_bottom_to_top() -> String:
	var sweep: MapSweep = _sweep()
	sweep.advance(true, FRAME)
	var lit_at: Array[int] = []
	lit_at.resize(SAMPLES)
	lit_at.fill(-1)
	var frame: int = 0
	while sweep.sweeping():
		sweep.advance(true, FRAME)
		frame += 1
		for i: int in SAMPLES:
			if lit_at[i] < 0 and sweep.boost_at(lerpf(-0.1, 0.1, float(i) / float(SAMPLES - 1))) > 0.0:
				lit_at[i] = frame
	for i: int in SAMPLES:
		if lit_at[i] < 0:
			return "height %d of %d was never lit" % [i, SAMPLES]
		if i > 0 and lit_at[i] < lit_at[i - 1]:
			return "height %d lit before the one below it" % i
	return ""


func test_preset_1_sweeps_lower_and_a_preset_switched_off_never_sweeps() -> String:
	var one: MapSweep = _sweep()
	one.set_preset(1)
	var two: MapSweep = _sweep()
	two.set_preset(2)
	if not (one.strength() > 0.0 and one.strength() < two.strength()):
		return "preset 1 sweeps at %s, preset 2 at %s" % [one.strength(), two.strength()]
	var off: MapSweep = _sweep(GOOD.replace("\"1\": true", "\"1\": false"))
	off.set_preset(1)
	for i: int in 60:
		off.advance(true, FRAME)
		if off.sweeping() or off.overlay(MapLook.FALLBACK) != null:
			return "preset 1 switched off still sweeps"
	return ""


func test_the_map_is_todays_after_the_sweep_and_never_moves() -> String:
	var map: MapHologram = MapHologram.new()
	map.build(_g2(), _all(_g2()))
	map.set_zoom(1.7)
	var before: String = _today(map)
	map.press(true)
	map.press(false)
	map.advance_effects(FRAME)
	var overlaid: int = 0
	for i: int in 50:
		map.advance_effects(FRAME)
		if _overlay(map) != null:
			overlaid += 1
		if _today(map) != before:
			map.free()
			return "frame %d of the sweep changed the lines or moved the map" % i
	var after: Material = _overlay(map)
	var started: int = map.sweep().started
	map.free()
	if overlaid < 30:
		return "the band was drawn on %d frames only" % overlaid
	if after != null:
		return "the band is still drawn after the sweep"
	if started != 1:
		return "%d sweeps started on one open" % started
	return ""


func test_it_plays_again_only_on_the_next_open() -> String:
	var map: MapHologram = MapHologram.new()
	map.build(_g2(), [0, 1])
	map.press(true)
	map.press(false)
	for i: int in 60:
		map.advance_effects(FRAME)
	map.set_zoom(2.5)
	map.set_ship_orientation(Basis(Vector3.UP, 1.0))
	map.set_follows_ship(true)
	map.build(_g2(), _all(_g2()))  # A box explored while open.
	for i: int in 10:
		map.advance_effects(FRAME)
	var while_open: int = map.sweep().started
	var drawn: bool = _overlay(map) != null
	map.close()
	map.advance_effects(FRAME)
	map.press(true)
	map.press(false)
	map.advance_effects(FRAME)
	map.advance_effects(FRAME)
	var reopened: int = map.sweep().started
	var drawn_again: bool = _overlay(map) != null
	map.free()
	if while_open != 1 or drawn:
		return "zoom, turn or a redraw restarted the sweep (%d started)" % while_open
	if reopened != 2 or not drawn_again:
		return "the next open did not sweep (%d started)" % reopened
	return ""


func test_off_in_data_leaves_todays_map() -> String:
	var map: MapHologram = MapHologram.new()
	map.sweep().effects = MapEffects.parse(GOOD.replace("true", "false"))
	map.build(_g2(), _all(_g2()))
	map.press(true)
	map.press(false)
	for i: int in 60:
		map.advance_effects(FRAME)
		if _overlay(map) != null:
			map.free()
			return "the band was drawn with the sweep off"
	map.free()
	return ""


func test_the_shader_loads_with_the_parameters_the_sweep_sets() -> String:
	var shader: Shader = load(MapSweep.SHADER_PATH) as Shader
	if shader == null:
		return "%s did not load" % MapSweep.SHADER_PATH
	var names: Array[String] = []
	for uniform: Dictionary in shader.get_shader_uniform_list():
		names.append(str(uniform["name"]))
	for want: String in ["tint", "strength", "centre", "half_band"]:
		if not names.has(want):
			return "the shader has no uniform %s (has %s)" % [want, names]
	var sweep: MapSweep = _sweep()
	sweep.advance(true, FRAME)
	for i: int in 18:
		sweep.advance(true, FRAME)
	var material: ShaderMaterial = sweep.overlay(MapLook.FALLBACK)
	if material == null or not is_equal_approx(float(material.get_shader_parameter("centre")), sweep.centre()):
		return "the overlay does not carry the band's centre"
	return ""


func test_the_main_scene_hands_the_map_the_active_preset() -> String:
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	main.get_node("XRRig").call("build")
	main.call("_ready")
	main.call("set_comfort_preset", 1)
	main.call("apply_controls", ControllerSampler.idle_values())
	main.call("advance_frame", FRAME)
	var map: MapWiring = main.get("map") as MapWiring
	var preset: int = map.hologram.sweep().preset() if map.hologram != null else -1
	main.free()
	if preset != 1:
		return "the map's effects read preset %d with preset 1 active" % preset
	return ""
