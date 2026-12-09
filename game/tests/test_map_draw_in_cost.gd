extends RefCounted

## The held map's draw-in works each box's outline out once a build, not once a
## frame (#2032; MAP-1, MAP-2, PRF-2, PRF-3, GFX-6): the settled and dim lines
## are joined from the build's outlines, only the growing lines change per frame,
## and every frame's lines are the ones `main` drew before this change.

const FRAME: float = 1.0 / 60.0
const SWITCHES: String = "{\"1\": true, \"2\": true, \"3\": true, \"4\": true, \"custom\": true}"
const GOOD: String = "{\"sweep_seconds\": 0.6, \"sweep_band\": 0.2, \"sweep_strength\": 0.8, \"preset_1_strength\": 0.4, \"draw_in_seconds\": 0.8, \"shimmer_depth\": 0.05, \"shimmer_hz\": 0.6, \"sweep_on\": %s, \"draw_in_on\": %s, \"shimmer_on\": %s}" % [SWITCHES, SWITCHES, SWITCHES]
const COLUMNS: int = 9
const ROWS: int = 5
const ROOM_M: float = 10.0


## A grid of COLUMNS x ROWS rooms, alternately tall and low, every one touching
## its neighbours, so openings, rims and collinear edges across boxes abound.
static func _grid() -> BoxUnion:
	var boxes: Array[BoxBounds] = []
	for row: int in ROWS:
		for column: int in COLUMNS:
			var high: float = 6.0 if (row + column) % 2 == 0 else 4.0
			var low: Vector3 = Vector3(column * ROOM_M, 0.0, row * ROOM_M)
			boxes.append(BoxBounds.new(low, low + Vector3(ROOM_M, high, ROOM_M)))
	return BoxUnion.new(boxes)


static func _g2() -> BoxUnion:
	return LevelDef.parse_json(FileAccess.get_file_as_string("res://data/levels/g2_level.json")).union


static func _range(from: int, to: int) -> Array[int]:
	var result: Array[int] = []
	for index: int in range(from, to):
		result.append(index)
	return result


static func _centre(box: BoxBounds) -> Vector3:
	return (box.min_corner + box.max_corner) * 0.5


## A map on preset 2 with a 0.8 s draw-in that holds `explored` at once (and
## `revealed` dimmer), open.
static func _open_map(union: BoxUnion, explored: Array[int], revealed: Array[int]) -> MapHologram:
	var map: MapHologram = MapHologram.new()
	map.draw_in().effects = MapEffects.parse(GOOD)
	map.draw_in().set_preset(2)
	map.build(union, explored, revealed)
	map.press(true)
	map.press(false)
	map.advance_effects(FRAME)
	return map


static func _lines(map: MapHologram) -> ArrayMesh:
	return (map.get_node(MapHologram.LINES_NAME) as MeshInstance3D).mesh as ArrayMesh


## The lines as `main` drew them before #2032: every frame, the settled boxes'
## and the dim boxes' `segments` worked out afresh and each drawing box cut.
static func _before(map: MapHologram, union: BoxUnion, explored: Array[int], revealed: Array[int],
		entered: Dictionary) -> ArrayMesh:
	var draw: MapDrawIn = map.draw_in()
	var size_m: float = float(map.look()["size_m"])
	var fit: Transform3D = MapHologram.fit_transform(MapWireframe.segments(union, explored)
		+ (MapWireframe.segments(union, revealed) if not revealed.is_empty() else PackedVector3Array()), size_m)
	if not draw.drawing():
		return MapShapes.outline(MapWireframe.segments(union, explored), size_m, map.look(),
			MapWireframe.segments(union, revealed) if not revealed.is_empty() else PackedVector3Array())
	var settled: Array[int] = draw.settled(explored)
	var growing: Array[int] = []
	for box: int in explored:
		if not settled.has(box):
			growing.append(box)
	var under: Array[int] = revealed.duplicate()
	if not revealed.is_empty():
		under.append_array(growing)
	var partial: PackedVector3Array = PackedVector3Array()
	for box: int in growing:
		partial.append_array(MapDrawIn.cut(MapWireframe.segments(union, [box] as Array[int]), union.boxes[box],
			entered[box], draw.progress(box)))
	return MapShapes.outline_fitted(fit, MapWireframe.segments(union, settled), map.look(),
		MapWireframe.segments(union, under) if not under.is_empty() else PackedVector3Array(), partial)


## "" when `got` has the surfaces, lines and materials' kinds of `want`.
static func _same_mesh(got: ArrayMesh, want: ArrayMesh) -> String:
	var got_count: int = got.get_surface_count() if got != null else 0
	var want_count: int = want.get_surface_count() if want != null else 0
	if got_count != want_count:
		return "%d surfaces, want %d" % [got_count, want_count]
	for index: int in want_count:
		if got.surface_get_name(index) != want.surface_get_name(index):
			return "surface %d is %s, want %s" % [index, got.surface_get_name(index), want.surface_get_name(index)]
		var got_points: PackedVector3Array = got.surface_get_arrays(index)[Mesh.ARRAY_VERTEX]
		var want_points: PackedVector3Array = want.surface_get_arrays(index)[Mesh.ARRAY_VERTEX]
		if got_points != want_points:
			return "surface %s has %d points, want %d, or they differ" % [want.surface_get_name(index),
				got_points.size(), want_points.size()]
		var got_material: StandardMaterial3D = got.surface_get_material(index) as StandardMaterial3D
		var want_material: StandardMaterial3D = want.surface_get_material(index) as StandardMaterial3D
		if got_material.emission != want_material.emission or got_material.albedo_color.a != want_material.albedo_color.a \
				or got_material.transparency != want_material.transparency:
			return "surface %s has another material" % want.surface_get_name(index)
	return ""


func test_joined_outlines_are_the_segments_of_those_boxes() -> String:
	for union: BoxUnion in [_g2(), _grid()]:
		var all: Array[int] = _range(0, union.boxes.size())
		var outlines: Dictionary = MapWireframe.outlines(union, all)
		for box: int in all:
			if outlines[box] != MapWireframe.segments(union, [box] as Array[int]):
				return "box %d's outline is not its segments" % box
		var half: Array[int] = _range(0, union.boxes.size() / 2)
		var rest: Array[int] = _range(union.boxes.size() / 2, union.boxes.size())
		for boxes: Array[int] in [all, half, rest, [0, union.boxes.size() - 1] as Array[int]]:
			if MapWireframe.joined(outlines, boxes) != MapWireframe.segments(union, boxes):
				return "joining %d of %d boxes' outlines is not their segments" % [boxes.size(), union.boxes.size()]
		if MapWireframe.joined(outlines, rest, MapWireframe.segments(union, half)) != MapWireframe.segments(union, all):
			return "joining one half's outlines onto the other half's segments is not the whole level's"
	return ""


func test_a_draw_in_works_each_box_out_once_a_build_not_once_a_frame() -> String:
	var union: BoxUnion = _grid()
	var last: int = union.boxes.size() - 1
	var before: Array[int] = _range(0, last)
	var map: MapHologram = _open_map(union, before, [])
	map.set_ship_position(_centre(union.boxes[last - 1]))
	var all: Array[int] = _range(0, union.boxes.size())
	MapWireframe.outlined = 0
	map.build(union, all)
	var frames: int = 0
	var allowed: int = all.size()
	while frames == 0 or map.draw_in().drawing() and frames < 200:
		allowed += all.size() - map.draw_in().settled(all).size()
		map.advance_effects(FRAME)
		frames += 1
	var counted: int = MapWireframe.outlined
	var drawn: int = map.segment_count()
	map.free()
	if before.size() < 40:
		return "the level has %d explored boxes before the draw-in, want at least 40" % before.size()
	if frames < 40:
		return "the draw-in lasted %d frames" % frames
	if counted > allowed:
		return "%d box outlines were worked out over a %d-frame draw-in of one box among %d, at most %d allowed" \
			% [counted, frames, all.size(), allowed]
	if counted != all.size():
		return "%d box outlines were worked out for one build of %d boxes" % [counted, all.size()]
	if drawn != MapWireframe.segments(union, all).size() / 2:
		return "after the draw-in %d lines are drawn" % drawn
	return ""


func test_every_frame_of_a_draw_in_draws_the_lines_it_drew_before() -> String:
	for revealed_too: bool in [false, true]:
		var union: BoxUnion = _grid()
		var explored: Array[int] = _range(0, 30)
		var dim: Array[int] = _range(30, union.boxes.size()) if revealed_too else ([] as Array[int])
		var map: MapHologram = _open_map(union, explored, dim)
		var entered: Dictionary = {}
		# Two boxes found together, a third found while they are halfway drawn.
		for found: Array[int] in [[30, 31] as Array[int], [32] as Array[int]]:
			map.set_ship_position(_centre(union.boxes[found[0] - 1]))
			for box: int in found:
				entered[box] = _centre(union.boxes[found[0] - 1])
				explored.append(box)
				dim.erase(box)
			map.build(union, explored, dim)
			for frame: int in (24 if found.size() == 2 else 60):
				map.advance_effects(FRAME)
				# Every few frames, and each frame a box begins, settles or the draw-in ends.
				if frame % 5 != 0 and frame not in [1, 23, 24, 25, 48, 49, 50]:
					continue
				var wrong: String = _same_mesh(_lines(map), _before(map, union, explored, dim, entered))
				if wrong != "":
					map.free()
					return "%s frame %d after box %d was found: %s" % ["revealed," if revealed_too else "explored,",
						frame, found[0], wrong]
		map.free()
	return ""


func test_the_hologram_stays_under_the_size_limit() -> String:
	var lines: int = FileAccess.get_file_as_string("res://xr/map_hologram.gd").split("\n").size()
	return "" if lines <= 300 else "map_hologram.gd has %d lines" % lines
