extends RefCounted

## The levels whose lips `test_lip_build_speed.gd` pins and times (#2041):
## generated seeds 0..`SEEDS - 1` as the shipped files build them (the
## sweeps' shared generators, `SeedLevelCache`) and every hand-built
## level, with a digest of each one's solid lips (`LevelLips.build`) and drawn
## frames (`LevelFrames.quads`), so a faster build can be shown to give exactly
## the boxes and quads it gave before (GEN-3, ARC-2).

const SeedLevelCache := preload("res://tests/seed_level_cache.gd")
const SEEDS: int = 40
## The hand-built levels made of boxes (`test_tunnel_robots.json` has none).
const HAND_BUILT: Array[String] = ["res://data/levels/g2_level.json",
		"res://data/levels/stress_level.json"]


## Every sampled level's walls, by a name: "seed <n>" or the file's name.
static func unions() -> Dictionary[String, BoxUnion]:
	var found: Dictionary[String, BoxUnion] = {}
	for level_seed: int in SEEDS:
		found["seed %d" % level_seed] = SeedLevelCache.generator(level_seed).union
	for path: String in HAND_BUILT:
		var level: LevelDef = LevelSwitch.load_level(path)
		if level != null and level.union != null:
			found[path.get_file()] = level.union
	return found


## A digest of every lip box of `union` and every frame quad drawn for it, in
## order, exact to the bit: equal digests mean identical boxes and quads.
static func digest(union: BoxUnion) -> String:
	var lips: LevelLips = LevelLips.build(union)
	var frames: Array[Dictionary] = LevelFrames.quads(union, LevelLips.DEPTH_M, LevelLips.WIDTH_M)
	var context: HashingContext = HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(var_to_bytes(PackedVector3Array(lips.lows)))
	context.update(var_to_bytes(PackedVector3Array(lips.highs)))
	for quad: Dictionary in frames:
		context.update(var_to_bytes(quad))
	return "%d:%d:%s" % [lips.size(), frames.size(), context.finish().hex_encode().substr(0, 16)]


## The fewest microseconds, over `rounds` rounds, that building the lips of
## every one of `walls` took.
static func best_build_usec(walls: Array[BoxUnion], rounds: int) -> int:
	var best: int = -1
	for round: int in rounds:
		var started: int = Time.get_ticks_usec()
		for union: BoxUnion in walls:
			LevelLips.build(union)
		var spent: int = Time.get_ticks_usec() - started
		if best < 0 or spent < best:
			best = spent
	return best
