extends RefCounted

## The co-op flow for #2933 (RUN-1, COOP-1, MP-1, MP-2): a host and a joiner over
## 127.0.0.1 escape level 1, take the ore chute and fly level 2. Both build the
## level with the chute's robots, no state hash differs, and what each headset
## draws (its session's level) has the walls and robots its sim has.

const RUN_SEED: int = 2391
const KIND: String = "chute"
const FLOWN_TICKS: int = 300
const MOST_FRAMES: int = 4000


func test_a_team_flies_on_through_the_chute_in_step() -> String:
	var pair: AcceptanceCoopRunPair = AcceptanceCoopRunPair.new()
	var problem: String = pair.start(RUN_SEED)
	if problem == "":
		problem = _drawn_as_flown(pair)
	if problem == "":
		pair.host.coop_run.escape_for_choice({})
		pair.bot.coop_run.escape_for_choice({})
		problem = pair.move_on() if pair.host.coop_run.choose(KIND) else "the chute was not on offer"
	if problem == "":
		problem = _drawn_as_flown(pair)
	if problem == "":
		problem = _fly(pair)
	pair.stop()
	return problem


## Each side's level, drawn from `level_path`, against each sim of its game.
static func _drawn_as_flown(pair: AcceptanceCoopRunPair) -> String:
	for flight: CoopFlight in [pair.host, pair.bot]:
		var side: String = "host" if flight.is_host() else "joiner"
		var path: String = flight.level_path()
		if path != flight.coop_run.level_source():
			return "the %s flies %s, the run %s" % [side, path, flight.coop_run.level_source()]
		var drawn: LevelDef = LevelSwitch.load_level(path)
		var sims: Array[Sim] = [flight.coop.client.sim, flight.coop.sim()]
		if flight.is_host():
			sims.append(flight.coop.host.sim)
		for sim: Sim in sims:
			if sim.robots.size() != drawn.robots.spawns.size():
				return "the %s draws %d robots, its sim has %d" % [side, drawn.robots.spawns.size(), sim.robots.size()]
			if sim.walls.boxes.size() != drawn.union.boxes.size():
				return "the %s draws other walls than its sim has" % side
			for index: int in sim.walls.boxes.size():
				if not sim.walls.boxes[index].min_corner.is_equal_approx(drawn.union.boxes[index].min_corner) \
						or not sim.walls.boxes[index].max_corner.is_equal_approx(drawn.union.boxes[index].max_corner):
					return "the %s draws wall box %d elsewhere than its sim has it" % [side, index]
	return ""


static func _fly(pair: AcceptanceCoopRunPair) -> String:
	var clients: Array[NetClient] = [pair.host.coop.client, pair.bot.coop.client]
	for frame: int in MOST_FRAMES:
		pair.tick()
		if clients.all(func(client: NetClient) -> bool: return client.sim.tick >= FLOWN_TICKS):
			break
		OS.delay_msec(1)
	for client: NetClient in clients:
		if client.sim.tick < FLOWN_TICKS or client.hash_checks < 3 or not client.desyncs.is_empty():
			return "ship %d flew %d ticks of level 2, %d hashes matched, desyncs %s" % [client.own_ship,
				client.sim.tick, client.hash_checks, client.desyncs]
	return pair.host.coop.problems() + pair.bot.coop.problems()
