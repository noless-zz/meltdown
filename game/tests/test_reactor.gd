extends "res://tests/reactor_checks.gd"

## The level's reactor in the simulation (#310, RUN-2, ARC-1, ARC-2, ARC-4): ship
## shots wear its hull down, robot shots stop at it without harm (#345), its destruction is reported
## once and starts the meltdown countdown on the next tick, and replays carry it.
##
## Replay cases have their own file, `test_reactor_replay.gd`, so each stays under
## the 300-line limit as boss cases are added (issue #2122); the shared constants
## and helpers are in `reactor_checks.gd`.


func test_a_level_without_a_reactor_parses_as_before() -> String:
	var level: LevelDef = LevelDef.parse_json(LEVEL_WITHOUT + "}")
	if level.error != "":
		return level.error
	if level.reactor != null:
		return "a reactor appeared from nowhere"
	return ""


func test_the_level_reads_its_reactor() -> String:
	var level: LevelDef = LevelDef.parse_json(LEVEL_WITHOUT + ', "reactor": ' + REACTOR_JSON + "}")
	if level.error != "":
		return level.error
	var reactor: ReactorState = level.reactor
	if reactor == null:
		return "no reactor"
	if reactor.position_mm != Vector3i(0, 0, -30000) or reactor.radius_mm != 2000:
		return "position %s, radius %d mm" % [reactor.position_mm, reactor.radius_mm]
	if reactor.hull != 40.0 or reactor.meltdown_ticks() != 120 or reactor.destroyed:
		return "hull %s, %d ticks" % [reactor.hull, reactor.meltdown_ticks()]
	return ""


func test_bad_reactors_are_rejected_with_the_problem_named() -> String:
	var cases: Dictionary = {
		'{"position": [0, 0, -99], "radius": 2, "hull": 40, "meltdown_seconds": 2}':
			"reactor: position is not inside the level with its radius to spare",
		'{"position": [0, 0, -30], "radius": 0, "hull": 40, "meltdown_seconds": 2}':
			"reactor: radius must be a number above zero",
		'{"position": [0, 0, -30], "radius": 2, "hull": 40}':
			"reactor: missing key \"meltdown_seconds\"",
		'{"position": [0, 0, -30], "radius": 2, "hull": 40, "meltdown_seconds": 2, "x": 1}':
			"reactor: unknown key \"x\"",
		'{"position": [0, 0], "radius": 2, "hull": 40, "meltdown_seconds": 2}':
			"reactor: position must be a list of three numbers",
	}
	var failures: PackedStringArray = PackedStringArray()
	for reactor_json: String in cases:
		var level: LevelDef = LevelDef.parse_json(LEVEL_WITHOUT + ', "reactor": ' + reactor_json + "}")
		if level.error != cases[reactor_json] or level.reactor != null:
			failures.append("%s: got '%s'" % [reactor_json, level.error])
	return "\n".join(failures)


func test_the_g2_level_has_a_reactor_in_its_furthest_room() -> String:
	var level: LevelDef = LevelDef.parse_json(FileAccess.get_file_as_string(G2_LEVEL))
	if level.error != "":
		return level.error
	if level.reactor == null:
		return "G2 has no reactor"
	var room: BoxBounds = level.union.boxes[4]
	if not room.holds(level.reactor.position(), level.reactor.radius()):
		return "the reactor is not inside box 4"
	return ""


func test_ship_shots_reduce_the_hull_by_their_damage() -> String:
	var sim: Sim = _sim(true)
	# The first shot leaves on tick 0 and needs 15 ticks at 2 m a tick to reach 28 m.
	for i: int in 20:
		sim.step(_fire())
	if sim.reactor.hull != 32.0:
		return "hull %s after one hit, expected 32" % sim.reactor.hull
	return ""


func test_robot_shots_stop_at_it_without_damage() -> String:
	var sim: Sim = _sim(false)
	sim.projectiles.append(Projectile.new(Vector3(0, 0, -20), Vector3(0, 0, -120),
		Projectile.robot_owner(0), 60, 30.0))
	var crossed: bool = false
	for i: int in 30:
		sim.step(_idle())
		if not sim.projectiles.is_empty() and sim.projectiles[0].position.z < -33.0:
			crossed = true
	if sim.reactor.hull != 40.0:
		return "a robot shot took the hull to %s" % sim.reactor.hull
	if crossed:
		return "the robot shot passed through the intact reactor"
	return ""


func test_destruction_is_reported_once_and_counts_down_from_the_next_tick() -> String:
	var sim: Sim = _sim_away_from_exit()
	var events: Array[SimEvent] = _fire_until_destroyed(sim, 200)
	if not sim.reactor.destroyed or sim.reactor.hull != 0.0:
		return "not destroyed: hull %s" % sim.reactor.hull
	if events.size() != 1 or events[0].ship != 0 or events[0].vector != Vector3(0, 0, -30):
		return "events %s" % str(events)
	if sim.reactor.meltdown_ticks_left != 120:
		return "%d ticks left on the tick it died, expected 120" % sim.reactor.meltdown_ticks_left
	sim.step(_fire())
	if sim.reactor.meltdown_ticks_left != 119:
		return "%d ticks left a tick later, expected 119" % sim.reactor.meltdown_ticks_left
	for i: int in 200:
		sim.step(_fire())
		for event: SimEvent in sim.last_events:
			if event.kind == SimEvent.Kind.REACTOR_DESTROYED:
				return "destroyed reported again on a later tick"
	if sim.reactor.meltdown_ticks_left != 0:
		return "the countdown stopped at %d" % sim.reactor.meltdown_ticks_left
	return ""


func test_the_countdown_reaches_zero_after_exactly_meltdown_seconds() -> String:
	var sim: Sim = _sim_away_from_exit()
	_fire_until_destroyed(sim, 200)
	for i: int in 119:
		sim.step(_idle())
	if sim.reactor.meltdown_ticks_left != 1:
		return "%d ticks left after 119 ticks" % sim.reactor.meltdown_ticks_left
	sim.step(_idle())
	if sim.reactor.meltdown_ticks_left != 0:
		return "%d ticks left after 120 ticks" % sim.reactor.meltdown_ticks_left
	return ""


func test_a_destroyed_reactor_stops_no_more_shots() -> String:
	var sim: Sim = _sim(false)
	sim.reactor.apply_damage(40.0)
	sim.projectiles.append(Projectile.new(Vector3(0, 0, -20), Vector3(0, 0, -120), 0, 60, 8.0))
	for i: int in 10:
		sim.step(_idle())
	if sim.projectiles.is_empty():
		return "a shot stopped at a destroyed reactor"
	return ""


func test_the_reactor_joins_the_hash_only_when_there_is_one() -> String:
	var without: Sim = Sim.new(310, 1, BoxBounds.new(Vector3(-10, -10, -100), Vector3(10, 10, 10)))
	var with: Sim = _sim(false)
	var plain: Sim = Sim.new(310, 1, BoxBounds.new(Vector3(-10, -10, -100), Vector3(10, 10, 10)))
	if without.state_hash() != plain.state_hash():
		return "two sims without a reactor differ"
	if with.state_hash() == without.state_hash():
		return "the reactor is not in the hash"
	var before: int = with.state_hash()
	with.reactor.apply_damage(1.0)
	if with.state_hash() == before:
		return "the reactor's hull is not in the hash"
	return ""


func test_the_reactor_is_set_only_before_the_first_tick() -> String:
	var sim: Sim = Sim.new(310, 1)
	sim.step(_idle())
	if sim.set_reactor(_reactor()) or sim.reactor != null:
		return "a reactor was added mid-run"
	return ""
