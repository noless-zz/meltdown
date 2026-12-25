extends RefCounted

## The bot pilot gets past a duel neither side wins and on to the reactor
## (#2958, GEN-3, DEV-3). On level seed 23, built as a co-op launch builds it,
## it used to hang at a corner trading single hits with a robot it never
## destroyed, and the reactor was never hit.

const SoakLevel := preload("res://tests/net_soak_level.gd")
const LEVEL_SEED: int = 23
## The ticks #2958 gives a flight to its escape (2.5 minutes).
const ESCAPE_BY_TICK: int = 9000


func test_a_hunt_without_a_hit_presses_on_and_then_gives_up() -> String:
	var sim: Sim = _sim_with_robots()
	var hunt: BotHunt = BotHunt.new(sim)
	if hunt.pressing() or hunt.given_up():
		return "ran out before it began"
	sim.tick += BotHunt.PRESS_TICKS - 1
	if hunt.pressing():
		return "pressed on a tick early"
	sim.tick += 1
	if not hunt.pressing() or hunt.given_up():
		return "after %d ticks it should press on and not give up yet" % BotHunt.PRESS_TICKS
	sim.tick += BotHunt.GIVE_UP_TICKS - BotHunt.PRESS_TICKS
	if not hunt.given_up():
		return "not given up after %d ticks without a hit" % BotHunt.GIVE_UP_TICKS
	return ""


func test_a_hit_on_a_robot_starts_both_times_again() -> String:
	var sim: Sim = _sim_with_robots()
	var hunt: BotHunt = BotHunt.new(sim)
	hunt.pressing()
	sim.tick += BotHunt.GIVE_UP_TICKS - 1
	sim.robots[0].hull -= 1.0
	if hunt.pressing() or hunt.given_up():
		return "still pressing on after a hit"
	sim.tick += BotHunt.PRESS_TICKS
	return "" if hunt.pressing() else "never pressed on again after the hit"


func test_a_hunt_given_up_is_not_taken_up_again() -> String:
	var sim: Sim = _sim_with_robots()
	var hunt: BotHunt = BotHunt.new(sim)
	hunt.given_up()
	sim.tick += BotHunt.GIVE_UP_TICKS
	hunt.given_up()
	sim.robots[0].hull -= 1.0
	return "" if hunt.given_up() else "a later hit took the hunt up again"


## The flights below end the same whether or not the hunt is ever given up, so the
## step from there to the reactor is asked for by itself (#2982, #3006).
func test_a_bot_that_gave_up_goes_for_the_reactor_with_a_robot_in_reach() -> String:
	var soak: SoakLevel = SoakLevel.new(LEVEL_SEED, 1)
	var level: LevelDef = SeedLevel.load_level(LEVEL_SEED)
	var sim: Sim = soak.new_sim()
	var pilot: BotPilot = soak.pilot(sim, 0)
	var escape: BotEscape = BotEscape.new(sim, 0, level.union, LevelRoute.new(level))
	if escape.takes_over(pilot, sim.ships[0]):
		return "it leaves the robots at the start, so none is in reach and this shows nothing"
	sim.tick += BotHunt.GIVE_UP_TICKS - 1
	if escape.takes_over(pilot, sim.ships[0]):
		return "it left the robots a tick early"
	sim.tick += 1
	return "" if escape.takes_over(pilot, sim.ships[0]) else "it hunts on after giving up"


func test_one_ship_escapes_the_level_that_held_it() -> String:
	var level: SoakLevel = SoakLevel.new(LEVEL_SEED, 1)
	if level.error != "":
		return level.error
	var sim: Sim = level.new_sim()
	var bot: BotPilot = level.pilot(sim, 0)
	while sim.tick < ESCAPE_BY_TICK and sim.outcome() == ExitRule.Outcome.RUNNING:
		var inputs: Array[ShipInput] = [bot.next_input(sim.tick)]
		sim.step(inputs)
	if sim.outcome() != ExitRule.Outcome.ESCAPED:
		return "level seed %d: %s at tick %d, reactor %s" % [LEVEL_SEED,
				ExitRule.Outcome.keys()[sim.outcome()], sim.tick,
				"destroyed" if sim.reactor.destroyed else "alive"]
	return ""


func _sim_with_robots() -> Sim:
	return SoakLevel.new(LEVEL_SEED, 1).new_sim()
