extends RefCounted

## The `head_listener` check (#1623, AUD-1), lane-b's file under `acceptance/checks/`.
## In `suites/m6/sound.json`:
##
##     {"id": "head_listener", "run": 12345, "replay": "res://...craft_and_fit_idle.replay",
##      "checks": ["no_script_errors", "head_listener"]}
##
## Which listener is current is a viewport's answer, so this runs in the game's
## own tree, where the unit tests (`test_head_listener.gd`) cannot. After the
## replay the viewport's current listener must be the `HeadListener` on the
## rig's head camera; turning the head must turn the listener with it. Then the
## ship is lost and restart pressed, as `hub_room` does, so the hub opens in
## the home base room: the head listener must still be current there, and again
## once the hub closes. The profile and fitting are kept in scratch files.
## Nothing is played; no audio device is needed.

const CHECK: String = "head_listener"
const PROFILE_FILE: String = "user://meltdown_acceptance_head_listener_profile.json"
const FITTING_FILE: String = "user://meltdown_acceptance_head_listener_fitting.json"
const FRAME: float = 1.0 / 72.0
## Long enough for the destroyed screen's fade and its restart prompt (as `hub_room`).
const LOSE_SECONDS: float = 5.0


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	if not runner.flown():
		return [AcceptanceReport.RESULT_FAIL, "no replay was flown"]
	var main: Node = runner.main
	var camera: Node3D = main.get_node_or_null("XRRig/Camera") as Node3D
	var level_start: LevelStart = main.get("level_start") as LevelStart
	var hub: HubWiring = main.get("hub") as HubWiring
	if camera == null:
		return [AcceptanceReport.RESULT_FAIL, "the scene has no head camera"]
	var problem: String = current_problem(main, camera, "in flight")
	if problem == "":
		problem = turn_problem(camera)
	measurements["in_flight"] = problem == ""
	if problem != "":
		return [AcceptanceReport.RESULT_FAIL, problem]
	if level_start == null or hub == null or level_start.run == null or not level_start.run.active():
		return [AcceptanceReport.RESULT_FAIL, "the scene flies no run, so the base cannot be reached"]
	_remove_scratch()
	level_start.run.store = ProfileStore.new(PROFILE_FILE)
	level_start.run.ship.fittings = FittingStore.new(FITTING_FILE)
	problem = _open_base(main, hub)
	if problem == "":
		problem = current_problem(main, camera, "at the base")
	measurements["at_base"] = problem == ""
	hub.close()
	if problem == "":
		problem = current_problem(main, camera, "after the hub closed")
	_remove_scratch()
	if problem != "":
		return [AcceptanceReport.RESULT_FAIL, problem]
	return [AcceptanceReport.RESULT_PASS, "the head camera's listener is current in flight and at the base, and turns with the head"]


## "" when the viewport's current listener is the `HeadListener` on `camera`, else why not.
static func current_problem(main: Node, camera: Node3D, where: String) -> String:
	var listener: HeadListener = HeadListener.on(camera)
	if listener == null:
		return "%s: the head camera carries no listener" % where
	if not main.is_inside_tree():
		return "%s: the scene is not in a tree" % where
	var current: AudioListener3D = main.get_viewport().get_audio_listener_3d()
	if current != listener:
		return "%s: the current listener is %s, not the head camera's" % [where,
			"none" if current == null else str(current.get_path())]
	return ""


## Turns and moves the head, reads the listener, puts the head back. "" when
## the listener followed exactly.
static func turn_problem(camera: Node3D) -> String:
	var listener: HeadListener = HeadListener.on(camera)
	var saved: Transform3D = camera.transform
	camera.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(90.0)), saved.origin + Vector3(0.15, -0.1, 0.05))
	var heard_from: Transform3D = listener.global_transform
	var head: Transform3D = camera.global_transform
	camera.transform = saved
	if not heard_from.is_equal_approx(head):
		return "the head turned to %s but the listener stayed at %s" % [head, heard_from]
	return ""


## Loses the ship and presses restart, as `hub_room` does; "" once the hub is open in its room.
static func _open_base(main: Node, hub: HubWiring) -> String:
	(main.get("session") as LocalSession).sim.ships[0].hull = 0.0
	for i: int in ceili(LOSE_SECONDS / FRAME):
		_frame(main, {})
	_frame(main, {DestroyedWiring.RESTART_BUTTON: true})
	_frame(main, {})
	if not hub.is_open():
		return "losing the ship did not open the hub"
	if hub.room == null or not hub.room.visible:
		return "the hub opened without its room"
	return ""


static func _frame(main: Node, buttons: Dictionary) -> void:
	var values: Dictionary = ControllerSampler.idle_values()
	values["buttons"] = buttons
	main.call("apply_controls", values)
	main.call("advance_frame", FRAME)


static func _remove_scratch() -> void:
	for path: String in [PROFILE_FILE, FITTING_FILE]:
		for each: String in [path, SafeFileWrite.temp_path(path)]:
			if FileAccess.file_exists(each):
				DirAccess.remove_absolute(each)
