extends RefCounted

## Rollback groundwork (#2290, MP-2, MP-6, ARC-2): `SimSnapshot` keeps a whole
## `Sim` and puts it back, and `SimHistory` keeps a bounded ring of them.
## The level is a generated one with robots, debris, the reactor, component
## drops, miner rescue, the alarm and a crew bonus, so every part of `SimHash`
## is there to be saved.

const Levels := preload("res://tests/bot_sweep_levels.gd")
const LEVEL_SEED: int = 7


## A seeded level's sim, every rule set on, and the bot that flies it.
class Flight:
	extends RefCounted
	var sim: Sim
	var bot: BotPilot

	## Steps `count` ticks with the bot's input; returns the inputs used.
	func fly(count: int) -> Array[ShipInput]:
		var used: Array[ShipInput] = []
		for i: int in count:
			var input: ShipInput = bot.next_input(sim.tick)
			used.append(input)
			var inputs: Array[ShipInput] = [input]
			sim.step(inputs)
		return used


func _flight() -> Flight:
	var levels: Levels = Levels.new(true, true)
	var level: LevelDef = levels.level_of(levels.generate(LEVEL_SEED))
	var session: LocalSession = LocalSession.for_level(level, LEVEL_SEED, null, levels.tuning)
	RunLevelRules.load_files().install(session, level)
	session.sim.set_crew_bonus(CrewBonus.of(1, 30))
	var flight: Flight = Flight.new()
	flight.sim = session.sim
	flight.bot = BotPilot.new(session.sim, 0, level)
	return flight


func test_restoring_tick_100_and_replaying_gives_the_same_hash_at_300() -> String:
	var flight: Flight = _flight()
	var sim: Sim = flight.sim
	var history: SimHistory = SimHistory.new(300)
	flight.fly(100)
	history.save(sim)
	var at_100: int = sim.state_hash()
	var inputs: Array[ShipInput] = flight.fly(200)
	var at_300: int = sim.state_hash()
	if not history.restore(sim, 100):
		return history.error
	if sim.tick != 100 or sim.state_hash() != at_100:
		return "restored to tick %d with a different hash" % sim.tick
	for input: ShipInput in inputs:
		var one: Array[ShipInput] = [input]
		sim.step(one)
	if sim.state_hash() != at_300:
		return "replaying ticks 100 to 300 gave hash %d, first time %d" % [sim.state_hash(), at_300]
	# The flight must have done something, or the test proves nothing.
	if sim.ships[0].position.is_equal_approx(sim.start_positions[0]):
		return "the ship never moved"
	return ""


func test_restoring_brings_back_every_hashed_part() -> String:
	var flight: Flight = _flight()
	var sim: Sim = flight.sim
	flight.fly(300)
	for part: String in ["robots", "salvage", "components", "reactor", "debris", "rescue",
			"alarm", "crew"]:
		var value: Variant = sim.get(part)
		if value == null or (value is Array and (value as Array).is_empty()):
			return "the level has no %s at tick 300, so it cannot be checked" % part
	var snapshot: SimSnapshot = SimSnapshot.take(sim)
	var saved: int = sim.state_hash()
	var changes: Dictionary[String, Callable] = _changes()
	for name: String in changes:
		changes[name].call(sim)
		if sim.state_hash() == saved:
			return "changing %s did not change the hash, so the check is empty" % name
		snapshot.restore(sim)
		if sim.state_hash() != saved:
			return "restoring after a change to %s did not bring the hash back" % name
	return ""


func test_writing_to_a_copy_never_reaches_the_original() -> String:
	var flight: Flight = _flight()
	var sim: Sim = flight.sim
	flight.fly(300)
	var saved: int = sim.state_hash()
	var changes: Dictionary[String, Callable] = _changes()
	for name: String in changes:
		var copy: Sim = Sim.new()
		SimSnapshot.copy(sim, copy)
		if copy.state_hash() != saved:
			return "the copy's hash differs before anything was written"
		changes[name].call(copy)
		if copy.state_hash() == saved:
			return "changing %s did not change the copy's hash, so the check is empty" % name
		if sim.state_hash() != saved:
			return "changing %s in the copy changed the original" % name
	return ""


## One change to each part `SimHash` covers.
func _changes() -> Dictionary[String, Callable]:
	return {
		"tick": func(s: Sim) -> void: s.tick += 1,
		"run seed": func(s: Sim) -> void: s.run_seed += 1,
		"ship position": func(s: Sim) -> void: s.ships[0].position += Vector3(0.5, 0.0, 0.0),
		"ship hull": func(s: Sim) -> void: s.ships[0].hull -= 1.0,
		"ship escaped": func(s: Sim) -> void: s.ships[0].escaped = true,
		"projectiles": func(s: Sim) -> void: s.projectiles.append(
				Projectile.new(Vector3(1.0, 2.0, 3.0), Vector3(0.0, 0.0, -40.0))),
		"flares": func(s: Sim) -> void: s.flares.append(Flare.new(Vector3.ONE, 60, 0)),
		"robot position": func(s: Sim) -> void: s.robots[0].position += Vector3(0.0, 1.0, 0.0),
		"robot removed": func(s: Sim) -> void: s.robots.pop_back(),
		"salvage": func(s: Sim) -> void: s.salvage.pop_back(),
		"components": func(s: Sim) -> void: s.components.pop_back(),
		"collected": func(s: Sim) -> void: s.collected["meltdown-test"] = 3,
		"reactor": func(s: Sim) -> void: s.reactor.hull -= 1.0,
		"debris": func(s: Sim) -> void: s.debris.elapsed_ticks += 5,
		"rescue": func(s: Sim) -> void: s.rescue.rescued += 1,
		"alarm": func(s: Sim) -> void: s.alarm.level += 0.1,
		"crew": func(s: Sim) -> void: s.crew.hold_slots += 1,
	}


func test_a_restored_sim_shares_definitions_and_nothing_else() -> String:
	var flight: Flight = _flight()
	var sim: Sim = flight.sim
	flight.fly(60)
	var snapshot: SimSnapshot = SimSnapshot.take(sim)
	var robot: RobotState = sim.robots[0]
	var ship: ShipState = sim.ships[0]
	var rules: SimRules = sim.rules
	snapshot.restore(sim)
	if sim.robots[0] == robot or sim.ships[0] == ship:
		return "the restored robots and ships are the objects that kept flying"
	if sim.robots[0].def != robot.def:
		return "a robot's definition was copied instead of shared"
	if sim.rules != rules:
		return "the run's rules were copied instead of shared"
	for serial_key: Variant in sim.robot_serials:
		if not sim.robots.has(serial_key):
			return "a robot serial still points at a robot outside the restored sim"
	return ""


func test_the_ring_keeps_at_most_its_capacity_and_names_a_lost_tick() -> String:
	var sim: Sim = Sim.new(2290, 1)
	var history: SimHistory = SimHistory.new(5)
	var still: Array[ShipInput] = [ShipInput.new(Vector3i(0, 0, -500))]
	for i: int in 10:
		history.save(sim)
		sim.step(still)
	if history.size() != 5 or history.oldest() != 5 or history.newest() != 9:
		return "kept %d ticks, %d to %d, expected 5 to 9" % [history.size(), history.oldest(), history.newest()]
	if history.restore(sim, 3):
		return "tick 3 was restored though the ring dropped it"
	if not (history.error.contains("tick 3") and history.error.contains("5 to 9")):
		return "refusal '%s' does not name the tick and what is kept" % history.error
	if sim.tick != 10:
		return "a refused restore moved the sim to tick %d" % sim.tick
	if not history.restore(sim, 7) or sim.tick != 7:
		return "tick 7 was not restored: %s" % history.error
	# Ticks after a rollback belong to the old timeline and are forgotten.
	sim.step(still)
	history.save(sim)
	if history.newest() != 8 or history.has(9):
		return "after rolling back to 7 and saving 8 the ring still holds tick 9"
	if SimHistory.new(0).capacity != 1:
		return "a capacity below one was accepted"
	if not SimHistory.new().restore(sim, 0) == false:
		return "an empty ring restored a tick"
	return ""
