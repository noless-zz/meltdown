extends RefCounted

## The `hold_fire` check (#3098, CMB-3, GEN-3, ARC-2, DEV-6, decision record
## 0005), lane-a's file under `acceptance/checks/`. On a run step that flies its
## run's first level with the run's rules on:
##
##     {"id": "components_bank", "run": 12345, "replay": "res://...",
##      "checks": ["final_hash", "outcome", "hold_fire", "components_bank"], ...}
##
## The level the scene flew must carry the shipped `HoldFire` rule, in its sim and
## in its replay. The check then flies the replay's first seconds again on a sim
## of its own: no robot may have a shot in the air before the time is over, or
## before a ship hit a robot. The scene is left as it was, so it may stand
## before a check that moves the scene on.

const CHECK: String = "hold_fire"


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	if not runner.flown():
		return [AcceptanceReport.RESULT_FAIL, "no replay was flown"]
	return judge(runner.main.get("session") as LocalSession, measurements)


## [result, why] for the level `session` flew.
static func judge(session: LocalSession, measurements: Dictionary) -> Array:
	var shipped: HoldFire = RunLevelRules.read_hold_fire(RunLevelRules.HOLD_FIRE_FILE)
	if shipped == null:
		return [AcceptanceReport.RESULT_FAIL, "%s was refused" % RunLevelRules.HOLD_FIRE_FILE]
	if session.sim.rules.hold_fire == null or session.replay.hold_fire == null:
		return [AcceptanceReport.RESULT_FAIL, "the run's level flew without the hold fire rule"]
	var flown: HoldFire = session.replay.hold_fire
	measurements["hold_fire_seconds"] = flown.seconds
	if flown.seconds != shipped.seconds or session.sim.rules.hold_fire.seconds != shipped.seconds:
		return [AcceptanceReport.RESULT_FAIL, "the level held fire for %s s, the file says %s" % [
			flown.seconds, shipped.seconds]]
	# `Replay.run` with no frames is the sim set up from the header, before its
	# first tick; the recorded inputs are stepped here.
	var again: Replay = Replay.from_text(session.replay.to_text())
	var frames: Array[Array] = again.frames
	again.frames = []
	var sim: Sim = again.run()
	if sim == null:
		return [AcceptanceReport.RESULT_FAIL, "the replay could not start: %s" % again.run_error]
	for index: int in mini(flown.ticks(), frames.size()):
		var inputs: Array[ShipInput] = []
		inputs.assign(frames[index])
		sim.step(inputs)
		if sim.fire_drawn_by != 0:
			break
		for shot: Projectile in sim.projectiles:
			if shot.is_robot_owned():
				return [AcceptanceReport.RESULT_FAIL, "a robot shot at tick %d, before %d" % [index, flown.ticks()]]
	return [AcceptanceReport.RESULT_PASS, "no robot shot in the first %s s" % flown.seconds]
