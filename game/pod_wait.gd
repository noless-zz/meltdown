class_name PodWait
extends RefCounted

## What a lost co-op pilot waits for. Either their escape pod waits for a tow
## (#2392, COOP-3): the ship is lost, its pod floats or rides in tow, and a
## teammate is still flying who can bring it to the repair point. Or there is no
## pod, as a ship leaves one a level, and they wait for the team to end the level
## (#2998, COOP-4). Read from the session's sims, never written (MP-2). It sits
## beside `main.gd`, like `DestroyedWiring`, which asks it each frame, because it
## reads `core/` state that `xr/` is handed only as plain values.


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


## True while the co-op level `session` flies goes on: a lost pilot stays with
## the team until it ends. Always false for one ship alone.
static func team_flies(session: LocalSession) -> bool:
	return session.sim.ships.size() > 1 and agreed(session).outcome() == ExitRule.Outcome.RUNNING


## True once `session`'s level is escaped, for the escape screen.
static func escaped(session: LocalSession) -> bool:
	return agreed(session).outcome() == ExitRule.Outcome.ESCAPED


## The sim the end screens read: the one every headset agrees on in a co-op
## game, else the session's own. In co-op `session.sim` is flown ahead by guess,
## and the host can take a loss or an escape in it back (#3025); the end of a
## level is also banked from the agreed one (`CoopFlight.bank`).
static func agreed(session: LocalSession) -> Sim:
	return session.hosted.client.sim if session.hosted != null and session.hosted.client != null else session.sim


## The hull of `session`'s own ship as the end screens read it: in co-op the
## agreed game's, else the copy the view draws.
static func agreed_hull(session: LocalSession) -> float:
	var sim: Sim = agreed(session)
	return session.current_ship().hull if sim == session.sim else sim.ships[session.own_ship].hull
