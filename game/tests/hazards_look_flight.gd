extends RefCounted

## The flight of `hazards_look.replay` (#2605, RUN-4, GFX-2, DEV-6): the m3 fire
## step's seed and its bot's inputs up to the tick the reactor dies, then no
## input at all until a rock, a blast door, a fire and a cave-in slab have all
## come down. It flew the door step's seed 506 until #2714, which has no slab.
##
## No replay the suites already fly ends with one of each down: the bots are out
## before. It must end before any escape too, as the escape fades the view out,
## so the ship hovers where it killed the reactor. The level is the generator's
## own, so the pictures show hazards where a player meets them.

## Seed 29's: unlike the door step's seed 506, its level has a cave-in slab too (#2714).
const DOOR_STEP: String = "bot_generated_fire_escape"
const DOOR_REPLAY: String = "res://acceptance/replays/bot_generated_fire_escape.replay"
const SeedPick := preload("res://tests/m3_seed_pick.gd")
const Pose := preload("res://acceptance/acceptance_hazard_pose.gd")
## Flown on after the last of the three is down, so the dust has settled.
const SETTLE_TICKS: int = 120


## {"seed", "replay" (inputs only, with its hash), "level_hash", "session"}, or
## {"error"} when the door step's seed no longer drops one of each kind.
static func record() -> Dictionary:
	var step: AcceptanceStep = SeedPick.find_step(DOOR_STEP)
	if step == null:
		return {"error": "m3 has no step %s" % DOOR_STEP}
	var flown: Replay = Replay.load_file(DOOR_REPLAY)
	if flown.error != "":
		return {"error": flown.error}
	var first: LocalSession = fly(step.level_seed, flown, true)
	if not first.sim.reactor.destroyed:
		return {"error": "seed %d: the reactor never died" % step.level_seed}
	var wait: int = ticks_until_all(first.sim.debris)
	if wait < 0:
		return {"error": "seed %d does not plan a rock, a door, a fire and a cave-in slab" % step.level_seed}
	var inputs: Replay = Replay.new(flown.run_seed, 1)
	inputs.frames = flown.frames.slice(0, first.sim.tick)
	for tick: int in wait + SETTLE_TICKS:
		inputs.frames.append([ShipInput.new()])
	var session: LocalSession = fly(step.level_seed, inputs, false)
	inputs.expected_hash = session.sim.state_hash()
	return {"seed": step.level_seed, "replay": inputs, "session": session,
		"level_hash": AcceptanceStepLevel.level_hash(session.replay)}


## `replay`'s inputs flown on seed `level_seed` as the step flies them, to the
## end or only until the reactor dies.
static func fly(level_seed: int, replay: Replay, until_dead: bool) -> LocalSession:
	var session: LocalSession = LocalSession.for_level(SeedLevel.load_level(level_seed), replay.run_seed,
		ReplayInputSource.new(replay), LocalSession.load_tuning(AcceptanceStepLevel.SHIP_FILE))
	while session.sim.tick < replay.frames.size() and not (until_dead and session.sim.reactor.destroyed):
		session.advance(ShipState.TICK_DT)
	return session


## Ticks after the reactor's death until the first of each kind is down, or -1.
static func ticks_until_all(debris: MeltdownDebris) -> int:
	var first: Dictionary[String, int] = {}
	for index: int in debris.size():
		if debris.is_skipped(index):
			continue
		var kind: String = Pose.kind_of(debris.is_box(index), debris.is_fire(index), debris.is_cavein(index))
		first[kind] = mini(int(first.get(kind, debris.after_ticks[index])), debris.after_ticks[index])
	return first.values().max() if first.size() == Pose.KINDS.size() else -1
