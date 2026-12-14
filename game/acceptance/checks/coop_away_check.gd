extends RefCounted

## The `coop_away` check (#2394, PLT-7, MP-2, ARC-3): a headset off in a co-op
## game. In `suites/m5.json`, beside `coop_host`:
##
##     {"id": "coop_away", "replay": "res://acceptance/replays/m5_hosting.replay",
##      "coop_host": true, "checks": ["coop_away", "no_script_errors"],
##      "screenshot_at_ticks": [300, 500]}
##
## The first bot's pilot has the headset off from the start, and the hosting
## headset takes its own off at `AcceptanceCoopHost.OWN_AWAY_TICK`
## (`AcceptanceAwayAt`). The step passes when the shared game went on to the
## replay's end with no desync, ship 1 is marked "Headset off" and the others
## are not, this headset is away, and its safe overlay shows. The first
## screenshot is of the away mark, the second of the overlay; both are skipped
## on a headless display. Whether the overlay is calm and readable stays a
## headset check (G5).

const CHECK: String = "coop_away"
## The shared game must go on well past this headset going away.
const TICKS_AFTER_AWAY: int = 600


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	if not runner.flown():
		return [AcceptanceReport.RESULT_FAIL, "the step's replay was not flown"]
	var session: LocalSession = runner.main.get("session") as LocalSession
	var coop: HostedCoop = session.hosted if session != null else null
	if coop == null or coop.away == null or coop.bots.is_empty():
		return [AcceptanceReport.RESULT_FAIL, "the headset did not host the game (see the log)"]
	var wiring: CoopAwayWiring = runner.main.get("away") as CoopAwayWiring
	var ships_view: OtherShipsView = runner.main.get_node_or_null(OtherShipsView.NODE_NAME) as OtherShipsView
	var marks: Array[String] = []
	if ships_view != null:
		for index: int in coop.bots.size():
			marks.append(ships_view.crew_of(index).mark().state)
	var wanted: Array[String] = [PilotMark.AWAY]
	for index: int in range(1, coop.bots.size()):
		wanted.append("")
	measurements["marks"] = marks
	measurements["away"] = coop.away.away
	measurements["overlay_shown"] = wiring != null and wiring.overlay.visible
	measurements["host_ticks"] = coop.host.sim.tick
	measurements["hash_checks"] = coop.client.hash_checks
	var problems: PackedStringArray = PackedStringArray()
	if not coop.problems().is_empty():
		problems.append(coop.problems())
	if coop.host.sim.tick < AcceptanceCoopHost.OWN_AWAY_TICK + TICKS_AFTER_AWAY or coop.client.hash_checks == 0:
		problems.append("the shared game stopped at tick %d with %d hash checks" % [coop.host.sim.tick,
			coop.client.hash_checks])
	if marks != wanted:
		problems.append("the pilots are marked %s, not %s" % [marks, wanted])
	if not coop.away.away or not measurements["overlay_shown"]:
		problems.append("this headset: away %s, overlay shown %s" % [coop.away.away, measurements["overlay_shown"]])
	if not problems.is_empty():
		return [AcceptanceReport.RESULT_FAIL, "; ".join(problems)]
	return [AcceptanceReport.RESULT_PASS, "the game went on to tick %d with this headset and ship 1 away; marks %s, overlay shown" % [
		coop.host.sim.tick, marks]]
