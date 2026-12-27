class_name RunAbandon
extends RefCounted

## The one call the menu's "Return to base" row makes once the view is black
## (#1246, RUN-1, RUN-7, CRW-2), and that the `abandon_run` acceptance step
## makes too, so both judge the same path.
##
## The run ends through `RunLevelEnd.abandon`, the run-end path a destroyed ship
## takes, then the new run's first level is loaded behind the dark view and the
## hub opens on it exactly as at a normal start (`StartChoice.open_hub`): the
## ship is held, and the hub's launch fades the view in. Nothing here writes
## simulation state: the session is replaced through `main.gd`'s
## `restart_level` (MP-2, ARC-3). It sits beside `main.gd` because it reads the
## run and the hub.
##
## In a co-op level the row leaves the co-op game instead (#3001, MP-8), and the
## solo run waiting at the base is never touched, whatever its source: `leave_coop`
## only gives the flight its reason to end, and `LevelChange.due` brings the pilot
## home on that same frame, as after a lost host. It works the same while the
## team chooses its next shaft (#3110): the escape before is then banked on the way
## home, once, and the run counts as neither won nor lost (`CoopRunStats`).

## What the pilot who left reads at the Co-op station (`CoopFlight.end_reason`).
const LEFT_REASON: String = "you left the team"
const ENDED_REASON: String = "you ended the game for everyone"


## Whether `level_start` flies one of its run's levels now: the only time the
## row is shown. Not in the hub, the test tunnel, a single level started from
## the Level entry or the flight test, which fly no run or another source. Nor in
## a co-op level, which can have the waiting run's very source (#3001).
static func flying_run(level_start: LevelStart) -> bool:
	if level_start == null or level_start.run == null or not level_start.run.active():
		return false
	if level_start.coop_flown != null:
		return false
	return level_start.source == level_start.run.level_source()


## Abandons the run `level_start` flies and opens `hub` on the next one.
## `restart` is `main.gd`'s `restart_level`, called with `moved_on` true since
## the run has already moved on. False, changing nothing, when no run flies.
static func abandon(level_start: LevelStart, hub: HubWiring, destroyed: DestroyedWiring,
		restart: Callable) -> bool:
	if not flying_run(level_start) or not RunLevelEnd.abandon(level_start.run):
		return false
	level_start.source = level_start.run.level_source()
	if restart.is_valid():
		restart.call(true)
	if hub != null and destroyed != null:
		StartChoice.open_hub(hub, level_start, destroyed)
	return true


## The co-op level `level_start` flies while the row can leave it, or null: once
## the agreed level has ended its end screen leads on, and what it banks counts,
## until this pilot has pressed on to the shaft choice.
static func coop_to_leave(level_start: LevelStart) -> CoopFlight:
	var flight: CoopFlight = level_start.coop_flown if level_start != null else null
	if flight == null or flight.end_reason != "":
		return null
	if choosing_shaft(flight):
		return flight
	var agreed: Sim = flight.agreed_sim()
	return flight if agreed == null or agreed.outcome() == ExitRule.Outcome.RUNNING else null


## Whether `flight`'s team chooses the shaft after its level and this pilot's panel
## is open for it: not once a pick was taken, as the next level then starts.
static func choosing_shaft(flight: CoopFlight) -> bool:
	return flight != null and flight.coop_run != null and flight.coop_run.awaits_choice()


## Leaves the co-op level `flight`: a host ends the game for everyone, a joiner
## can rejoin while the host keeps the ship (`CoopRejoin`). False, changing
## nothing, when `level_start` no longer flies it or it has ended by itself.
static func leave_coop(level_start: LevelStart, flight: CoopFlight) -> bool:
	if flight == null or coop_to_leave(level_start) != flight:
		return false
	flight.end_reason = ENDED_REASON if flight.is_host() else LEFT_REASON
	return true
