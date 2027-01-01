extends RefCounted

## Where two pilots see each other over a level at 150 ms one way and 2% loss
## (#2964, MP-10, MP-6): beside their own ship when the two bump, gliding over the
## host's corrections, inside the level, and never lost on a guess. Judged only on
## what the session hands the view, so it can be run on code that draws the
## agreed game's place.

const NetSoakOthers := preload("res://tests/net_soak_others.gd")
const NetSoakLevel := preload("res://tests/net_soak_level.gd")
## A short level in which the bots bump often. It was seed 205 until #3159 gave
## that level 10 robots for two ships where it had 5. Any level with enough bumps
## will do: a wall that bends a glide no longer fails one (#3257).
const LEVEL_SEED: int = 200
const LINK_SEED: int = 7
## Of level seeds 20, 22, 139 and 200 to 230 with link seeds 7, 11 and 13, the
## flight that drew a teammate furthest off at a bump: 8.1 m before #3131. Since
## #3159 the level has other robots: without #3131 it is 5.7 m, still too far.
const WORST_LEVEL_SEED: int = 214
const WORST_LINK_SEED: int = 11
const LATENCY_MSEC: int = 150
const LOSS: float = 0.02
const PLAYERS: int = 2
## About twice the frames the level takes.
const MAX_FRAMES: int = 16000
## The issue's numbers. Two ships that touch are 2 m apart.
const DRAWN_WITHIN_M: float = 3.0
const SHARE: float = 0.9
## No bump is drawn further off than this (#3131).
const FURTHEST_M: float = 5.0
## Fewer bumps than this show nothing.
const FEWEST_BUMPS: int = 5
const WALL_MARGIN_M: float = 0.85
## Rounding allowed on top of the glide's step.
const STEP_SLACK_M: float = 0.002


func test_a_teammate_is_drawn_where_the_own_ship_bumps_into_them() -> String:
	return _fly(LEVEL_SEED, LINK_SEED, SHARE)


## More of this flight's bumps are hard to guess than most: over all the flights
## 95% are within 3 m, here 12 of 14, so only the furthest is judged.
func test_no_bump_is_drawn_far_off_on_the_worst_level_found() -> String:
	return _fly(WORST_LEVEL_SEED, WORST_LINK_SEED, 0.0)


## A wall that bends a glide may draw the ship further in a tick than the glide's step
## (#3257). The bend is taken out and nothing else: a step too long is still seen.
func test_a_wall_s_bend_is_told_from_a_step_too_long() -> String:
	var most: float = OtherShipGlide.DEFAULTS["near_step_m"] + STEP_SLACK_M
	var bent: Vector2 = _tick_along(18.5, 1.0)
	if bent.x <= most + 0.02:
		return "the wall bent nothing: %.3f m, so nothing was shown" % bent.x
	if bent.y > most:
		return "a right step of a glide that a wall bends was taken for %.3f m" % bent.y
	var free: Vector2 = _tick_along(0.0, 1.0)
	if free.x != free.y or free.y > most:
		return "away from a wall the step was taken for %.4f m, and the ship moved %.4f m" % [free.y, free.x]
	for x: float in [18.5, 0.0]:
		var long: Vector2 = _tick_along(x, 1.5)
		if absf(long.y - 1.5) > STEP_SLACK_M:
			return "at x %.1f a step of 1.5 m was taken for %.3f m" % [x, long.y]
	return ""


## One tick of a glide of at most `step` metres beside a wall at x 20, of a ship that
## flies towards the wall from `x` and is drawn 9.5 m back along it: how far the drawn
## ship moved beyond its own motion, and what of that is found to be the glide's step.
static func _tick_along(x: float, step: float) -> Vector2:
	var numbers: Dictionary[String, float] = OtherShipGlide.DEFAULTS.duplicate()
	numbers["near_step_m"] = step
	var walls: BoxUnion = BoxUnion.new([BoxBounds.new(Vector3.ONE * -20.0, Vector3.ONE * 20.0)])
	var room: BoxUnion = OtherShipGlide.room_in(walls, numbers["wall_margin_m"])
	var ship: ShipState = ShipState.new()
	ship.position = Vector3(x + 0.4, 0.0, 0.0)
	var glide: OtherShipGlide = OtherShipGlide.new(numbers)
	glide.place(ship)
	ship.position = Vector3(x, 9.5, 0.0)
	glide.correct(ship)
	var last: Vector3 = glide.position
	var goal_before: Vector3 = glide._place + glide._off_m
	var flown: Vector3 = Vector3(0.5, 0.0, 0.0)
	ship.position += flown
	glide.advance(ship, room, ship.position + Vector3(0.0, 5.0, 0.0))
	var bent: Vector3 = NetSoakOthers.WatchingClient.bend(room, glide._place + glide._off_m) \
			- NetSoakOthers.WatchingClient.bend(room, goal_before)
	var moved: Vector3 = glide.position - last
	return Vector2(moved.distance_to(flown), NetSoakOthers.WatchingClient.step_of(moved, flown, bent))


static func _fly(level_seed: int, link_seed: int, share: float) -> String:
	var soak: NetSoakOthers = NetSoakOthers.new(level_seed, link_seed, LATENCY_MSEC, LOSS, true, 0, true)
	var level: NetSoakLevel = NetSoakLevel.new(level_seed, PLAYERS)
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
		problem = _judge_bumps(bumps, share)
	for seen: NetSoakOthers.WatchingClient in soak.watching:
		if problem.is_empty():
			problem = _judge(seen)
			if not problem.is_empty():
				problem = "ship %d: %s" % [seen.client.own_ship, problem]
	soak.stop()
	return problem


static func _judge_bumps(bumps: PackedFloat32Array, share: float) -> String:
	if bumps.size() < FEWEST_BUMPS:
		return "only %d bumps, so nothing was shown" % bumps.size()
	var near: int = 0
	var furthest: float = 0.0
	for metres: float in bumps:
		near += 1 if metres <= DRAWN_WITHIN_M else 0
		furthest = maxf(furthest, metres)
	print("  %d of %d bumps drew the teammate within %.0f m, the furthest %.2f m" % [
			near, bumps.size(), DRAWN_WITHIN_M, furthest])
	return "" if near >= share * bumps.size() and furthest <= FURTHEST_M else "at the bumps the teammate was drawn %s m away" % [bumps]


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
		if seen.stepped[tick] > most + STEP_SLACK_M and not seen.jumps.has(tick):
			return "tick %d moved the drawn ship %.3f m beyond its own motion, %.3f m of it the glide's step" % [
					tick, seen.beyond[tick], seen.stepped[tick]]
		if seen.turned[tick] > most_deg + 0.05 and not seen.settled.has(tick):
			return "tick %d turned the drawn ship %.2f degrees beyond its own turning" % [tick, seen.turned[tick]]
		gliding += 1 if seen.off[tick] > 0.05 else 0
	return "" if gliding >= 30 else "only %d ticks showed a correction being taken" % gliding
