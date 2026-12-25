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
## the team until it ends. Read from the agreed game, so a guess that the last
## ship is lost never offers the press home. Always false for one ship alone.
static func team_flies(session: LocalSession) -> bool:
	return session.sim.ships.size() > 1 and _agreed(session).outcome() == ExitRule.Outcome.RUNNING


## True once `session`'s level is escaped, for the escape screen. A lost pilot
## gets there from the lost screen, and a guess taken back would throw them back
## to it, so for them the agreed game must say so too.
static func escaped(session: LocalSession) -> bool:
	return session.sim.outcome() == ExitRule.Outcome.ESCAPED and (session.current_ship().hull > 0.0
		or _agreed(session).outcome() == ExitRule.Outcome.ESCAPED)


## The sim every headset agrees on in a co-op game, else the session's own.
static func _agreed(session: LocalSession) -> Sim:
	return session.hosted.client.sim if session.hosted != null and session.hosted.client != null else session.sim
