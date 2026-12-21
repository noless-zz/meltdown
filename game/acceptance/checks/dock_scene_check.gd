extends RefCounted

## The `dock_scene` check (#1826, CRW-2, CMF-3, CMF-8, PRF-7), lane-b's file
## under `acceptance/checks/`. In `suites/m6/base.json`:
##
##     {"id": "dock_scene", "run": 12345, "replay": "res://...craft_and_fit_idle.replay",
##      "checks": ["no_script_errors", "dock_scene"]}
##
## After the replay the ship is lost and the end screen's restart pressed, as
## the `hub_room` check does, so the hub opens in the home base room. From then
## until the stations' opening walk is done the room's cover must be full and
## the docking scene playing, its hangar's port open with rock all over it
## behind the doors (`AcceptanceOpenPort`, #2723); the scene must last its `min_seconds`; then the
## room fades in and the scene ends. On every fully covered frame the bay's
## doors, clamps and cradle must be drawn, and on the last of them and once the
## cover starts to clear they must stand at their end places with the doors shut
## (`AcceptanceDockPieces`, #2653). How many pieces of each role the bay has is
## this step's own data (`bay_pieces` in `dock_scene.json` beside this file,
## #2722), so a piece taken out of the scene's file fails the step too. From the
## first clear frame the room is watched for `watch_seconds` more (the same file,
## #2623): an arrival hop once showed only after that frame (#2544), so no frame
## of the watch may show a launch or hop cover, or the pilot anywhere but at the
## place the base opened him at.
##
## Pictures are saved beside the replay screenshots for the reviewer (decision
## record 0005): `<step id>_dock_start.png` on the first frame,
## `<step id>_dock_mid.png` half way through the least time,
## `<step id>_dock_shut.png` on the last fully covered frame, clamps closed and
## doors shut, `<step id>_dock_room.png` once the room is clear, and
## `<step id>_dock_settled.png` at the end of the watch. Each is taken after
## drawn frames with the scene held still (`AcceptanceDockArrival`, #2722):
## taken in the frame that moved them, the clamps were saved where they started.
## A screenshot that cannot be taken is noted and never fails the step. It moves
## the run on, so it is the step's last check. How the scene looks and whether
## the wait feels long stay the owner's headset check (gate #1304).

const CHECK: String = "dock_scene"
const DATA_FILE: String = "res://acceptance/checks/dock_scene.json"
const WATCH_KEY: String = "watch_seconds"
const ROOM_CHECK: GDScript = preload("res://acceptance/checks/hub_room_check.gd")
const PROFILE_FILE: String = "user://meltdown_acceptance_dock_scene_profile.json"
const FITTING_FILE: String = "user://meltdown_acceptance_dock_scene_fitting.json"


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func frame_work() -> Dictionary[String, Callable]:
	return {CHECK: _start}


## Opens the base by losing the run, then flies the arrival in parts with a
## picture after each (`AcceptanceDockArrival.steps`).
static func _start(step: AcceptanceStep, runner: AcceptanceRunner, frames: AcceptanceFrameHook) -> void:
	var base: AcceptanceDrawnBase = AcceptanceDrawnBase.begin(CHECK, runner, frames)
	if base.problem != "":
		return
	var main: Node = runner.main
	var level_start: LevelStart = main.get("level_start") as LevelStart
	var hub: HubWiring = main.get("hub") as HubWiring
	if level_start == null or hub == null or level_start.run == null or not level_start.run.active():
		base.problem = "the scene flies no run"
		return
	var scratch: Array[String] = [PROFILE_FILE, FITTING_FILE]
	AcceptanceDrawnBase.remove_scratch(scratch)
	level_start.run.store = ProfileStore.new(PROFILE_FILE)
	level_start.run.ship.fittings = FittingStore.new(FITTING_FILE)
	var arrival: AcceptanceDockArrival = AcceptanceDockArrival.new(base, step.id)
	frames.on_end(func() -> void:
		arrival.base = null  # Held here so that the steps' Callables, which do not keep it, find it.
		if hub.is_open():
			hub.close()
		AcceptanceDrawnBase.remove_scratch(scratch))
	var source: ReplayInputSource = runner.replay_source
	var before: int = source.overrun_ticks if source != null else 0
	var opened: Array = ROOM_CHECK.judge_open_room(main, hub, base.measured)
	if source != null:
		source.overrun_ticks = before  # Losing the ship is this check's own flying, not the replay's.
	if opened[0] != AcceptanceReport.RESULT_PASS:
		base.problem = str(opened[1])
		return
	base.hub = hub
	base.problem = arrival.begin(hub, load_watch_seconds())
	base.run(frames, arrival.steps())


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	return AcceptanceDrawnBase.judge(CHECK, runner, measurements)


## The seconds the clear room is watched, or a line naming what the file gets wrong.
static func load_watch_seconds(path: String = DATA_FILE) -> Variant:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	if not parsed is Dictionary:
		return "%s is missing or not a JSON object" % path
	var seconds: Variant = (parsed as Dictionary).get(WATCH_KEY)
	if typeof(seconds) != TYPE_FLOAT or float(seconds) <= 0.0:
		return "%s: \"%s\" must be a number above 0" % [path, WATCH_KEY]
	return seconds
