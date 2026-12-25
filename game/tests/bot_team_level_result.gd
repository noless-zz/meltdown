extends RefCounted

## How one level went for a team of bots (#3021, COOP-1, COOP-4).
## `bot_team_sweep.gd` names it `LevelResult`.

var level_seed: int = 0
## An `ExitRule.Outcome` name, or "NO_LEVEL" and "NO_REACTOR" for a level that
## was never flown; `reason` then says why.
var outcome: String = ""
var reason: String = ""
var tick: int = 0
## `Sim.state_hash` where the flight stopped; 0 for a level never flown.
var state_hash: int = 0
var reactor_destroyed: bool = false
var ships: int = 0
var ships_escaped: int = 0
## Ships without hull at the end, whether shot down or lost in the meltdown.
var ships_lost: int = 0
## Robots the level started with, and how many of those were destroyed.
var robots: int = 0
var robots_destroyed: int = 0


func flown() -> bool:
	return not outcome.begins_with("NO_")


## COOP-4: a level is escaped when at least one ship is out of it.
func escaped() -> bool:
	return ships_escaped > 0


## Ships neither escaped nor lost: still in the level at the tick limit.
func ships_flying() -> int:
	return ships - ships_escaped - ships_lost


func line() -> String:
	if not flown():
		return "seed %d: %s: %s" % [level_seed, outcome, reason]
	return "seed %d: %s at tick %d: reactor %s, %d of %d ships lost, %d of %d robots destroyed" % [
			level_seed, outcome, tick, "destroyed" if reactor_destroyed else "intact",
			ships_lost, ships, robots_destroyed, robots]
