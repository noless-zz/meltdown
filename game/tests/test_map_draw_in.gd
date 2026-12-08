extends RefCounted

## Newly explored tunnels draw in on the held map (#1997, part 2 of #614;
## MAP-1, MAP-2, GFX-6, CMF-8, ARC-3): a box found while the map is open, or
## since it was last shown, grows along its length over `draw_in_seconds` from
## the end the ship came in by; boxes already drawn show at once; the route and
## the markers never wait; 0 or off in data is today's map.

const LEVEL_FILE: String = "res://data/levels/g2_level.json"
const FRAME: float = 1.0 / 60.0
const SWITCHES: String = "{\"1\": true, \"2\": true, \"3\": true, \"4\": true, \"custom\": true}"
const GOOD: String = "{\"sweep_seconds\": 0.6, \"sweep_band\": 0.2, \"sweep_strength\": 0.8, \"preset_1_strength\": 0.4, \"draw_in_seconds\": 0.8, \"shimmer_depth\": 0.05, \"shimmer_hz\": 0.6, \"sweep_on\": %s, \"draw_in_on\": %s, \"shimmer_on\": %s}" % [SWITCHES, SWITCHES, SWITCHES]


func _g2() -> BoxUnion:
	return LevelDef.parse_json(FileAccess.get_file_as_string(LEVEL_FILE)).union


static func _effects(seconds: float = 0.8) -> MapEffects:
	return MapEffects.parse(GOOD.replace("\"draw_in_seconds\": 0.8", "\"draw_in_seconds\": %s" % seconds))


## A closed map holding box 0 at once, with `seconds` of draw-in on preset 2.
static func _map(union: BoxUnion, seconds: float = 0.8) -> MapHologram:
	var map: MapHologram = MapHologram.new()
	map.draw_in().effects = _effects(seconds)
	map.draw_in().set_preset(2)
	map.build(union, [0] as Array[int])
	return map


static func _open(map: MapHologram) -> void:
	map.press(true)
	map.press(false)
	map.advance_effects(FRAME)


static func _length(points: PackedVector3Array) -> float:
	var total: float = 0.0
	for i: int in range(0, points.size(), 2):
		total += points[i].distance_to(points[i + 1])
	return total


static func _lines(map: MapHologram) -> ArrayMesh:
	return (map.get_node(MapHologram.LINES_NAME) as MeshInstance3D).mesh as ArrayMesh


static func _centre(box: BoxBounds) -> Vector3:
	return (box.min_corner + box.max_corner) * 0.5


static func _aabb(box: BoxBounds) -> AABB:
	return AABB(box.min_corner, box.max_corner - box.min_corner).grow(0.01)


## A box touching box 0: the one the ship would find next.
static func _neighbour(union: BoxUnion) -> int:
	for index: int in range(1, union.boxes.size()):
		if _aabb(union.boxes[index]).intersects(_aabb(union.boxes[0])):
			return index
	return 1


func test_a_box_found_while_open_goes_from_nothing_to_whole_over_the_data_time() -> String:
	var union: BoxUnion = _g2()
	var next: int = _neighbour(union)
	var map: MapHologram = _map(union)
	_open(map)
	map.set_ship_position(_centre(union.boxes[0]))
	map.build(union, [0, next] as Array[int])
	map.advance_effects(FRAME)
	var draw: MapDrawIn = map.draw_in()
	var whole: float = _length(MapWireframe.segments(union, [next] as Array[int]))
	if not draw.drawing() or draw.progress(next) != 0.0 or _length(draw.partial_segments()) != 0.0:
		map.free()
		return "the box found this frame is already drawn (%s)" % draw.progress(next)
	if map.segment_count() != MapWireframe.segments(union, [0] as Array[int]).size() / 2:
		map.free()
		return "the explored lines hold the new box before it drew in"
	var last: float = 0.0
	var frames: int = 1
	while draw.drawing() and frames < 200:
		map.advance_effects(FRAME)
		frames += 1
		if not draw.drawing():
			break
		var drawn: float = _length(draw.partial_segments())
		if drawn + 0.0001 < last:
			map.free()
			return "the box drew back from %s m to %s m" % [last, drawn]
		last = drawn
		if frames == 25 and (drawn < whole * 0.2 or drawn > whole * 0.8):
			map.free()
			return "halfway through, %s of %s m is drawn" % [drawn, whole]
	var want_frames: int = int(ceil(0.8 * 60.0)) + 1
	var settled: int = map.segment_count()
	map.free()
	if absi(frames - want_frames) > 1:
		return "the draw-in took %d frames, want about %d" % [frames, want_frames]
	var today: MapHologram = _map(union)
	today.build(union, [0, next] as Array[int])
	var want: int = today.segment_count()
	today.free()
	if settled != want:
		return "after the draw-in %d lines are drawn, today's map has %d" % [settled, want]
	return ""


func test_it_grows_from_the_end_the_ship_came_in_by() -> String:
	var union: BoxUnion = _g2()
	var box: BoxBounds = union.boxes[_neighbour(union)]
	var segments: PackedVector3Array = MapWireframe.segments(union, [_neighbour(union)] as Array[int])
	var axis: int = (box.max_corner - box.min_corner).max_axis_index()
	for from_low: bool in [true, false]:
		var entered: Vector3 = _centre(box)
		entered[axis] = box.min_corner[axis] - 1.0 if from_low else box.max_corner[axis] + 1.0
		var part: PackedVector3Array = MapDrawIn.cut(segments, box, entered, 0.25)
		if part.is_empty():
			return "a quarter drawn shows nothing"
		var length: float = box.max_corner[axis] - box.min_corner[axis]
		for point: Vector3 in part:
			var along: float = point[axis] - box.min_corner[axis] if from_low else box.max_corner[axis] - point[axis]
			if along < -0.001 or along > length * 0.25 + 0.001:
				return "entered from the %s end, a quarter drawn reaches %s of %s m" \
						% ["low" if from_low else "high", along, length]
	if not MapDrawIn.cut(segments, box, _centre(box), 0.0).is_empty():
		return "nothing drawn still shows lines"
	if MapDrawIn.cut(segments, box, _centre(box), 1.0) != segments:
		return "fully drawn is not the box's own outline"
	return ""


func test_boxes_already_drawn_show_at_once_and_closed_finds_wait_for_the_open() -> String:
	var union: BoxUnion = _g2()
	var next: int = _neighbour(union)
	var map: MapHologram = _map(union)
	# Found while closed: drawn whole on the closed map, drawn in on the open.
	map.build(union, [0, next] as Array[int])
	map.advance_effects(FRAME)
	var closed_drawing: bool = map.draw_in().drawing()
	_open(map)
	var on_open: float = map.draw_in().progress(next)
	var first_box_waits: bool = map.draw_in().progress(0) < 1.0
	for i: int in 60:
		map.advance_effects(FRAME)
	map.close()
	map.advance_effects(FRAME)
	_open(map)
	var again: bool = map.draw_in().drawing()
	map.free()
	if closed_drawing:
		return "a closed map drew a box in"
	if on_open != 0.0:
		return "the box found while closed showed whole on the open (%s)" % on_open
	if first_box_waits:
		return "the level's first box waited to draw in"
	if again:
		return "boxes drawn last time drew in again on the next open"
	return ""


func test_a_close_mid_draw_shows_the_box_whole() -> String:
	var union: BoxUnion = _g2()
	var next: int = _neighbour(union)
	var map: MapHologram = _map(union)
	_open(map)
	map.build(union, [0, next] as Array[int])
	for i: int in 10:
		map.advance_effects(FRAME)
	map.close()
	map.advance_effects(FRAME)
	var count: int = map.segment_count()
	var drawing: int = MapShapes.segments_in(_lines(map), MapShapes.DRAWING_SURFACE)
	map.free()
	if drawing != 0 or count != MapWireframe.segments(union, [0, next] as Array[int]).size() / 2:
		return "after a close mid-draw, %d lines and %d still drawing" % [count, drawing]
	return ""


func test_the_route_and_markers_show_on_the_first_frame() -> String:
	var union: BoxUnion = _g2()
	var next: int = _neighbour(union)
	var map: MapHologram = _map(union)
	_open(map)
	map.set_markers(_centre(union.boxes[0]), _centre(union.boxes[next]), true)
	map.show_miners(PackedVector3Array([_centre(union.boxes[next])]))
	map.build(union, [0, next] as Array[int])
	map.show_route(PackedVector3Array([_centre(union.boxes[0]), _centre(union.boxes[next])]),
		PackedVector3Array([_centre(union.boxes[next])]))
	map.set_ship_position(_centre(union.boxes[next]))
	map.advance_effects(FRAME)
	var drawing: bool = map.draw_in().drawing()
	var route: MapRoute = map.route()
	var shown: Array = [route.visible, route.segment_count(), route.blocked_positions().size(),
		map.exit_marker_shown(), map.reactor_marker_shown()]
	map.free()
	if not drawing:
		return "no box was drawing in, so the test shows nothing"
	if not bool(shown[0]) or int(shown[1]) < 1 or int(shown[2]) != 1 or not bool(shown[3]) or not bool(shown[4]):
		return "on the first frame of a draw-in the route and marks were %s" % [shown]
	return ""


func test_zero_seconds_or_off_on_the_preset_is_todays_map() -> String:
	var union: BoxUnion = _g2()
	var next: int = _neighbour(union)
	var today: MapHologram = _map(union)
	today.build(union, [0, next] as Array[int])
	var want: String = var_to_str(_lines(today).surface_get_arrays(0))
	var want_count: int = today.segment_count()
	today.free()
	var cases: Dictionary = {"0 seconds": _effects(0.0),
		"off on preset 2": MapEffects.parse(GOOD.replace("\"draw_in_on\": %s" % SWITCHES,
			"\"draw_in_on\": %s" % SWITCHES.replace("\"2\": true", "\"2\": false")))}
	for name: String in cases:
		var map: MapHologram = _map(union)
		map.draw_in().effects = cases[name]
		_open(map)
		map.build(union, [0, next] as Array[int])
		map.advance_effects(FRAME)
		var drawing: bool = map.draw_in().drawing()
		var lines: ArrayMesh = _lines(map)
		var got: String = var_to_str(lines.surface_get_arrays(0))
		var count: int = map.segment_count()
		var surfaces: int = lines.get_surface_count()
		map.free()
		if drawing or got != want or count != want_count or surfaces != 1:
			return "with %s the map is not today's (%d lines, %d surfaces)" % [name, count, surfaces]
	return ""


func test_a_revealed_box_keeps_its_dim_outline_while_drawing() -> String:
	var union: BoxUnion = _g2()
	var next: int = _neighbour(union)
	var rest: Array[int] = []
	for index: int in union.boxes.size():
		if index != 0:
			rest.append(index)
	var map: MapHologram = MapHologram.new()
	map.draw_in().effects = _effects()
	map.build(union, [0] as Array[int], rest)
	var before: int = map.revealed_segment_count()
	_open(map)
	rest.erase(next)
	map.build(union, [0, next] as Array[int], rest)
	map.advance_effects(FRAME)
	var during: int = map.revealed_segment_count()
	map.free()
	if during < before - 1 or during == 0:
		return "the dim outline went from %d to %d lines as the box began drawing" % [before, during]
	return ""


func test_the_main_scene_hands_the_draw_in_the_active_preset() -> String:
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	main.get_node("XRRig").call("build")
	main.call("_ready")
	main.call("set_comfort_preset", 3)
	main.call("apply_controls", ControllerSampler.idle_values())
	main.call("advance_frame", FRAME)
	var map: MapWiring = main.get("map") as MapWiring
	var seconds: float = map.hologram.draw_in().seconds() if map.hologram != null else -1.0
	var want: float = MapEffects.load_file().draw_in_seconds_for(3)
	main.free()
	if not is_equal_approx(seconds, want):
		return "the draw-in takes %s s with preset 3 active, want %s" % [seconds, want]
	return ""
