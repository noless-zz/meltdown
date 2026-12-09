class_name DevMenuMineEntries
extends RefCounted

## The helpers behind the dev menu's Mine section (#1301, #2034): Level,
## Restart level and Flight test (`DevMenuRestart`, which owns the fade) and
## Return to base (#1246). Split from `DevMenuWiring` so a new mine entry adds
## its helper here. Each flies again through `main.gd`'s `restart_level`
## behind a fade; nothing here writes simulation state (MP-2, CMF-8).

var restarts: DevMenuRestart = DevMenuRestart.new()
var back_to_base: DevMenuReturn = DevMenuReturn.new()
## This section's helpers, in the order `DevMenuWiring` lists them.
var entries: Array[DevMenuEntry] = [restarts, back_to_base]


## What the entries fly and where they return to, from `DevMenuWiring.attach`.
func attach(rig: Node3D, level_start: LevelStart, restart: Callable, flight_test: FlightTestWiring,
		destroyed: DestroyedWiring, hub_open: Callable) -> void:
	restarts.level_start = level_start
	restarts.restart = restart
	restarts.flight_test = flight_test
	restarts.rig = rig
	back_to_base.wire(level_start, restart, destroyed, hub_open)


## Once a frame: runs the fades. A level picked before the hub opened must
## not fly behind it, so an open hub cancels the pending restart.
func advance(now: float, hub_open: bool) -> void:
	if hub_open:
		restarts.cancel()
	restarts.advance(now)
	back_to_base.advance(now)


## The fade's opacity, whichever of the two fades runs.
func alpha() -> float:
	return maxf(restarts.alpha, back_to_base.alpha)
