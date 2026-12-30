class_name CoopRunCatchUp
extends RefCounted

## Where a co-op team's run stands, for the run's door (`CoopRunDoor`), and a
## dropped player's run brought up to it (#2963, RUN-1, MP-8, MP-2). The team
## may have flown on while the player was away: their own `CoopRun` then still
## stands on the level they dropped from, and would build the wrong level. The
## door names the level flown now and the shafts chosen into it and every
## level before; `take` moves the run on through those shafts, exactly as the
## host's run went, so the seed, depth and shaft terms are the host's. It sits
## beside `main.gd` with `CoopRun`, and writes no simulation state.


## The door's RUN_AT for `flight`, the host's flight of a level whose game has
## just opened: the level's index, the shafts chosen into it and before, its
## seed and the game's port.
static func where(flight: CoopFlight) -> PackedByteArray:
	var shafts: Array[String] = []
	var run: CoopRun = flight.coop_run
	for index: int in flight.level_index + 1:
		var chosen: bool = run != null and run.state != null and index < run.state.chosen.size()
		shafts.append(run.state.chosen[index] if chosen else "")
	return CoopRunDoorMessages.encode_run_at(flight.level_index, shafts, flight.level_seed, flight.coop.port())


## Moves `run` on to the door's `answer` (RUN_AT): its level index, the shafts
## chosen up to it and that level's seed, so the run starts that level as the
## host's did. Returns "" or why not; on a problem the run may have moved part
## of the way and is not flown.
static func take(run: CoopRun, answer: Dictionary) -> String:
	var level: int = answer["level_index"]
	var shafts: Array[String] = answer["shafts"]
	if run == null or not run.active():
		return "this headset holds no run to follow the team's with"
	var state: RunState = run.state
	if level >= state.plan.level_count() or level < state.level_index or shafts.size() != level + 1:
		return "the team flies level index %d, this run stands at %d of %d" % [level, state.level_index,
			state.plan.level_count()]
	for index: int in mini(state.level_index + 1, shafts.size()):
		if state.chosen[index] != "" and state.chosen[index] != shafts[index]:
			return "the team took shaft %s into level index %d, this run %s" % [shafts[index], index,
				state.chosen[index]]
	while state.level_index < level or state.needs_choice():
		if state.needs_choice():
			if not state.choose(shafts[state.level_index]):
				return "the team took shaft %s, which this run does not offer: %s" % [shafts[state.level_index],
					state.offer()]
		elif state.advance().is_empty() and state.error != "":
			return "the run would not move on: %s" % state.error
	if state.current_level_seed() != int(answer["level_seed"]):
		return "the team flies seed %d, this run seed %d" % [answer["level_seed"], state.current_level_seed()]
	run.begin_level()
	return ""
