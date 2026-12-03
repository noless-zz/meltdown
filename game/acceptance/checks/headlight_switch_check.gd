extends RefCounted

## The `headlight_switch` check (#1602; CMB-5, PLT-5, MP-2, DEV-6, decision
## record 0005), lane-c's file under `acceptance/checks/`. In
## `suites/m6/hands.json` its step flies a scripted press of Y twice through
## the scene's controls, right-handed:
##
##     {"id": "headlight_switch", "replay": "res://acceptance/replays/basic_flight.replay",
##      "controls": "res://acceptance/replays/headlight_switch.controls.json",
##      "checks": ["no_script_errors", "headlight_switch"]}
##
## The check passes when the flown recording holds two separate presses of the
## switch, the headlight in the rig went dark and lit again (two changes), and
## after the last tick both the ship and the light are on.

const CHECK: String = "headlight_switch"
## Presses the step's controls file makes; each must reach the ship.
const PRESSES: int = 2


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	if not runner.flown():
		return [AcceptanceReport.RESULT_FAIL, "no flight was flown"]
	var main: Node = runner.main
	var session: LocalSession = main.get("session") as LocalSession
	if session == null or session.sim == null or session.replay == null:
		return [AcceptanceReport.RESULT_FAIL, "no session was flown"]
	var lamp: Headlight = main.get_node_or_null("XRRig/" + Headlight.NODE_NAME) as Headlight
	if lamp == null:
		return [AcceptanceReport.RESULT_FAIL, "the rig has no headlight"]
	var presses: int = count_presses(session.replay.frames)
	measurements["presses"] = presses
	measurements["light_changes"] = lamp.switch_changes
	measurements["ship_light_on"] = session.sim.ships[0].headlight_on
	var problem: String = judge(presses, lamp.switch_changes, session.sim.ships[0].headlight_on, lamp.visible)
	if problem != "":
		return [AcceptanceReport.RESULT_FAIL, problem]
	return [AcceptanceReport.RESULT_PASS, "%d presses: the light went off and on again" % presses]


## Separate presses of the switch by ship 0 in `frames`: ticks where it goes down.
static func count_presses(frames: Array) -> int:
	var presses: int = 0
	var was: bool = false
	for frame: Array in frames:
		var held: bool = (frame[0] as ShipInput).headlight_toggle
		if held and not was:
			presses += 1
		was = held
	return presses


## Why the flight does not show the light switched off and on again, or "".
static func judge(presses: int, changes: int, ship_on: bool, lamp_visible: bool) -> String:
	if presses != PRESSES:
		return "the recording holds %d presses of the switch, want %d" % [presses, PRESSES]
	if changes != PRESSES:
		return "the light changed %d times for %d presses" % [changes, presses]
	if not ship_on or not lamp_visible:
		return "after the second press the ship's light is %s and the lamp %s" % [
			"on" if ship_on else "off", "lit" if lamp_visible else "dark"]
	return ""
