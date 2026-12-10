extends RefCounted

## The route's distance label on the map hologram (#442, MAP-2): it gives the
## route's level-space length in whole metres, rounded up, beside the ship's end,
## at a fixed size whatever the map's scale, tinted and placed by the look file.
## Split from `test_map_route.gd` by subject, which sat at the line (#2077).

const LEVEL_FILE: String = "res://data/levels/g2_level.json"
const EPSILON: float = 1e-4
const OLD_LOOK: String = '{"line_color": [0.3, 0.85, 1.0], "line_energy": 1.5, "size_m": 0.25, "marker_color": [1.0, 0.6, 0.15], "marker_radius_m": 0.008}'


func _level() -> LevelDef:
	return LevelDef.parse_json(FileAccess.get_file_as_string(LEVEL_FILE))


func _route(start: Vector3) -> PackedVector3Array:
	return PackedVector3Array([start, start + Vector3(0.0, 0.0, -6.0), start + Vector3(4.0, 0.0, -6.0)])


## #442, MAP-2: the label next to the ship's end of the route gives the
## route's level-space length in whole metres, rounded up.
func test_the_distance_label_gives_the_level_length_rounded_up() -> String:
	if MapRoute.distance_text(84.0000001) != "84 m" or MapRoute.distance_text(83.2) != "84 m":
		return "distance_text gave %s and %s, want 84 m for both" % [MapRoute.distance_text(84.0000001),
				MapRoute.distance_text(83.2)]
	var level: LevelDef = _level()
	var map: MapHologram = MapHologram.new()
	map.build(level.union, [0])
	var start: Vector3 = level.start_position()
	# 6.2 m ahead, then 5 m across: 11.2 m reads as 12 m.
	var points: PackedVector3Array = PackedVector3Array([start, start + Vector3(0.0, 0.0, -6.2),
			start + Vector3(3.0, 4.0, -6.2)])
	map.show_route(points, PackedVector3Array())
	var fit: Transform3D = MapHologram.fit_transform(MapWireframe.segments(level.union, [0]),
			float(map.look()["size_m"]))
	var text: String = map.route().distance_shown()
	var label: Label3D = map.route().distance_label()
	var at: Vector3 = label.position
	var billboard: int = label.billboard
	var look: Dictionary = map.look()
	map.free()
	if text != "12 m":
		return "label reads '%s', want '12 m'" % text
	var want: Vector3 = fit * start + Vector3.UP * float(look["distance_offset_m"])
	if at.distance_to(want) > EPSILON:
		return "label at %s, want %s above the ship's end of the route" % [at, want]
	if billboard != BaseMaterial3D.BILLBOARD_ENABLED:
		return "label is not billboarded"
	return ""


func test_clear_route_hides_the_label_and_a_new_route_updates_it() -> String:
	var level: LevelDef = _level()
	var map: MapHologram = MapHologram.new()
	map.build(level.union, [0])
	var start: Vector3 = level.start_position()
	map.show_route(_route(start), PackedVector3Array())
	var first: String = map.route().distance_shown()
	map.clear_route()
	var cleared: String = map.route().distance_shown()
	var hidden: bool = not map.route().distance_label().visible
	map.show_route(PackedVector3Array([start, start + Vector3(0.0, 0.0, -30.0)]), PackedVector3Array())
	var second: String = map.route().distance_shown()
	map.show_route(PackedVector3Array([start]), PackedVector3Array())
	var one_point: String = map.route().distance_shown()
	map.free()
	if first != "10 m":
		return "first route reads '%s', want '10 m'" % first
	if cleared != "" or not hidden:
		return "after clear_route the label reads '%s', visible %s" % [cleared, not hidden]
	if second != "30 m":
		return "new route reads '%s', want '30 m'" % second
	if one_point != "":
		return "a route with no segment shows '%s', want no label" % one_point
	return ""


## The fit shrinks as more is explored; the label keeps its size and offset.
func test_the_label_size_does_not_follow_the_map_scale() -> String:
	var level: LevelDef = _level()
	var all: Array[int] = []
	for i: int in level.union.boxes.size():
		all.append(i)
	var map: MapHologram = MapHologram.new()
	var points: PackedVector3Array = _route(level.start_position())
	var seen: Array[Array] = []
	for explored: Array[int] in [[0] as Array[int], all]:
		map.build(level.union, explored)
		map.show_route(points, PackedVector3Array())
		var fit: Transform3D = MapHologram.fit_transform(MapWireframe.segments(level.union, explored),
				float(map.look()["size_m"]))
		var label: Label3D = map.route().distance_label()
		seen.append([fit.basis.get_scale().x, label.pixel_size, (map.route().transform * label.transform).basis.get_scale(),
				label.position - fit * points[0]])
	var look: Dictionary = map.look()
	map.free()
	if absf(float(seen[0][0]) - float(seen[1][0])) < EPSILON:
		return "the two fits share scale %s; the test needs them to differ" % seen[0][0]
	var want_pixel: float = float(look["distance_height_m"]) / float(MapRoute.DISTANCE_FONT_SIZE)
	for entry: Array in seen:
		if absf(float(entry[1]) - want_pixel) > 1e-9:
			return "pixel size %s at map scale %s, want %s from distance_height_m" % [entry[1], entry[0], want_pixel]
		if (entry[2] as Vector3).distance_to(Vector3.ONE) > EPSILON:
			return "label scaled by %s at map scale %s" % [entry[2], entry[0]]
		if (entry[3] as Vector3).distance_to(Vector3.UP * float(look["distance_offset_m"])) > EPSILON:
			return "label offset %s at map scale %s, want distance_offset_m up" % [entry[3], entry[0]]
	return ""


func test_the_distance_look_keys_load_fall_back_and_bad_ones_are_named() -> String:
	var shipped: Dictionary = MapLook.parse(FileAccess.get_file_as_string(MapHologram.DEFAULT_LOOK_FILE))
	for key: String in ["distance_color", "distance_height_m", "distance_offset_m"]:
		if not shipped.has(key) or shipped[key] != MapLook.FALLBACK[key]:
			return "map_look.json %s is %s, want it shipped and equal to the built-in %s" % [key, shipped.get(key), MapLook.FALLBACK[key]]
		if MapLook.parse(OLD_LOOK)[key] != MapLook.FALLBACK[key]:
			return "a look file without %s did not keep the built-in" % key
	var cases: Dictionary = {
		OLD_LOOK.replace("}", ', "distance_color": [1.0, 1.0]}'): "distance_color",
		OLD_LOOK.replace("}", ', "distance_height_m": 0.5}'): "distance_height_m",
		OLD_LOOK.replace("}", ', "distance_offset_m": true}'): "distance_offset_m",
		OLD_LOOK.replace("}", ', "distance_offset_m": -0.01}'): "distance_offset_m",
	}
	for text: String in cases:
		var look: Dictionary = MapLook.parse(text)
		if str(look.get("error", "")).find(str(cases[text])) < 0:
			return "'%s' gave %s, want an error naming %s" % [text, look, cases[text]]
	var custom: Dictionary = MapLook.parse(OLD_LOOK.replace("}", ', "distance_color": [1.0, 0.9, 0.0]}'))
	var level: LevelDef = _level()
	var route: MapRoute = MapRoute.new()
	route.draw_fitted(Transform3D.IDENTITY, _route(level.start_position()), PackedVector3Array(), custom)
	var tint: Color = route.distance_label().modulate
	route.free()
	if tint != Color(1.0, 0.9, 0.0):
		return "label tinted %s, want the look's distance_color" % tint
	return ""
