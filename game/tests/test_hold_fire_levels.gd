extends RefCounted

## No robot hits a ship before the time in `data/run/hold_fire.json` is over
## (#3098, CMB-3, GEN-3), on generated levels with 1, 2 and 4 ships that do
## nothing, built as the dedicated server and a co-op host build them. A level
## without the rule is unchanged.

const SEEDS: int = 60
const SHIPS: Array[int] = [1, 2, 4]


func _level(level_seed: int, ships: int, with_rule: bool) -> Sim:
	var rules: RunLevelRules = RunLevelRules.load_files()
	if not with_rule:
		rules.hold_fire = null
	var problem: Array[String] = []
	var header: Replay = ServerMain.header_for(level_seed, ships, problem, rules)
	return null if header == null else header.run()


## The tick after which a ship was first hit within `limit` ticks, or 0.
func _first_hit(sim: Sim, limit: int) -> int:
	var inputs: Array[ShipInput] = []
	for _ship: ShipState in sim.ships:
		inputs.append(ShipInput.new())
	while sim.tick < limit:
		sim.step(inputs)
		for event: SimEvent in sim.last_events:
			if event.kind == SimEvent.Kind.SHIP_HIT:
				return sim.tick
	return 0


func test_nobody_is_hit_before_the_time_is_over() -> String:
	var limit: int = RunLevelRules.read_hold_fire(RunLevelRules.HOLD_FIRE_FILE).ticks()
	for ships: int in SHIPS:
		for level_seed: int in range(1, SEEDS + 1):
			var sim: Sim = _level(level_seed, ships, true)
			if sim == null or sim.rules.hold_fire == null:
				return "seed %d for %d ships has no level with the rule" % [level_seed, ships]
			var hit: int = _first_hit(sim, limit)
			if hit > 0:
				return "seed %d: one of %d ships was hit on tick %d" % [level_seed, ships, hit]
	return ""


## The same levels without the rule do have early hits, or the test above
## would pass on levels where nothing happens.
func test_without_the_rule_ships_are_hit_early() -> String:
	for ships: int in SHIPS:
		var hit: int = 0
		for level_seed: int in range(1, 11):
			if _first_hit(_level(level_seed, ships, false), 180) > 0:
				hit += 1
		if hit == 0:
			return "no level of ten has an early hit with %d ships" % ships
	return ""


func test_a_level_flown_alone_has_no_rule() -> String:
	var level: LevelDef = LevelSwitch.load_level(LevelSwitch.SEED_PREFIX + "3")
	var alone: LocalSession = LocalSession.for_level(level)
	if alone.sim.rules.hold_fire != null or alone.replay.to_text().contains("\nhold_fire "):
		return "a level outside a run holds fire"
	return ""


## The rule reaches a co-op headset in the launch's header (MP-2).
func test_every_coop_peer_gets_the_rule() -> String:
	var problem: Array[String] = []
	var header: Replay = ServerMain.header_for(3, 2, problem, RunLevelRules.load_files())
	var client: Replay = Replay.from_text(header.to_text())
	if client.error != "" or client.hold_fire == null or client.run().rules.hold_fire == null:
		return "a client flies without the rule: '%s'" % client.error
	return ""
