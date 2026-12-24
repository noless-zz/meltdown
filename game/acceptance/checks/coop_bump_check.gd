extends RefCounted

## The `coop_bump` acceptance check (#2743, FLT-3, MP-1, MP-2): the m5 step's
## headset hosted `m5_bump.replay`, in which its ship and a bot player's fly
## head-on into each other. Both were hit and neither passed through, on the
## host's sim and in what the player's own headset predicts, with no desync.
##
## The replay flies in open space with no robots, so a ship with less shield
## than it can hold was hit by the other ship: there is nothing else to hit.

const CHECK: String = "coop_bump"
## Rounding room, metres, for ships left touching.
const TOUCH_SLACK_M: float = 0.001


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _coop_bump}


static func _coop_bump(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	if not runner.flown():
		return [AcceptanceReport.RESULT_FAIL, "the step's replay was not flown"]
	var session: LocalSession = runner.main.get("session") as LocalSession
	var coop: HostedCoop = session.hosted if session != null else null
	if coop == null:
		return [AcceptanceReport.RESULT_FAIL, "the headset did not host the game (see the log)"]
	var found: PackedStringArray = PackedStringArray()
	if coop.problems() != "":
		found.append(coop.problems())
	if coop.client.hash_checks == 0:
		found.append("the player's sim was never checked against the host's")
	for side: Array in [["host", coop.host.sim], ["player", coop.sim()]]:
		var problem: String = judge(side[1], measurements, side[0])
		if problem != "":
			found.append("%s: %s" % [side[0], problem])
	measurements["hash_checks"] = coop.client.hash_checks
	measurements["largest_correction_m"] = snappedf(coop.client.prediction.largest_correction_m, 0.001)
	if not found.is_empty():
		return [AcceptanceReport.RESULT_FAIL, "; ".join(found)]
	return [AcceptanceReport.RESULT_PASS, "both ships were hit and bounced back, %.1f m apart at tick %d; own ship corrected by %.3f m at most" % [
		measurements["host_gap_m"], coop.host.sim.tick, coop.client.prediction.largest_correction_m]]


## "" when ships 0 and 1 of `sim` were both hit and each is on the side it came
## from, or what is wrong; adds the numbers to `measurements` under `side`.
static func judge(sim: Sim, measurements: Dictionary, side: String) -> String:
	if sim == null or sim.ships.size() != 2:
		return "the game does not fly two ships"
	if sim.walls != null or not sim.robots.is_empty() or sim.reactor != null:
		return "there is something other than a ship to hit"
	var found: PackedStringArray = PackedStringArray()
	for index: int in sim.ships.size():
		var ship: ShipState = sim.ships[index]
		var lost: float = ship.max_shield - ship.shield + ship.max_hull - ship.hull
		measurements["%s_ship_%d_lost" % [side, index]] = snappedf(lost, 0.1)
		if lost <= 0.0:
			found.append("ship %d was not hit" % index)
	var from_other: Vector3 = sim.start_positions[0] - sim.start_positions[1]
	var apart: Vector3 = sim.ships[0].position - sim.ships[1].position
	var gap: float = apart.length() - sim.ships[0].radius - sim.ships[1].radius
	measurements["%s_gap_m" % side] = snappedf(gap, 0.001)
	if gap < -TOUCH_SLACK_M:
		found.append("the ships ended %.3f m inside each other" % -gap)
	if apart.dot(from_other) <= 0.0:
		found.append("the ships passed through each other")
	return "; ".join(found)
