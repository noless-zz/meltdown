extends RefCounted

## Where two pilots see each other over a level at 150 ms one way and 2% loss
## (#2964, MP-10, MP-6): beside their own ship when the two bump, gliding over the
## host's corrections, inside the level, and never lost on a guess. Judged only on
## what the session hands the view, so it can be run on code that draws the
## agreed game's place.

const NetSoakOthers := preload("res://tests/net_soak_others.gd")
const NetSoakLevel := preload("res://tests/net_soak_level.gd")
## A short level in which the bots bump twelve times.
const LEVEL_SEED: int = 205
const LINK_SEED: int = 7
const LATENCY_MSEC: int = 150
const LOSS: float = 0.02
const PLAYERS: int = 2
## About twice the frames the level takes.
const MAX_FRAMES: int = 16000
## The issue's numbers. Two ships that touch are 2 m apart.
const DRAWN_WITHIN_M: float = 3.0
const SHARE: float = 0.9
## Fewer bumps than this show nothing.
const FEWEST_BUMPS: int = 5
const WALL_MARGIN_M: float = 0.85


func test_a_teammate_is_drawn_where_the_own_ship_bumps_into_them() -> String:
	var soak: NetSoakOthers = NetSoakOthers.new(LEVEL_SEED, LINK_SEED, LATENCY_MSEC, LOSS, true, 0, true)
	var level: NetSoakLevel = NetSoakLevel.new(LEVEL_SEED, PLAYERS)
	soak.players = PLAYERS
	soak.start_together = true
	soak.level = level
	var problem: String = soak.start(MAX_FRAMES)
	if problem.is_empty() and not soak.run_until(level.ended, MAX_FRAMES):
		problem = soak.error if not soak.error.is_empty() else "the level did not end in %d frames" % MAX_FRAMES
	if problem.is_empty():
		problem = soak.check()
	var bumps: PackedFloat32Array = []
	for seen: NetSoakOthers.WatchingClient in soak.watching:
		bumps.append_array(seen.bumps)
	if problem.is_empty():
		problem = _judge_bumps(bumps)
	for seen: NetSoakOthers.WatchingClient in soak.watching:
		if problem.is_empty():
			problem = _judge(seen)
			if not problem.is_empty():
				problem = "ship %d: %s" % [seen.client.own_ship, problem]
	soak.stop()
	return problem


static func _judge_bumps(bumps: PackedFloat32Array) -> String:
	if bumps.size() < FEWEST_BUMPS:
		return "only %d bumps, so nothing was shown" % bumps.size()
	var near: int = 0
	for metres: float in bumps:
		near += 1 if metres <= DRAWN_WITHIN_M else 0
	print("  %d of %d bumps drew the teammate within %.0f m" % [near, bumps.size(), DRAWN_WITHIN_M])
	return "" if near >= SHARE * bumps.size() else "at the bumps the teammate was drawn %s m away" % [bumps]


## Every tick one pilot was shown of the other.
static func _judge(seen: NetSoakOthers.WatchingClient) -> String:
	if seen.guessed_lost_at >= 0:
		return "tick %d shows a hull or an escape the agreed game does not hold" % seen.guessed_lost_at
	var walls: BoxUnion = seen.sim().walls
	var most: float = OtherShipGlide.DEFAULTS["near_step_m"]
	var most_deg: float = OtherShipGlide.DEFAULTS["max_turn_deg"]
	var gliding: int = 0
	for tick: int in seen.beyond.size():
		if not walls.holds(seen.drawn[tick], WALL_MARGIN_M):
			return "tick %d draws the ship at %s, in or at a wall" % [tick, seen.drawn[tick]]
		if seen.beyond[tick] > most + 0.002 and not seen.jumps.has(tick):
			return "tick %d moved the drawn ship %.3f m beyond its own motion" % [tick, seen.beyond[tick]]
		if seen.turned[tick] > most_deg + 0.05 and not seen.settled.has(tick):
			return "tick %d turned the drawn ship %.2f degrees beyond its own turning" % [tick, seen.turned[tick]]
		gliding += 1 if seen.off[tick] > 0.05 else 0
	return "" if gliding >= 30 else "only %d ticks showed a correction being taken" % gliding
