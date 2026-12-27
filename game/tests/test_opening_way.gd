extends RefCounted

## An opening counts as open only when a ship really fits past the debris (#3099,
## RUN-4, GEN-3, MAP-2): rocks that reach into the ship's way just in front of and
## just behind the region the two boxes share count too (`OpeningWay`), and the
## ship is asked for room to spare. On generated levels the answer is the one the
## bot's own search for a line gives (`LevelRouteGap`), both ways round.

const SeedLevelCache := preload("res://tests/seed_level_cache.gd")

const SHIP_RADIUS: float = 1.0
const SHIP_MM: int = 1000
## The opening between boxes 0 and 4 of level seed 8, one of the 54 of #3099, and the
## rock in it: its middle is 1.5 m behind the region the boxes share (z -3..0), and a
## ship lacks 7 cm of room beside it there.
const ROOM_MIN: Vector3 = Vector3(-5.0, -5.0, -25.0)
const ROOM_MAX: Vector3 = Vector3(5.0, 5.0, 0.0)
const NECK_MIN: Vector3 = Vector3(-4.0, -4.0, -3.0)
const NECK_MAX: Vector3 = Vector3(4.0, 4.0, 3.0)
const ROCK_MM: Vector3i = Vector3i(0, 0, 1500)
const ROCK_RADIUS_MM: int = 2978
## The lips leave 7.4 m of the 8 m. With 23 mm to spare, a line in the corner is
## 2.677 m from the middle both ways, 3786 mm: a ship, 23 mm and a rock of 2763 mm.
const FITTING_RADIUS_MM: int = 2762
const CLOSING_RADIUS_MM: int = 2764
## Level seeds compared with `LevelRouteGap`; before #3099 they had 8 openings
## called open that it refuses.
const SEEDS: int = 60
## Rocks put along the crossing axis of every opening of the first level seeds: how
## far their middles stand outside the shared part, up to where the largest still
## reaches the ship's way, and their radii.
const ALONG_SEEDS: int = 12
const ALONG_STEP_MM: int = 250
const ALONG_END_MM: int = 7250
const ALONG_RADII_MM: Array[int] = [2000, 3000, 4500]


func _rock(at: Vector3i, radius_mm: int) -> MeltdownDebris:
	var rock: MeltdownDebris = MeltdownDebris.new()
	rock.positions_mm.append(at)
	rock.radii_mm.append(radius_mm)
	rock.sizes_mm.append(Vector3i.ZERO)
	rock.after_ticks.append(1)
	rock.skipped.append(false)
	rock.elapsed_ticks = 1
	return rock


func _boxes() -> BoxUnion:
	var union: BoxUnion = BoxUnion.new()
	union.boxes.append(BoxBounds.new(ROOM_MIN, ROOM_MAX))
	union.boxes.append(BoxBounds.new(NECK_MIN, NECK_MAX))
	return union


func _closes(a: BoxBounds, b: BoxBounds, debris: MeltdownDebris, lips: LevelLips) -> bool:
	return OpeningClearance.debris_closes(EscapePath.to_mm(a.min_corner), EscapePath.to_mm(a.max_corner),
		EscapePath.to_mm(b.min_corner), EscapePath.to_mm(b.max_corner), debris, SHIP_MM, lips)


func test_a_rock_just_behind_the_shared_part_closes_the_opening_of_seed_8() -> String:
	var union: BoxUnion = _boxes()
	var lips: LevelLips = LevelLips.build(union)
	var rock: MeltdownDebris = _rock(ROCK_MM, ROCK_RADIUS_MM)
	var gap: LevelRouteGap = LevelRouteGap.find(union.boxes[0], union.boxes[1], rock, lips, SHIP_RADIUS)
	if gap == null or gap.passable():
		return "a line past the rock has room, the test proves nothing"
	if not _closes(union.boxes[0], union.boxes[1], rock, lips):
		return "the opening is called open, though no line past the rock has room"
	if not _closes(union.boxes[1], union.boxes[0], rock, lips):
		return "the answer depends on the order of the boxes"
	return ""


## The same rock as far in front of the shared part as it was behind it.
func test_a_rock_just_in_front_of_the_shared_part_closes_it_too() -> String:
	var union: BoxUnion = _boxes()
	var lips: LevelLips = LevelLips.build(union)
	if not _closes(union.boxes[0], union.boxes[1], _rock(Vector3i(0, 0, -4500), ROCK_RADIUS_MM), lips):
		return "a rock 1.5 m in front of the shared part left the opening open"
	return ""


func test_the_ship_needs_room_to_spare_beside_the_rock_and_no_more() -> String:
	var union: BoxUnion = _boxes()
	var lips: LevelLips = LevelLips.build(union)
	for at: Vector3i in [ROCK_MM, Vector3i(0, 0, -1500)]:
		if _closes(union.boxes[0], union.boxes[1], _rock(at, FITTING_RADIUS_MM), lips):
			return "a rock at %s that leaves a ship room closed the opening" % at
		if not _closes(union.boxes[0], union.boxes[1], _rock(at, CLOSING_RADIUS_MM), lips):
			return "a rock at %s that leaves under %d mm to spare left it open" \
					% [at, OpeningClearance.LEAST_ROOM_MM]
	return ""


## An opening exactly a ship wide has no room to spare even when empty: a rock in
## it closes it all the same, and one off to its side does not.
func test_an_opening_a_ship_only_just_fits_is_still_judged() -> String:
	var room: BoxBounds = BoxBounds.new(Vector3(-5, -5, -10), Vector3(5, 5, 0))
	var slot: BoxBounds = BoxBounds.new(Vector3(-1, -1, -30), Vector3(1, 1, -8))
	if not _closes(room, slot, _rock(Vector3i(0, 0, -9000), 200), null):
		return "a rock in the middle of a 2 m opening left it open"
	if _closes(room, slot, _rock(Vector3i(3000, 0, -9000), 200), null):
		return "a rock 2 m beside a 2 m opening closed it"
	return ""


func test_the_way_ends_past_the_lips_or_a_radius_from_the_wall() -> String:
	var low: Vector3i = EscapePath.to_mm(ROOM_MIN)
	var high: Vector3i = EscapePath.to_mm(ROOM_MAX)
	var neck_low: Vector3i = EscapePath.to_mm(NECK_MIN)
	var neck_high: Vector3i = EscapePath.to_mm(NECK_MAX)
	# 0.6 m of lip, the ship's 1 m and 0.25 m past z -3; the neck's end wall at z 3.
	var way: Vector2i = OpeningWay.span(low, high, neck_low, neck_high, 2, SHIP_MM)
	if way != Vector2i(-4850, 1850):
		return "the way runs %s, expected -4850 to 1850" % way
	neck_high.z = 2000
	way = OpeningWay.span(low, high, neck_low, neck_high, 2, SHIP_MM)
	if way != Vector2i(-4850, 1000):
		return "beside a wall at z 2 the way runs %s, expected -4850 to 1000" % way
	# Along x the room holds the neck's whole span: no front and no back.
	way = OpeningWay.span(low, high, neck_low, neck_high, 0, SHIP_MM)
	return "" if way == Vector2i(-4000, 4000) else "along x the way runs %s" % way


## With all debris down: every opening called open has a line the bot finds, and
## every opening called blocked has none.
func test_generated_openings_are_open_exactly_when_the_bot_finds_a_line() -> String:
	var past_a_rock: int = 0
	var blocked: int = 0
	for level_seed: int in range(1, SEEDS + 1):
		var level: LevelDef = SeedLevelCache.level(level_seed)
		if level.debris == null:
			continue
		var fallen: MeltdownDebris = level.debris.fresh_copy()
		fallen.elapsed_ticks = 1000000
		var lips: LevelLips = LevelLips.build(level.union)
		for i: int in level.union.boxes.size():
			for j: int in level.neighbours(i):
				if j <= i:
					continue
				var a: BoxBounds = level.union.boxes[i]
				var b: BoxBounds = level.union.boxes[j]
				var gap: LevelRouteGap = LevelRouteGap.find(a, b, fallen, lips, SHIP_RADIUS)
				var fits: bool = gap == null or gap.passable()
				if _closes(a, b, fallen, lips) == fits:
					return "seed %d, boxes %d and %d: called %s, but the bot's best line has %.4f m of room" \
							% [level_seed, i, j, "blocked" if fits else "open", INF if gap == null else gap.room]
				blocked += 0 if fits else 1
				past_a_rock += 1 if fits and gap != null else 0
	if past_a_rock < 100 or blocked < 100:
		return "only %d openings past a rock and %d blocked: too few to prove much" % [past_a_rock, blocked]
	return ""


## `DebrisEscape` tests an entry only at the openings `openings_near` names, so
## that list must hold every opening the entry can close.
func test_every_opening_an_entry_closes_is_listed_as_near_it() -> String:
	var closed: int = 0
	for level_seed: int in range(1, SEEDS + 1):
		var level: LevelDef = SeedLevelCache.level(level_seed)
		if level.debris == null:
			continue
		var graph: OpeningGraph = OpeningGraph.new(level, SHIP_RADIUS)
		for index: int in level.debris.size():
			if level.debris.is_box(index):
				continue
			# Grown, so that rocks standing further off close openings as well.
			var rock: MeltdownDebris = _rock(level.debris.positions_mm[index], 4500)
			var near: Array[int] = graph.openings_near(rock, 0)
			for k: int in graph.opening_count():
				if graph.blocks(k, rock):
					closed += 1
					if not near.has(k):
						return "seed %d: entry %d closes opening %d, not listed as near" % [level_seed, index, k]
	return "" if closed >= 100 else "only %d openings closed: too few to prove much" % closed


## The same for rocks further out along the crossing axis, on both sides: a level's
## own rocks stand too near the shared part to show whether the list looks along the
## whole of the ship's way.
func test_every_opening_a_rock_further_out_closes_is_listed_as_near_it() -> String:
	var closed: int = 0
	for level_seed: int in range(1, ALONG_SEEDS + 1):
		var level: LevelDef = SeedLevelCache.level(level_seed)
		var graph: OpeningGraph = OpeningGraph.new(level, SHIP_RADIUS)
		var boxes: Array[BoxBounds] = level.union.boxes
		# The graph's openings are the pairs that share volume, by first then second box.
		var k: int = -1
		for i: int in boxes.size():
			for j: int in range(i + 1, boxes.size()):
				var low: Vector3i = EscapePath.to_mm(boxes[i].min_corner).max(EscapePath.to_mm(boxes[j].min_corner))
				var high: Vector3i = EscapePath.to_mm(boxes[i].max_corner).min(EscapePath.to_mm(boxes[j].max_corner))
				if low.x >= high.x or low.y >= high.y or low.z >= high.z:
					continue
				k += 1
				var depth: int = OpeningClearance.crossing_axis(EscapePath.to_mm(boxes[i].min_corner),
						EscapePath.to_mm(boxes[i].max_corner), EscapePath.to_mm(boxes[j].min_corner),
						EscapePath.to_mm(boxes[j].max_corner))
				for out: int in range(0, ALONG_END_MM + 1, ALONG_STEP_MM):
					for place: int in [low[depth] - out, high[depth] + out]:
						var at: Vector3i = (low + high) / 2
						at[depth] = place
						for radius_mm: int in ALONG_RADII_MM:
							var rock: MeltdownDebris = _rock(at, radius_mm)
							if not graph.blocks(k, rock):
								continue
							closed += 1
							if not graph.openings_near(rock, 0).has(k):
								return "seed %d: a rock of %d mm at %s closes opening %d, not listed as near" \
										% [level_seed, radius_mm, at, k]
		if k + 1 != graph.opening_count():
			return "seed %d: %d openings counted, the graph has %d" % [level_seed, k + 1, graph.opening_count()]
	return "" if closed >= 1000 else "only %d openings closed: too few to prove much" % closed
