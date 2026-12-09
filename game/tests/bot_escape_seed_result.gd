extends RefCounted

## How one seed went. `outcome` is an `ExitRule.Outcome` name, or "NO_LEVEL"
## and "NO_REACTOR" for seeds that were never flown.
## `bot_escape_sweep.gd` names it `SeedResult` (#2033).

var level_seed: int = 0
var outcome: String = ""
var tick: int = 0
var cleared: bool = false
var escaped: bool = false
var reason: String = ""
## `Sim.state_hash` where the flight stopped; 0 for a seed never flown.
var state_hash: int = 0
## Robots the level spawned that were no longer alive where the flight stopped.
var robots_destroyed: int = 0
## Whether the flight stopped because the ship's hull reached zero.
var destroyed: bool = false
## Robots alive and awake where the flight stopped (#534).
var awake: int = 0
## The ship's hull where the flight stopped; the run sweep compares it
## between a plain and a fitted ship (#1091, CRW-3).
var hull: float = 0.0


func line() -> String:
	return "seed %d: %s at tick %d: %s" % [level_seed, outcome, tick, reason]


## Where the flight ended, in full, so two flights of one seed can be
## compared without flying a whole sweep twice (#1483, ARC-2).
func describe() -> String:
	return "seed %d: %s tick %d hash %d hull %.3f robots destroyed %d awake %d" % [level_seed,
			outcome, tick, state_hash, hull, robots_destroyed, awake]
