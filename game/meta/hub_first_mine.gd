class_name HubFirstMine
extends RefCounted

## The hangar door's first-mine pick (#1920, part 2 of #1837; RUN-1, CRF-7,
## CRW-2, MP-2). The owner: the first mine is a real choice at the door, from
## three random shafts, and launching without a pick takes one of the three at
## random from the run's seed.
##
## It holds the three shafts the run offers for its first level
## (`RunState.first_offer`), the one its seed takes with none picked
## (`RunState.first_shaft` of a run started with ""), and the pilot's pick.
## Each press steps the pick: none, then each offered shaft in offer order,
## then none again. It is hub view state like `HubModel.launch_asking`: never
## saved, and it changes no run. Launching hands `pick` to the run start
## (`HubLaunch.hand_first`), which builds the first level through it.
##
## An empty offer (no run is ready at its first level, as after a suspend,
## when Launch starts a run with a seed not yet picked) leaves the first mine
## read only, as the door showed it before.

const ACTION: String = "first_mine"

## The first level's offer, in offer order; empty when none can be picked.
var offer: Array[String] = []
## The shaft the run's seed takes when nothing is picked.
var seeded: String = ""
## The pilot's pick, or "" for none.
var pick: String = ""
## Launch was pressed with nothing picked: the door now names `seeded` (#1920 criterion 3).
var revealed: bool = false


## The pick for `state`, a run at its first level with a shaft offer; an
## empty one for no run, a run past its first level or one without shafts.
static func of(state: RunState) -> HubFirstMine:
	var made: HubFirstMine = HubFirstMine.new()
	if state == null or state.level_index != 0 or state.first_offer().is_empty():
		return made
	made.offer = state.first_offer()
	made.seeded = state.first_shaft() if made.offer.has(state.first_shaft()) else ""
	if made.seeded == "":
		made.offer = []  # Started on a shaft not offered or none: nothing to choose between.
	return made


## Whether the pilot can pick here.
func can_pick() -> bool:
	return not offer.is_empty()


## Steps the pick to the next offered shaft, past the last back to none.
func step() -> void:
	if not can_pick():
		return
	var at: int = offer.find(pick)
	pick = offer[at + 1] if at + 1 < offer.size() else ""
	revealed = false


## Picks offered shaft `kind` straight away (a door card, #2546); "" or a
## shaft not offered leaves nothing picked, so the run's seed takes one.
func choose(kind: String) -> void:
	if not can_pick():
		return
	pick = kind if offer.has(kind) else ""
	revealed = false


## Launch was pressed: with nothing picked, the door names the seeded shaft.
func reveal() -> void:
	revealed = can_pick() and pick == ""


## The shaft the door names now: the pick, the seeded one once revealed, or "".
func shown() -> String:
	if pick != "":
		return pick
	return seeded if revealed else ""
