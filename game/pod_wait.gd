class_name PodWait
extends RefCounted

## Whether the local pilot's co-op escape pod waits for a tow (#2392, COOP-3):
## the ship is lost, its pod floats or rides in tow, and a teammate is still
## flying who can bring it to the repair point. Read from the session's sim,
## never written (MP-2). Beside `main.gd`, like `DestroyedWiring`, which asks
## it each frame, because it reads `core/` state that `xr/` is handed only as
## plain values.


## True while `own`'s pod in `sim` can still be towed home.
static func waiting(sim: Sim, own: int) -> bool:
	if sim == null or sim.pods == null or sim.ships.size() < 2:
		return false
	var has_pod: bool = false
	for pod: EscapePod in sim.pods.pods:
		has_pod = has_pod or pod.owner == own
	if not has_pod:
		return false
	for i: int in sim.ships.size():
		if i != own and not sim.ships[i].is_destroyed() and not sim.ships[i].escaped:
			return true
	return false
