extends RefCounted

## The `coop_lost_pilot` acceptance check (#2998, COOP-3, COOP-4, CMF-8): the m5
## step's headset hosted `m5_lost_pilot.replay`, in which its own ship is lost
## twice while a bot player flies on. The second loss leaves no pod, so at the end
## of the flight, longer after it than the end screen's hold, the headset must
## still be in the level, dark, with the words that the team flies on and no
## restart prompt. The step's screenshots show the words with a pod and without.

const CHECK: String = "coop_lost_pilot"


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _coop_lost_pilot}


static func _coop_lost_pilot(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	if not runner.flown():
		return [AcceptanceReport.RESULT_FAIL, "the step's replay was not flown"]
	var session: LocalSession = runner.main.get("session") as LocalSession
	var coop: HostedCoop = session.hosted if session != null else null
	if coop == null:
		return [AcceptanceReport.RESULT_FAIL, "the headset did not host the game (see the log)"]
	return judge(coop.client.sim, coop.problems(), runner.main.get("destroyed") as DestroyedWiring, measurements)


## [result, message] for the agreed `sim` after the flight, the session's
## `problems` and the scene's end screens; adds what it read to `measurements`.
static func judge(sim: Sim, problems: String, screens: DestroyedWiring, measurements: Dictionary) -> Array:
	if screens == null or screens.screen == null:
		return [AcceptanceReport.RESULT_FAIL, "the scene has no lost screen"]
	var found: PackedStringArray = PackedStringArray()
	if problems != "":
		found.append(problems)
	if sim.pods == null or not sim.pods.ejected[0] or not sim.pods.pods.is_empty() or not sim.ships[0].is_destroyed():
		found.append("ship 0 was not lost a second time, with no pod")
	if sim.outcome() != ExitRule.Outcome.RUNNING:
		found.append("the level is over")
	var read: String = screens.screen.prompt_text() if screens.screen.prompt_visible() else ""
	measurements["words"] = read
	measurements["dark"] = screens.fade_alpha()
	measurements["lost_seconds"] = snappedf(screens.sequence.dark_seconds, 0.1)
	if screens.sequence.dark_seconds <= screens.sequence.hold_seconds:
		found.append("the flight ended before the end screen's hold")
	if screens.sequence.prompt_shown() or read != DestroyedScreen.TEAM_TEXT:
		found.append("the lost pilot reads \"%s\"" % read)
	if screens.fade_alpha() < 1.0:
		found.append("the view is only %.2f dark" % screens.fade_alpha())
	if not found.is_empty():
		return [AcceptanceReport.RESULT_FAIL, "; ".join(found)]
	return [AcceptanceReport.RESULT_PASS, "%s s after the last loss the pilot is with the team and reads \"%s\"" % [
		measurements["lost_seconds"], read]]
