extends RefCounted

## A destroyed robot's components burst a little way out of its spot and
## settle apart, never in rock, while its gun or part keeps the spot (#2563,
## CRF-1, SLV-1, ARC-1, ARC-2, ARC-4).

const Pickup = preload("res://tests/test_component_pickup.gd")

## Five certain lines: every kill drops five heaps.
const FOUR: String = "[{\"id\": \"scrap_alloy\", \"chance\": 1.0, \"count\": [1, 1]}, {\"id\": \"cell_salts\", \"chance\": 1.0, \"count\": [1, 1]}, {\"id\": \"circuit_shards\", \"chance\": 1.0, \"count\": [1, 1]}, {\"id\": \"core_glass\", \"chance\": 1.0, \"count\": [1, 1]}, {\"id\": \"hull_patch\", \"chance\": 1.0, \"count\": [2, 2]}]"
const SPREAD: String = "{\"spread_m\": 1.6, \"min_gap_m\": 0.8, \"spread_seconds\": 0.4, \"clearance_m\": 0.35}"
const SPOT: Vector3 = Vector3(0, 0, -30)


static func rules(spread: String = SPREAD) -> ComponentPickup:
	return ComponentPickup.parse_json("{\"pickup_reach\": 2.5, \"drop_spread\": %s}" % spread)


## A box far from every drop, where the ship waits so it takes nothing.
const PARKING: Array = [Vector3(500, 500, 500), Vector3(520, 520, 520)]


## A sim whose one robot, at `spot`, dies on the first tick and drops `table`.
## With `walls`, the box the robot is in comes first and a parking box for the
## ship follows; without, the ship waits 60 m off.
static func killed(run_seed: int, spot: Vector3 = SPOT, walls: BoxBounds = null,
		spread: String = SPREAD, table: String = FOUR) -> Sim:
	var sim: Sim = Sim.new(run_seed, 1)
	sim.ships[0].position = spot + Vector3(0, 0, 60)
	if walls != null:
		sim.set_walls(BoxUnion.new([walls, BoxBounds.new(PARKING[0], PARKING[1])]))
		sim.ships[0].position = (PARKING[0] + PARKING[1]) * 0.5
	sim.set_component_rules(rules(spread))
	sim.spawn_robot(Pickup.robot_def(table), spot, Basis.IDENTITY)
	Pickup.kill(sim, 0)
	return sim


## Ticks enough for every heap to settle.
static func settle(sim: Sim) -> void:
	for tick: int in ceili(0.4 * 60.0) + 2:
		Pickup.idle(sim)


static func places(sim: Sim) -> Array[Vector3]:
	var found: Array[Vector3] = []
	for item: ComponentItem in sim.components:
		found.append(item.position)
	return found


func test_the_shipped_file_spreads_and_bad_blocks_name_the_key() -> String:
	var shipped: ComponentPickup = ComponentPickup.parse_json(
		FileAccess.get_file_as_string("res://data/components/pickup.json"))
	if shipped.error != "" or not shipped.spreads():
		return "shipped pickup.json does not spread: \"%s\"" % shipped.error
	var cases: Dictionary = {
		"[]": "\"drop_spread\" must be an object",
		"{\"spread_m\": 1, \"min_gap_m\": 0.5, \"spread_seconds\": 0.4}": "missing key \"clearance_m\"",
		"{\"spread_m\": 1, \"min_gap_m\": 0.5, \"spread_seconds\": 0.4, \"clearance_m\": 0.3, \"bounce\": 1}": "unknown key \"bounce\"",
		"{\"spread_m\": true, \"min_gap_m\": 0.5, \"spread_seconds\": 0.4, \"clearance_m\": 0.3}": "\"spread_m\"",
		"{\"spread_m\": 11, \"min_gap_m\": 0.5, \"spread_seconds\": 0.4, \"clearance_m\": 0.3}": "\"spread_m\"",
		"{\"spread_m\": 1, \"min_gap_m\": 0.5, \"spread_seconds\": 0.4, \"clearance_m\": 0}": "\"clearance_m\"",
		"{\"spread_m\": 1, \"min_gap_m\": 2, \"spread_seconds\": 0.4, \"clearance_m\": 0.3}": "\"min_gap_m\"",
	}
	for block: String in cases:
		var parsed: ComponentPickup = rules(block)
		if not parsed.error.contains(cases[block]):
			return "%s gave \"%s\", want it to name %s" % [block, parsed.error, cases[block]]
	return ""


## Criterion 1: apart from each other and from the spot, within reach, settled
## after `spread_seconds`, and the same seed gives the same places.
func test_a_drop_spreads_apart_within_reach_and_repeats_by_seed() -> String:
	for run_seed: int in [1, 7, 42, 9001]:
		var sim: Sim = killed(run_seed)
		Pickup.idle(sim)
		if sim.components.size() != 5:
			return "seed %d dropped %d heaps, want 5" % [run_seed, sim.components.size()]
		if sim.salvage.size() != 1 or sim.salvage[0].position.distance_to(SPOT) > 0.2:
			return "seed %d: the gun did not keep the spot" % run_seed
		settle(sim)
		var settled: Array[Vector3] = places(sim)
		for index: int in settled.size():
			var place: Vector3 = settled[index]
			if place.distance_to(SPOT) < 0.8 - 1e-4 or place.distance_to(SPOT) > 1.6 + 1e-4:
				return "seed %d heap %d settled %.2f m from the spot" % [run_seed, index,
					place.distance_to(SPOT)]
			for other: int in index:
				if place.distance_to(settled[other]) < 0.8 - 1e-4:
					return "seed %d heaps %d and %d only %.2f m apart" % [run_seed, other, index,
						place.distance_to(settled[other])]
			if sim.components[index].spread_ticks != 0:
				return "seed %d heap %d still moving after 0.4 s" % [run_seed, index]
		var again: Sim = killed(run_seed)
		Pickup.idle(again)
		settle(again)
		if places(again) != settled or again.state_hash() != sim.state_hash():
			return "seed %d gave other places the second time" % run_seed
	if places(_settled(1)) == places(_settled(2)):
		return "seeds 1 and 2 gave the same places"
	return ""


## The heaps burst out and ease to a stop: each tick nearer, the first
## ticks covering more ground than the last.
func test_heaps_burst_out_and_ease_to_a_stop() -> String:
	var sim: Sim = killed(3)
	Pickup.idle(sim)
	var item: ComponentItem = sim.components[0]
	if item.position != SPOT or item.spread_ticks != 24:
		return "a fresh heap is at %s with %d ticks to go" % [item.position, item.spread_ticks]
	var steps: Array[float] = []
	var last: Vector3 = item.position
	for tick: int in 24:
		Pickup.idle(sim)
		steps.append(last.distance_to(item.position))
		last = item.position
	if item.position != item.spread_to or steps[0] <= steps[23] or steps.min() <= 0.0:
		return "the move was %s, ending at %s" % [steps, item.position]
	return ""


## Criterion 2: against a wall and in a narrow tunnel no heap ends in rock or
## outside the open space; with no room at all they stay on the spot.
func test_walls_and_a_narrow_tunnel_keep_every_heap_in_the_open() -> String:
	var room: BoxBounds = BoxBounds.new(Vector3(-10, -5, -40), Vector3(10, 5, -20))
	var tunnel: BoxBounds = BoxBounds.new(Vector3(-1.2, -1.2, -60), Vector3(1.2, 1.2, 0))
	# Against the room's -x wall and in its corner, then mid tunnel.
	var cases: Array = [[room, Vector3(-9.3, 0, -30)], [room, Vector3(-9.3, -4.3, -39.3)],
		[tunnel, SPOT]]
	for run_seed: int in [1, 2, 3, 4, 5]:
		for case: Array in cases:
			var walls: BoxBounds = case[0]
			var sim: Sim = killed(run_seed, case[1], walls)
			Pickup.idle(sim)
			settle(sim)
			if sim.components.size() != 5:
				return "seed %d at %s dropped %d heaps" % [run_seed, case[1], sim.components.size()]
			for place: Vector3 in places(sim):
				if not walls.holds(place, 0.35 - 1e-4):
					return "seed %d at %s: a heap settled in rock at %s" % [run_seed, case[1], place]
			var moved: int = 0
			for place: Vector3 in places(sim):
				if place != case[1]:
					moved += 1
			if moved == 0:
				return "seed %d at %s: nothing spread though there is room" % [run_seed, case[1]]
	var crack: BoxBounds = BoxBounds.new(Vector3(-0.5, -0.5, -31), Vector3(0.5, 0.5, -29))
	var stuck: Sim = killed(1, SPOT, crack)
	Pickup.idle(stuck)
	settle(stuck)
	for place: Vector3 in places(stuck):
		if place != SPOT:
			return "with no room a heap moved to %s" % place
	return ""


## A drop beside the reactor never settles in it.
func test_no_heap_settles_in_the_reactor() -> String:
	for run_seed: int in [1, 2, 3, 4, 5, 6]:
		var sim: Sim = Sim.new(run_seed, 1)
		sim.set_component_rules(rules())
		sim.set_reactor(ReactorState.parse_json(
			'{"position": [0, 0, -30], "radius": 2, "hull": 40, "meltdown_seconds": 2}'))
		sim.spawn_robot(Pickup.robot_def(FOUR), Vector3(2.6, 0, -30), Basis.IDENTITY)
		sim.ships[0].position = Vector3(0, 0, 40)
		Pickup.kill(sim, 0)
		Pickup.idle(sim)
		settle(sim)
		if sim.components.size() != 5:
			return "seed %d dropped %d heaps beside the reactor" % [run_seed, sim.components.size()]
		for place: Vector3 in places(sim):
			if place.distance_to(Vector3(0, 0, -30)) < 2.0 + 0.35 - 1e-4:
				return "seed %d: a heap settled in the reactor at %s" % [run_seed, place]
	return ""


## Criterion 3: `spread_m` 0 drops every heap on the spot exactly as before,
## with the same hash as rules without the block, and a ship flying through
## still takes every heap of a spread drop.
func test_no_spread_is_todays_drop_and_a_pass_takes_every_heap() -> String:
	var off: Sim = killed(5, SPOT, null,
		"{\"spread_m\": 0, \"min_gap_m\": 0, \"spread_seconds\": 0.4, \"clearance_m\": 0.35}")
	var plain: Sim = Sim.new(5, 1)
	plain.set_component_rules(Pickup.rules())
	plain.spawn_robot(Pickup.robot_def(FOUR), SPOT, Basis.IDENTITY)
	plain.ships[0].position = off.ships[0].position
	Pickup.kill(plain, 0)
	for tick: int in 30:
		Pickup.idle(off)
		Pickup.idle(plain)
	for place: Vector3 in places(off):
		if place != SPOT:
			return "spread 0 moved a heap to %s" % place
	if off.state_hash() != plain.state_hash():
		return "spread 0 changed the state hash"
	var sim: Sim = killed(5)
	Pickup.idle(sim)
	settle(sim)
	# Fly straight through the spot along -z.
	sim.ships[0].position = SPOT + Vector3(0, 0, 8)
	for tick: int in 120:
		var inputs: Array[ShipInput] = [ShipInput.from_floats(Vector3(0, 0, -1), Vector3.ZERO)]
		sim.step(inputs)
		if sim.components.is_empty():
			break
	if not sim.components.is_empty():
		return "a pass through the spot left %d heaps" % sim.components.size()
	return ""


## The rules travel in the replay's components line, so a replay drops as the
## live run did; a version 30 replay may not carry them.
func test_the_replay_line_carries_the_spread() -> String:
	var replay: Replay = Replay.new()
	replay.component_rules = rules()
	var text: String = replay.to_text()
	if not text.begins_with("meltdown-replay 31") or not text.contains("\"drop_spread\""):
		return "replay text: %s" % text.substr(0, 200)
	var back: Replay = Replay.from_text(text)
	if back.error != "" or not back.component_rules.spreads() \
			or back.component_rules.values_hash() != replay.component_rules.values_hash():
		return "read back: \"%s\"" % back.error
	var old: Replay = Replay.from_text(text.replace("meltdown-replay 31", "meltdown-replay 30"))
	if not old.error.contains("drop_spread"):
		return "a version 30 replay took the spread: \"%s\"" % old.error
	return ""


static func _settled(run_seed: int) -> Sim:
	var sim: Sim = killed(run_seed)
	Pickup.idle(sim)
	settle(sim)
	return sim
