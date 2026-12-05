extends RefCounted

## The opening checks count the solid lips (#1859, FLT-3, GEN-3, ARC-1, ARC-2):
## `OpeningClearance` takes the lips as solid boxes, the validator fails an
## opening the lips close to a ship, and over a run of generated seeds every
## opening still fits a ship past its lips.

const SeedSweep := preload("res://tests/seed_sweep.gd")

## Seeds flown through the fit check here; the nightly sweep runs the
## validator, which holds the same check, over 10,000.
const FIT_SEEDS: int = 200


## A 10 m room with a 4 m square tunnel joining its x = 0 wall.
func _boxes() -> Array[BoxBounds]:
	return [BoxBounds.new(Vector3.ZERO, Vector3(10, 8, 10)), BoxBounds.new(Vector3(-6, 2, 3), Vector3(3, 6, 7))]


func _mm(point: Vector3) -> Vector3i:
	return Vector3i((point * 1000.0).round())


func _blocked(lips: LevelLips, debris: MeltdownDebris, radius_mm: int) -> bool:
	var boxes: Array[BoxBounds] = _boxes()
	return OpeningClearance.blocked(_mm(boxes[0].min_corner), _mm(boxes[0].max_corner),
		_mm(boxes[1].min_corner), _mm(boxes[1].max_corner), debris, radius_mm, lips)


func test_lips_alone_close_an_opening_only_when_a_ship_no_longer_fits() -> String:
	var union: BoxUnion = BoxUnion.new(_boxes())
	# 1 m lips leave 2 m of the 4 m opening: a 1 m ship just fits, a 1.01 m one not.
	var wide: LevelLips = LevelLips.build(union, 0.6, 1.0)
	if _blocked(wide, null, 1000):
		return "a ship that just fits past 1 m lips was called blocked"
	if not _blocked(wide, null, 1010):
		return "a ship wider than the gap the lips leave was called through"
	if _blocked(LevelLips.build(union), null, 1700):
		return "the shipped 0.3 m lips closed a 4 m opening to a 1.7 m ship"
	if not _blocked(LevelLips.build(union), null, 1710):
		return "a 1.71 m ship got past the shipped lips in a 4 m opening"
	if _blocked(LevelLips.new(), null, 1900) or _blocked(null, null, 1900):
		return "no lips and no debris blocked the opening"
	return ""


## A rock that leaves a ship room in the bare opening closes it once the lips
## take their share.
func test_lips_and_debris_together_close_what_neither_closes_alone() -> String:
	var debris: MeltdownDebris = MeltdownDebris.parse_json(
		'[{"position": [0.5, 4, 5], "radius": 0.9, "after_seconds": 0.02}]')
	debris.elapsed_ticks = 1
	if not debris.is_solid(0):
		return "the rock never fell"
	var lips: LevelLips = LevelLips.build(BoxUnion.new(_boxes()))
	if _blocked(null, debris, 700) or _blocked(lips, null, 700):
		return "the rock or the lips alone closed the opening to a 0.7 m ship"
	if not _blocked(lips, debris, 700):
		return "the rock and the lips together left a 0.7 m ship a way through"
	return ""


func test_the_validator_fails_an_opening_the_lips_close() -> String:
	var boxes: Array[BoxBounds] = _boxes()
	var lips: LevelLips = LevelLips.build(BoxUnion.new(boxes))
	if LevelValidator.lips_close(boxes[0], boxes[1], lips, 1.0):
		return "the shipped lips closed a 4 m opening to the shipped ship"
	if not LevelValidator.lips_close(boxes[0], boxes[1], lips, 1.8):
		return "lips that leave 3.4 m did not close the opening to a 3.6 m ship"
	return ""


## AC 3: a ship still fits through every opening of the generated levels with
## the lips in place, so no generated opening needs widening.
func test_every_generated_opening_still_fits_a_ship_past_its_lips() -> String:
	var radius: float = SeedSweep.ship_radius()
	var validator: LevelValidator = SeedSweep.load_validator()
	var failures: Array[String] = []
	var openings: int = 0
	var generators: Array[MineGenerator] = SeedSweep.shared_generators(1, FIT_SEEDS)
	for seed_index: int in generators.size():
		var generator: MineGenerator = generators[seed_index]
		var boxes: Array[BoxBounds] = generator.union.boxes
		var lips: LevelLips = LevelLips.build(generator.union)
		for a: int in boxes.size():
			for b: int in range(a + 1, boxes.size()):
				var shared: Vector3 = LevelValidator.shared_size(boxes[a], boxes[b])
				if shared.x <= 0.0 or shared.y <= 0.0 or shared.z <= 0.0:
					continue
				if LevelValidator.opening_widths(boxes[a], boxes[b], shared).x < validator.min_passage(radius):
					continue
				openings += 1
				if LevelValidator.lips_close(boxes[a], boxes[b], lips, radius):
					failures.append("seed %d: the lips close boxes %d and %d" % [seed_index + 1, a, b])
	if openings == 0:
		return "no openings checked"
	return "\n".join(failures.slice(0, 10))
