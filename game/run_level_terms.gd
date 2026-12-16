class_name RunLevelTerms
extends RefCounted

## What the current level of a `RunWiring` is flown with: its drops' tier
## weights, robot and alarm scales, drop seed and the crew's bonus. Split out
## of `run_wiring.gd` (#2491, DEV-1) to keep it well under 300 lines; these
## only read the run handed in, so the run's state stays in `RunWiring`.


## The tier weights the current level's drops roll with (#1000, CRF-7): the
## chosen shaft's `reward.tier_weights` (the first level's too since #1837), or
## empty for a run without shafts, or no run.
static func level_reward(run: RunWiring) -> Array[float]:
	return run.state.current_reward() if run.active() else ([] as Array[float])


## The robot count scale the current level is built with (#1011, RUN-1, GEN-2):
## the chosen shaft's `risk.robot_count` (the first level's too since #1837),
## or 1.0 for a run without shafts, or no run.
static func level_robot_scale(run: RunWiring) -> float:
	return float(run.state.current_risk()["robot_count"]) if run.active() else 1.0


## The alarm multiplier the current level's alarm rises by (#1342, RUN-6): the
## chosen shaft's `risk.alarm` (the first level's too since #1837), or 1.0
## for a run without shafts, or no run.
static func level_alarm_scale(run: RunWiring) -> float:
	return float(run.state.current_risk()["alarm"]) if run.active() else 1.0


## The sim `run_seed` the current level's session is built with (#1697,
## CRF-1, ARC-2): the level's own drop stream (`RunPlan.drop_seed`), so the
## same spawn number rolls different drops on different levels. Without a run,
## `LevelStart.SINGLE_LEVEL_SEED`.
static func level_drop_seed(run: RunWiring) -> int:
	return run.state.current_drop_seed() if run.active() else LevelStart.SINGLE_LEVEL_SEED


## The crew's salvage slots and seconds before meltdown for the run's levels
## (#1386, CRW-1, CRW-3): `profile`'s crew summed and capped by `roles`. A crew
## that cannot be read adds nothing; `RunShip` already notes why.
static func crew_bonus(run: RunWiring) -> CrewBonus:
	return CrewBenefits.bonus(CrewBenefits.totals(run.profile, run.roles))
