extends RefCounted

## The escape still fits the countdown with meltdown entries fallen (#493,
## GEN-3, RUN-4, RUN-5): on a hand-built level with two routes, a door that
## sends the escape the long way over the margin fails `debris_escape`, is named
## in the message, and is the one entry `DebrisEscape.trim` drops; when the long
## way still fits the door stays. Held entries match the route guard's, and the
## check reports under its own name in `SeedSweep`. The sweeps over generated
## levels are in `test_debris_escape_seeds.gd` (#2033).

const SeedSweep := preload("res://tests/seed_sweep.gd")
const SeedLevelCache := preload("res://tests/seed_level_cache.gd")
const SHIP_RADIUS: float = 1.0
## `test_box_debris_route.gd`'s two-route level, with the start room's back
## wall moved to z 3 so the exit iris behind the start (#1957) is 3 m from it:
## the short way runs down the corridor from z -6 to -60 (107.5 m from the
## reactor to the exit), the long way round on the +x side (121.3 m). Entry 0 is a door across the corridor's
## near opening; entry 1 a rock in the far room's corner that blocks nothing.
## The countdown is a flat 60 s.
const TWO_ROUTE_LEVEL: String = """{
	"boxes": [
		{"min": [-10.0, -6.0, -10.0], "max": [10.0, 6.0, 3.0]},
		{"min": [-4.0, -4.0, -60.0], "max": [4.0, 4.0, -6.0]},
		{"min": [-10.0, -6.0, -120.0], "max": [30.0, 6.0, -56.0]},
		{"min": [6.0, -6.0, -10.0], "max": [30.0, 6.0, 10.0]},
		{"min": [22.0, -6.0, -60.0], "max": [30.0, 6.0, -6.0]}
	],
	"start": {"position": [0.0, 0.0, 0.0], "facing": [0.0, 0.0, -1.0]},
	"robots": [],
	"reactor": {"position": [20, 0, -100], "radius": 2, "hull": 40, "meltdown_seconds": 60},
	"debris": [
		{"position": [0.0, 0.0, -8.0], "size": [8.0, 8.0, 1.0], "after_seconds": 0.5},
		{"position": [-7.0, 0.0, -117.0], "radius": 1.5, "after_seconds": 1}
	]
}"""
const DOOR: int = 0
const ROCK: int = 1
const SPEED: float = 10.0
## 11.4 s of the 60 s countdown: 114 m, enough for the short way only.
const TIGHT_MARGIN: float = 0.19
## 6 s: too little even for the clear short way (107.5 m).
const SLOW_MARGIN: float = 0.1
## The shipped margin: 48 s, enough for the long way too.
const SHIPPED_MARGIN: float = 0.8
## Generated levels whose held entries are compared with the guard's.
const GUARD_SEEDS: int = 200


func _two_routes() -> LevelDef:
	return LevelDef.parse_json(TWO_ROUTE_LEVEL)


func _validator(margin: float) -> LevelValidator:
	return LevelValidator.parse_json(JSON.stringify({"min_passage_ship_diameters": 2.5,
			"escape_speed_mps": SPEED, "escape_margin": margin}))


func test_a_door_that_forces_the_long_way_over_the_margin_fails_and_is_named() -> String:
	var level: LevelDef = _two_routes()
	if level.error != "":
		return "level: %s" % level.error
	var message: String = DebrisEscape.failure(level, level.debris, SHIP_RADIUS, SPEED, TIGHT_MARGIN)
	if not message.begins_with("debris_escape: ") or not message.ends_with("lengthened by entries 0"):
		return "message \"%s\"" % message
	var found: Array[String] = _validator(TIGHT_MARGIN).validate(level, SHIP_RADIUS)
	if found.size() != 1 or found[0] != message:
		return "validator: %s" % [found]
	var without: LevelDef = _two_routes()
	without.debris = null
	if not _validator(TIGHT_MARGIN).validate(without, SHIP_RADIUS).is_empty():
		return "the level fails the tight margin without debris: the test level is wrong"
	return ""


func test_trimming_drops_only_the_door_that_lengthens_the_escape() -> String:
	var level: LevelDef = _two_routes()
	var debris: MeltdownDebris = level.debris
	var dropped: int = DebrisEscape.trim(level, debris, SHIP_RADIUS, SPEED, TIGHT_MARGIN)
	if dropped != 1 or debris.size() != 1 or debris.is_box(0) \
			or debris.positions_mm[0] != Vector3i(-7000, 0, -117000):
		return "dropped %d, left %s" % [dropped, debris.to_json()]
	if not _validator(TIGHT_MARGIN).validate(level, SHIP_RADIUS).is_empty():
		return "the trimmed level still fails"
	return ""


func test_a_door_stays_when_the_long_way_still_fits() -> String:
	var level: LevelDef = _two_routes()
	if DebrisEscape.failure(level, level.debris, SHIP_RADIUS, SPEED, SHIPPED_MARGIN) != "":
		return "the long way fails the shipped margin"
	var dropped: int = DebrisEscape.trim(level, level.debris, SHIP_RADIUS, SPEED, SHIPPED_MARGIN)
	if dropped != 0 or level.debris.size() != 2:
		return "dropped %d of 2 entries" % dropped
	return "" if _validator(SHIPPED_MARGIN).validate(level, SHIP_RADIUS).is_empty() else "validator fails"


## A clear escape already over the margin is the `escape` check's failure; no
## entry is blamed or dropped for it.
func test_a_too_slow_clear_escape_drops_nothing() -> String:
	var level: LevelDef = _two_routes()
	var dropped: int = DebrisEscape.trim(level, level.debris, SHIP_RADIUS, SPEED, SLOW_MARGIN)
	if dropped != 0 or level.debris.size() != 2:
		return "dropped %d" % dropped
	var found: Array[String] = _validator(SLOW_MARGIN).validate(level, SHIP_RADIUS)
	if found.size() != 1 or not found[0].begins_with("escape: "):
		return "validator: %s" % [found]
	return ""


## A door the guard holds never lengthens the escape: with the long way's
## corridor gone, the door on the short way is the last route and stays up.
func test_a_held_door_does_not_count() -> String:
	var level: LevelDef = _two_routes()
	var boxes: Array[BoxBounds] = level.union.boxes.duplicate()
	boxes.remove_at(4)
	level.union = BoxUnion.new(boxes)
	var held: Array[bool] = DebrisEscape.held_by_guard(level, level.debris, SHIP_RADIUS)
	var expected: Array[bool] = [true, false]
	if held != expected:
		return "held %s" % [held]
	var message: String = DebrisEscape.failure(level, level.debris, SHIP_RADIUS, SPEED, TIGHT_MARGIN)
	return "" if message == "" else message


## `DebrisEscape.held_by_guard` holds exactly the entries the guard itself
## holds, on the hand-built level and over seeds 0..`GUARD_SEEDS - 1`.
func test_held_entries_match_the_route_guard() -> String:
	var radius: float = SeedSweep.ship_radius()
	var level: LevelDef = _two_routes()
	var boxes: Array[BoxBounds] = level.union.boxes.duplicate()
	boxes.remove_at(4)
	level.union = BoxUnion.new(boxes)
	var levels: Array[LevelDef] = [level]
	# Shipped levels shared with the sweeps (#1139); both guards only read them.
	for level_seed: int in GUARD_SEEDS:
		levels.append(SeedLevelCache.level(level_seed))
	var compared: int = 0
	for index: int in levels.size():
		var each: LevelDef = levels[index]
		if each.reactor == null or each.debris == null:
			continue
		compared += 1
		var held: Array[bool] = DebrisEscape.held_by_guard(each, each.debris, radius)
		var guard: Array[bool] = _held_by_the_guard(each, radius)
		if held != guard:
			return "level %d: held %s, the guard holds %s" % [index - 1, held, guard]
	return "" if compared > GUARD_SEEDS / 2 else "only %d levels compared" % compared


## The guard itself, as `SeedSweep.debris_route` runs it.
func _held_by_the_guard(level: LevelDef, radius: float) -> Array[bool]:
	var sim: Sim = Sim.new(0, 1)
	sim.set_walls(level.union)
	sim.set_start_pose(0, level.start_position(), RobotSpawn.facing_basis(level.start_facing_mm))
	sim.ships[0].radius = radius
	sim.ships[0].position = level.reactor.position()
	var reactor: ReactorState = level.reactor.fresh_copy()
	reactor.destroyed = true
	sim.set_reactor(reactor)
	sim.set_debris(level.debris.fresh_copy())
	var due: Array[int] = []
	for ticks: int in sim.debris.after_ticks:
		if not due.has(ticks):
			due.append(ticks)
	due.sort()
	var events: Array[SimEvent] = []
	for ticks: int in due:
		sim.debris.elapsed_ticks = ticks - 1
		DebrisRouteGuard.advance(sim, events)
	var held: Array[bool] = []
	for index: int in level.debris.size():
		held.append(sim.debris.is_skipped(index))
	return held


func test_fire_never_lengthens_the_escape() -> String:
	var level: LevelDef = _two_routes()
	var fire: Array[int] = [5000, 0]
	level.debris.fire_milli_dps = fire
	var message: String = DebrisEscape.failure(level, level.debris, SHIP_RADIUS, SPEED, TIGHT_MARGIN)
	return "" if message == "" else message


func test_the_check_is_listed_and_counted_by_name() -> String:
	if not LevelValidator.CHECKS.has(DebrisEscape.CHECK):
		return "CHECKS: %s" % [LevelValidator.CHECKS]
	var result: Dictionary = SeedSweep.run(0, 2)
	if not (result["by_check"] as Dictionary).has(DebrisEscape.CHECK):
		return "by_check: %s" % [result["by_check"]]
	return "" if SeedSweep.summary(result).contains("escape 0, debris_escape 0") \
			else SeedSweep.summary(result)
