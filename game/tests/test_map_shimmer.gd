extends RefCounted

## The held map's shimmer (#1998, part 3 of #614; MAP-1, MAP-2, GFX-6, CMF-1,
## CMF-8, ARC-3): the lines' brightness drifts slightly and slowly, never by
## more than the data's depth nor faster than its speed, never a flash; it is
## off on presets 1 and 2; the route and blocked marks stay steady; and off
## leaves today's map.

const LEVEL_FILE: String = "res://data/levels/g2_level.json"
const FRAME: float = 1.0 / 60.0
## A fine step for measuring how fast the brightness changes.
const FINE: float = 0.001
const SECONDS: float = 30.0


func _g2() -> BoxUnion:
	return LevelDef.parse_json(FileAccess.get_file_as_string(LEVEL_FILE)).union


static func _all(union: BoxUnion) -> Array[int]:
	var indices: Array[int] = []
	for i: int in union.boxes.size():
		indices.append(i)
	return indices


## An open map of the whole G2 level on `preset`, with a route and a blocked mark.
func _open_map(preset: int) -> MapHologram:
	var union: BoxUnion = _g2()
	var map: MapHologram = MapHologram.new()
	map.shimmer().set_preset(preset)
	map.sweep().set_preset(preset)
	map.build(union, _all(union))
	var a: Vector3 = (union.boxes[0].min_corner + union.boxes[0].max_corner) * 0.5
	var b: Vector3 = (union.boxes[1].min_corner + union.boxes[1].max_corner) * 0.5
	map.show_route(PackedVector3Array([a, b, b + Vector3(0.0, 0.0, 4.0)]), PackedVector3Array([b]))
	map.press(true)
	map.press(false)
	return map


static func _lines_glow(map: MapHologram) -> StandardMaterial3D:
	var lines: MeshInstance3D = map.get_node(MapHologram.LINES_NAME) as MeshInstance3D
	var mesh: ArrayMesh = lines.mesh as ArrayMesh
	return mesh.surface_get_material(mesh.surface_find_by_name(MapShapes.EXPLORED_SURFACE)) as StandardMaterial3D


## Every colour and strength the route and its blocked marks are drawn with.
static func _route_look(map: MapHologram) -> String:
	var seen: Array = []
	for child: Node in map.route().get_children():
		var instance: MeshInstance3D = child as MeshInstance3D
		if instance == null or instance.mesh == null:
			continue
		seen.append([instance.name, instance.transparency, instance.material_override, instance.material_overlay])
		for index: int in instance.mesh.get_surface_count():
			var material: StandardMaterial3D = instance.mesh.surface_get_material(index) as StandardMaterial3D
			if material != null:
				seen.append([material.albedo_color, material.emission, material.emission_energy_multiplier])
	return var_to_str(seen)


func test_brightness_stays_within_the_depth_and_changes_slowly() -> String:
	for setting: Array in [[0.05, 0.6], [0.1, 2.0], [0.02, 0.05]]:
		var depth: float = setting[0]
		var hz: float = setting[1]
		if MapShimmer.factor_at(0.0, depth, hz) != 1.0:
			return "at %s, %s Hz the shimmer opens at %s, not today's brightness" \
					% [depth, hz, MapShimmer.factor_at(0.0, depth, hz)]
		var limit: float = MapShimmer.max_rate(depth, hz)
		if limit > 0.1 * PI * 2.0 + 1e-6:
			return "the rate bound %s is past what 0.1 at 2 Hz allows" % limit
		var last: float = 1.0
		var fastest: float = 0.0
		var lowest: float = 1.0
		var turns: int = 0
		var rising: bool = false
		var steps: int = int(SECONDS / FINE)
		for i: int in range(1, steps + 1):
			var now: float = MapShimmer.factor_at(float(i) * FINE, depth, hz)
			if now > 1.0 + 1e-9:
				return "at %s, %s Hz the shimmer brightens to %s, past today's" % [depth, hz, now]
			lowest = minf(lowest, now)
			fastest = maxf(fastest, absf(now - last) / FINE)
			if i > 1 and (now > last) != rising:
				turns += 1
			rising = now > last
			last = now
		if lowest < 1.0 - depth - 1e-6:
			return "at %s, %s Hz the shimmer dips to %s, below 1 - depth" % [depth, hz, lowest]
		if fastest > limit * 1.0001:
			return "at %s, %s Hz the brightness changes %s a second, past the bound %s" % [depth, hz, fastest, limit]
		# A wave of f Hz turns twice a period; more turns would mean a faster part.
		var allowed: int = int(ceil(2.0 * hz * SECONDS)) + 2
		if turns > allowed:
			return "at %s Hz the brightness turned %d times in %s s, more than %d" % [hz, turns, SECONDS, allowed]
	return ""


func test_the_drawn_lines_follow_the_shimmer_on_preset_3() -> String:
	var map: MapHologram = _open_map(3)
	var look: Dictionary = map.look()
	var base: float = float(look["line_energy"])
	var depth: float = map.shimmer().depth()
	var lowest: float = base
	for i: int in 240:
		map.advance_effects(FRAME)
		var energy: float = _lines_glow(map).emission_energy_multiplier
		if energy > base + 1e-5 or energy < base * (1.0 - depth) - 1e-5:
			map.free()
			return "frame %d draws the lines at %s, outside %s..%s" % [i, energy, base * (1.0 - depth), base]
		lowest = minf(lowest, energy)
	map.free()
	if depth <= 0.0 or lowest > base * (1.0 - depth * 0.5):
		return "on preset 3 the lines never dimmed (depth %s, lowest %s of %s)" % [depth, lowest, base]
	return ""


func test_off_on_presets_1_and_2_leaves_todays_lines() -> String:
	for preset: int in [1, 2]:
		var map: MapHologram = _open_map(preset)
		var base: float = float(map.look()["line_energy"])
		for i: int in 240:
			map.advance_effects(FRAME)
			if _lines_glow(map).emission_energy_multiplier != base:
				var energy: float = _lines_glow(map).emission_energy_multiplier
				map.free()
				return "preset %d frame %d draws the lines at %s, not today's %s" % [preset, i, energy, base]
		map.free()
	return ""


func test_the_route_and_blocked_marks_never_shimmer() -> String:
	var map: MapHologram = _open_map(4)
	if map.route().segment_count() == 0 or map.route().blocked_positions().is_empty():
		map.free()
		return "the test map drew no route or no blocked mark"
	var steady: String = _route_look(map)
	var dimmed: bool = false
	for i: int in 240:
		map.advance_effects(FRAME)
		dimmed = dimmed or map.shimmer().factor() < 1.0
		if _route_look(map) != steady:
			map.free()
			return "frame %d changed how the route or a blocked mark is drawn" % i
	map.free()
	if not dimmed:
		return "the lines never shimmered on preset 4, so the route was not tested against it"
	return ""


func test_a_reopen_starts_again_from_todays_brightness() -> String:
	var map: MapHologram = _open_map(3)
	var base: float = float(map.look()["line_energy"])
	for i: int in 50:
		map.advance_effects(FRAME)
	map.close()
	map.advance_effects(FRAME)
	var closed: float = _lines_glow(map).emission_energy_multiplier
	map.press(true)
	map.press(false)
	map.advance_effects(FRAME)
	var opened: float = _lines_glow(map).emission_energy_multiplier
	map.free()
	if closed != base or opened != base:
		return "closed at %s and reopened at %s, want today's %s both times" % [closed, opened, base]
	return ""
