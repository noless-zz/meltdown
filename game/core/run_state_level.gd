class_name RunStateLevel
extends RefCounted

## The fields of a `RunState` and the read-only questions about its current
## level and shafts (RUN-1, RUN-8, #2124). Separate so `run_state.gd` stays
## under the line limit as kept rolls (LOT-5) and co-op state (COOP-4) land
## there: what changes a run (building, choosing, carrying, advancing, losing,
## resuming, hashing) stays in `RunState`, which extends this.

## Names no shaft for the first level: it is flown on the plan's own seed with
## no risk or reward, as before #1837. Not a valid kind id, so no shaft has it.
const NO_FIRST_SHAFT: String = "-"

## The plan this run follows.
var plan: RunPlan
## 0-based index of the current level; after a win, the last level's index.
var level_index: int = 0
## Escaped the last level.
var won: bool = false
## The ship was destroyed; the run is over (RUN-7).
var lost: bool = false
## The shafts offered between levels; null for a run without a choice.
var shafts: ShaftOffer = null
## The shaft chosen into each level, by level index; "" for levels not reached
## or not chosen yet, and for a first level built with `NO_FIRST_SHAFT`.
var chosen: Array[String] = []
## Components picked up on the current level and not banked yet, by kind id.
var carried: Dictionary[String, int] = {}
## Components this run has handed over for banking, summed over escaped levels.
var banked: Dictionary[String, int] = {}
## The known component kinds; null leaves kind ids unchecked.
var components: ComponentList = null
## Why the last `carry` or `advance` refused; empty after one that worked.
var error: String = ""


## The shafts offered for the first level (#1837); empty without shafts.
func first_offer() -> Array[String]:
	if shafts == null:
		var none: Array[String] = []
		return none
	return plan.first_offer(shafts)


## The shaft the first level is flown through; "" for none.
func first_shaft() -> String:
	return chosen[0] if not chosen.is_empty() else ""


func is_over() -> bool:
	return won or lost


## 1-based depth of the current level.
func current_depth() -> int:
	return plan.depth(level_index)


## Generator seed of the current level: through the chosen shaft once there is
## one, otherwise the plan's seed.
func current_level_seed() -> int:
	var kind: String = current_shaft()
	if kind != "":
		return plan.level_seed_through(level_index, shafts, kind)
	return plan.level_seed(level_index)


## Drop stream of the current level (`RunPlan.drop_seed`, #1697).
func current_drop_seed() -> int:
	return plan.drop_seed(level_index)


## The shaft chosen into the current level; "" for none.
func current_shaft() -> String:
	if level_index >= chosen.size():
		return ""
	return chosen[level_index]


## Robot count and alarm multipliers of the current level's shaft; both 1.0
## without one.
func current_risk() -> Dictionary:
	var kind: String = current_shaft()
	if kind == "":
		return {"robot_count": 1.0, "alarm": 1.0}
	return shafts.risks[kind]


## Component tier 1..3 weights of the current level's shaft; empty without one.
func current_reward() -> Array[float]:
	var kind: String = current_shaft()
	if kind == "":
		return []
	return shafts.rewards[kind]


## The run has escaped into a level it has not yet chosen a shaft for.
func needs_choice() -> bool:
	return shafts != null and not is_over() and level_index > 0 and current_shaft() == ""


## The shafts to choose from now; empty unless `needs_choice`.
func offer() -> Array[String]:
	if not needs_choice():
		return []
	return plan.offer_after(level_index - 1, shafts)


## The shafts chosen so far, in order from the one into depth 2, for a save
## (RUN-8, #1029). It stops at the first level without a choice: the current
## level while its choice is due, or every level of a run resumed from a save
## that kept no choices, which then stays a run without recorded choices.
func chosen_so_far() -> Array[String]:
	var kinds: Array[String] = []
	for index: int in range(1, mini(level_index + 1, chosen.size())):
		if chosen[index] == "":
			break
		kinds.append(chosen[index])
	return kinds
