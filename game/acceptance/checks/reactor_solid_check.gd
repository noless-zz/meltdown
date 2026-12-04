extends RefCounted

## The `reactor_solid` check (#1802, FLT-3, RUN-2, DEV-6, decision record
## 0005), lane-c's file under `acceptance/checks/`. In `suites/m6/ship.json`:
##
##     {"id": "reactor_solid", "replay": "res://acceptance/replays/reactor_solid.replay",
##      "checks": ["final_hash", "ship_alive", "reactor_solid", "no_script_errors"], ...}
##
## The replay thrusts the ship straight down the test tunnel at an intact
## reactor, then lets go. At the end the reactor must still be intact and the
## ship outside its sphere, still on the near side: a ship that flew through
## would be far past it. The step's screenshot is taken on the bounce.

const CHECK: String = "reactor_solid"
## Rounding room, metres, for a ship left touching the reactor's surface.
const TOUCH_SLACK_M: float = 0.001


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	if not runner.flown():
		return [AcceptanceReport.RESULT_FAIL, "no replay was flown"]
	var session: LocalSession = runner.main.get("session")
	if session == null:
		return [AcceptanceReport.RESULT_FAIL, "the scene has no session"]
	return judge(session.sim, measurements)


## The verdict on `sim` at the end of the flight; see the top of this file.
static func judge(sim: Sim, measurements: Dictionary) -> Array:
	var reactor: ReactorState = sim.reactor
	if reactor == null:
		return [AcceptanceReport.RESULT_FAIL, "the flight has no reactor"]
	if reactor.destroyed:
		return [AcceptanceReport.RESULT_FAIL, "the reactor was destroyed"]
	var ship: ShipState = sim.ships[0]
	var centre: Vector3 = reactor.position()
	var gap: float = ship.position.distance_to(centre) - reactor.radius() - ship.radius
	measurements["gap_m"] = snappedf(gap, 0.001)
	measurements["ship_z_m"] = snappedf(ship.position.z, 0.001)
	measurements["reactor_z_m"] = snappedf(centre.z, 0.001)
	if gap < -TOUCH_SLACK_M:
		return [AcceptanceReport.RESULT_FAIL, "the ship ended %.3f m inside the reactor" % -gap]
	if ship.position.z <= centre.z:
		return [AcceptanceReport.RESULT_FAIL,
			"the ship got past the reactor to z %.2f" % ship.position.z]
	return [AcceptanceReport.RESULT_PASS,
		"the ship ended %.2f m off the intact reactor, on the side it came from" % gap]
