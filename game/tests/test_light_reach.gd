extends RefCounted

## How many dynamic lights each wall piece of a level pays for (#2622, GFX-4,
## PRF-2), by the renderer's rule: every shown light whose range box touches
## the piece's box. Pinned on a small fixed level, then on the mines' own
## lights: no piece takes more than two, so `LevelView` cuts no walls for them.
## A mine given more fixed lights fails here, and then needs the cut.

## The seed of `m6/steep_view_frames`, then the first few; #2622 ran 1 to 50.
const SEEDS: Array[int] = [57, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10]
const G2_LEVEL: String = "res://data/levels/g2_level.json"
const REACTOR_RADIUS_M: float = 2.5


## A 4 m square tunnel from z 0 to -40 with a 20 m square room behind it, to
## -60. The two share only the opening between them.
static func _small_level() -> LevelView:
	var boxes: Array[BoxBounds] = [BoxBounds.new(Vector3(-2, -2, -41), Vector3(2, 2, 0)),
		BoxBounds.new(Vector3(-10, -10, -60), Vector3(10, 10, -40))]
	var view: LevelView = LevelView.new()
	view.build(BoxUnion.new(boxes))
	return view


static func _omni(at: Vector3, range_m: float) -> OmniLight3D:
	var light: OmniLight3D = OmniLight3D.new()
	light.position = at
	light.omni_range = range_m
	return light


## The counts of the small level under `lights`, which it frees.
static func _counts(lights: Array[Light3D]) -> Array[int]:
	var view: LevelView = _small_level()
	var counts: Array[int] = []
	counts.assign(LightReach.lights_per_piece(view, lights))
	view.free()
	for light: Light3D in lights:
		light.free()
	return counts


func test_each_piece_counts_the_lights_whose_range_box_touches_it() -> String:
	var cases: Array[Array] = [
		[[] as Array[Light3D], [0, 0], "no lights"],
		[[_omni(Vector3(0, 0, -5), 6.0)] as Array[Light3D], [1, 0], "a light at the tunnel's near end"],
		[[_omni(Vector3(0, 0, -50), 6.0)] as Array[Light3D], [0, 1], "a light in the room"],
		[[_omni(Vector3(0, 0, -38), 6.0), _omni(Vector3(0, 0, -5), 6.0), _omni(Vector3(0, 0, -20), 6.0)]
			as Array[Light3D], [3, 1], "three lights along the tunnel, one at the opening"],
	]
	for case: Array in cases:
		var counts: Array[int] = _counts(case[0])
		if str(counts) != str(case[1]):
			return "%s: counted %s, want %s" % [case[2], counts, case[1]]
	return ""


## The room's corner is at (10, 10, -60); from (13, 13, -63) it is 5.2 m away,
## so a 4 m light reaches none of it, but its range box still touches.
func test_a_light_out_of_reach_counts_when_its_box_touches() -> String:
	var counts: Array[int] = _counts([_omni(Vector3(13, 13, -63), 4.0)] as Array[Light3D])
	if str(counts) != str([0, 1]):
		return "boxes that touch: counted %s, want [0, 1]" % [counts]
	counts = _counts([_omni(Vector3(15, 15, -65), 4.0)] as Array[Light3D])
	return "" if str(counts) == str([0, 0]) else "boxes apart: counted %s, want [0, 0]" % [counts]


func test_a_dark_light_counts_and_a_hidden_one_does_not() -> String:
	var dark: OmniLight3D = _omni(Vector3(0, 0, -5), 6.0)
	dark.light_energy = 0.0
	var hidden: OmniLight3D = _omni(Vector3(0, 0, -5), 6.0)
	hidden.visible = false
	var counts: Array[int] = _counts([dark, hidden] as Array[Light3D])
	return "" if str(counts) == str([1, 0]) else "counted %s, want [1, 0]" % [counts]


## A spot's box lies ahead of it only, and turns and moves with its parents.
func test_a_spot_counts_where_it_points_and_parents_move_it() -> String:
	var view: LevelView = _small_level()
	var ship: Node3D = Node3D.new()
	ship.position = Vector3(0, 0, -30)
	var spot: SpotLight3D = SpotLight3D.new()
	spot.spot_range = 15.0
	spot.spot_angle = 30.0
	ship.add_child(spot)
	var lights: Array[Light3D] = [spot]
	var ahead: PackedInt32Array = LightReach.lights_per_piece(view, lights)
	ship.rotation.y = PI
	var behind: PackedInt32Array = LightReach.lights_per_piece(view, lights)
	ship.free()
	view.free()
	if ahead != PackedInt32Array([1, 1]):
		return "shining at the room: counted %s, want [1, 1]" % ahead
	return "" if behind == PackedInt32Array([1, 0]) else "shining away: counted %s, want [1, 0]" % behind


## `source` drawn as the game draws it, with the lights that stand in it.
static func _level_counts(source: String) -> PackedInt32Array:
	var world: Node3D = Node3D.new()
	var level: LevelDef = LevelSwitch.load_level(source)
	if level == null:
		world.free()
		return PackedInt32Array()
	var view: LevelView = LevelSwitch.show_level(world, level)
	SceneLights.place(view, StressScene.lights_for(source))
	if level.reactor != null:
		var reactor: ReactorView = ReactorView.new()
		world.add_child(reactor)
		reactor.show_state(Vector3(level.reactor.position_mm) / float(RobotSpawn.SCALE),
			REACTOR_RADIUS_M, 1.0, false, 0.0)
	var lights: Array[Light3D] = []
	for node: Node in world.find_children("*", "Light3D", true, false):
		lights.append(node as Light3D)
	var counts: PackedInt32Array = LightReach.lights_per_piece(view, lights)
	world.free()
	return counts


func test_no_mine_piece_takes_more_than_two_of_the_levels_own_lights() -> String:
	var sources: Array[String] = [G2_LEVEL]
	for level_seed: int in SEEDS:
		sources.append(LevelSwitch.seed_source(level_seed))
	for source: String in sources:
		var counts: PackedInt32Array = _level_counts(source)
		var most: int = 0
		for count: int in counts:
			most = maxi(most, count)
		if most < 1:
			return "%s: the reactor lights no piece: %s" % [source, counts]
		if most > LightReach.MAX_LEVEL_LIGHTS_PER_PIECE:
			return "%s: a piece takes %d lights, at most %d; cut the walls along the light ranges (#2622)" % [
				source, most, LightReach.MAX_LEVEL_LIGHTS_PER_PIECE]
	return ""
