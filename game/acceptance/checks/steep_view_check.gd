extends RefCounted

## The `steep_view` check (#1777, part 1 of #1717; CMF-1, CMF-3, CMF-6, FLT-1,
## ARC-3, DEV-6, decision record 0005), lane-c's file under `acceptance/checks/`.
## In `suites/m6/steep.json` it has its own step on preset 1, on generated
## seed 57, which starts the ship in a vertical shaft with its nose level:
##
##     {"id": "steep_view", "seed": 57, "preset": 1,
##      "replay": "res://acceptance/replays/steep_rise_and_sink.replay",
##      "checks": ["final_hash", "no_script_errors", "steep_view"], ...}
##
## The replay rises with full lift, then sinks. The check passes when the
## climb view was shown looking up and looking down while the ship flew that
## lift, and, after the last tick, the panel looks where the flown lift says,
## its picture's camera points along the ship's up or down, and the pilot's own
## view is still drawn by the head camera, not the picture's (CMF-3). The
## step's screenshots show the panel open; its `final_hash` shows the view did
## not change the flight (ARC-3).

const CHECK: String = "steep_view"


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	if not runner.flown():
		return [AcceptanceReport.RESULT_FAIL, "no replay was flown"]
	var main: Node = runner.main
	var comfort: ComfortWiring = main.get("comfort") as ComfortWiring
	var session: LocalSession = main.get("session") as LocalSession
	if comfort == null or comfort.cockpit_frame == null or session == null:
		return [AcceptanceReport.RESULT_FAIL, "the scene has no cockpit frame or session"]
	if not ClimbView.allowed(comfort.preset):
		return [AcceptanceReport.RESULT_FAIL, "preset %d does not offer the climb view" % comfort.number]
	var panel: ClimbViewPanel = comfort.cockpit_frame.get_node_or_null(ClimbViewPanel.NODE_NAME) as ClimbViewPanel
	if panel == null:
		return [AcceptanceReport.RESULT_FAIL, "no climb view was ever opened"]
	var up: int = panel.frames_open[ClimbView.Look.UP]
	var down: int = panel.frames_open[ClimbView.Look.DOWN]
	measurements["frames_up"] = up
	measurements["frames_down"] = down
	measurements["final_look"] = ClimbView.caption(panel.look)
	var lift: float = ClimbView.flown_lift(session.replay)
	var problem: String = judge_panel(panel, comfort.cockpit_frame, lift)
	if problem == "" and (up == 0 or down == 0):
		problem = "the view was shown %d frames looking up and %d looking down; both must be shown" % [up, down]
	if problem == "" and main.is_inside_tree() and main.get_viewport().get_camera_3d() == panel.camera:
		problem = "the picture's camera took over the pilot's view"
	if problem != "":
		return [AcceptanceReport.RESULT_FAIL, problem]
	return [AcceptanceReport.RESULT_PASS, "shown %d frames up, %d down; ends %s for lift %.2f" % [
		up, down, measurements["final_look"] if measurements["final_look"] != "" else "closed", lift]]


## Why the `panel` under `frame` does not show what the flown `lift` asks for, or "".
static func judge_panel(panel: ClimbViewPanel, frame: CockpitFrame, lift: float) -> String:
	var wanted: ClimbView.Look = ClimbView.Look.CLOSED
	if absf(lift) >= ClimbView.OPEN_LIFT:
		wanted = ClimbView.Look.UP if lift > 0.0 else ClimbView.Look.DOWN
	if panel.look != wanted:
		return "flown lift %.2f shows %s, wanted %s" % [lift, panel.look, wanted]
	if wanted == ClimbView.Look.CLOSED:
		return "" if not panel.visible and not panel.is_drawing() else "the closed panel is still shown"
	if not panel.visible or not panel.is_drawing():
		return "the open panel is hidden or not drawn"
	var ship: Basis = (frame.global_transform if frame.is_inside_tree() else frame.transform).basis.orthonormalized()
	var along: Vector3 = ship.y if wanted == ClimbView.Look.UP else -ship.y
	if (-panel.camera.transform.basis.z).dot(along) < 0.999:
		return "the picture looks along %s, not the ship's %s" % [-panel.camera.transform.basis.z, along]
	return ""
