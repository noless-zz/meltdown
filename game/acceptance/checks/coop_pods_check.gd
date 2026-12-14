extends RefCounted

## The `coop_pods` acceptance check (#2392 AC3, COOP-3, G5): the m5 step's
## headset hosted `m5_pods.replay` with a bot player in ship 1, the bot's ship
## was lost and left an escape pod, the player towed it to the repair point and
## the bot's ship came back there, on the host's sim, with no desync; and the
## pod, its tow line and the repair point were each drawn (`CoopPodView`). The
## step's screenshots show the pod ahead and then the repair ring.

const CHECK: String = "coop_pods"
## The ship whose pod the replay tows home.
const LOST_SHIP: int = 1


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _coop_pods}


static func _coop_pods(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	if not runner.flown():
		return [AcceptanceReport.RESULT_FAIL, "the step's replay was not flown"]
	var session: LocalSession = runner.main.get("session") as LocalSession
	var coop: HostedCoop = session.hosted if session != null else null
	if coop == null:
		return [AcceptanceReport.RESULT_FAIL, "the headset did not host the game (see the log)"]
	var view: CoopPodView = runner.main.get_node_or_null(CoopPodView.NODE_NAME) as CoopPodView
	return judge(coop.host.sim, coop.problems(), view, measurements)


## [result, message] for the host's `sim` after the flight, the session's
## `problems` and what `view` drew; adds the numbers to `measurements`.
static func judge(sim: Sim, problems: String, view: CoopPodView, measurements: Dictionary) -> Array:
	var found: PackedStringArray = PackedStringArray()
	if problems != "":
		found.append(problems)
	if sim == null or sim.pods == null or sim.ships.size() <= LOST_SHIP:
		return [AcceptanceReport.RESULT_FAIL, "the hosted game has no escape pods"]
	var ejected: bool = sim.pods.ejected[LOST_SHIP]
	var restored: bool = ejected and not sim.ships[LOST_SHIP].is_destroyed()
	measurements["pod_ejected"] = ejected
	measurements["ship_restored"] = restored
	measurements["host_ticks"] = sim.tick
	if not ejected:
		found.append("ship %d never left a pod" % LOST_SHIP)
	elif not restored:
		found.append("ship %d's pod was never towed home" % LOST_SHIP)
	if view == null:
		found.append("the scene has no %s" % CoopPodView.NODE_NAME)
	else:
		measurements["pods_drawn"] = view.most_pods_shown
		measurements["tow_drawn"] = view.tow_was_shown
		measurements["repair_point_drawn"] = view.repair_was_shown
		if view.most_pods_shown == 0 or not view.tow_was_shown or not view.repair_was_shown:
			found.append("drawn: %d pods, tow %s, repair point %s" % [view.most_pods_shown, view.tow_was_shown,
				view.repair_was_shown])
	if not found.is_empty():
		return [AcceptanceReport.RESULT_FAIL, "; ".join(found)]
	return [AcceptanceReport.RESULT_PASS, "ship %d's pod was towed home and the ship restored by tick %d; pod, tow and repair point drawn" % [
		LOST_SHIP, sim.tick]]
