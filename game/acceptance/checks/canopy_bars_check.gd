extends RefCounted

## The `canopy_bars` check (#2449, CMB-2, FLT-2, CMF-8, CMF-3, ARC-3, DEV-6,
## decision record 0005), beside `console_gauges` in `suites/m6/look.json`:
##
##     {"id": "canopy_bars", "replay": "res://acceptance/replays/low_hull_test_tunnel.replay",
##      "checks": ["final_hash", "outcome", "canopy_bars", "no_script_errors"], ...}
##
## The replay wears the shield and the energy down in a fight. The scene's own
## frames (`CombatWiring.update`) must have fed the shield and energy bars on
## the canopy frame, which hang from the cockpit frame and from no camera.
## Then on each of the four presets the core's ship is shown, and each bar
## must read what the console's gauge for it reads and keep outside the clear
## middle of the view. The preset in force before is put back; the simulation
## never notices (ARC-3; `final_hash`). Before that presets 1 and 4 are photographed
## with the bars full and low (`AcceptanceCockpitPictures`): `<step id>_preset<n>_full.png`
## and `_low.png` under `m6/`.

const CHECK: String = "canopy_bars"
const SHOT_FOLDER: String = "m6"
const SHOT_PRESETS: Array[int] = [1, 4]
const VALUE_TOLERANCE: float = 0.001
const FULL: Vector3 = Vector3(1.0, 1.0, 1.0)
const LOW: Vector3 = Vector3(1.0, 0.12, 0.12)


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func frame_work() -> Dictionary[String, Callable]:
	return {CHECK: _start}


static func _start(step: AcceptanceStep, runner: AcceptanceRunner, frames: AcceptanceFrameHook) -> void:
	var views: Array[Dictionary] = []
	for number: int in SHOT_PRESETS:
		for shown: Vector3 in [FULL, LOW]:
			views.append({"file": _file(step, _view(number, shown)), "preset": number,
				"gauges": ShipGauges.of(shown.x, shown.y, shown.z)})
	AcceptanceCockpitPictures.start(CHECK, SHOT_FOLDER, views, runner, frames)


static func _view(number: int, shown: Vector3) -> String:
	return "preset%d_%s" % [number, "full" if shown == FULL else "low"]


static func _file(step: AcceptanceStep, view: String) -> String:
	return "%s_%s.png" % [step.id, view]


static func _judge(step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	if not runner.flown():
		return [AcceptanceReport.RESULT_FAIL, "no replay was flown"]
	var main: Node = runner.main
	var comfort: ComfortWiring = main.get("comfort") as ComfortWiring
	var session: LocalSession = main.get("session") as LocalSession
	if comfort == null or comfort.cockpit_frame == null or session == null:
		return [AcceptanceReport.RESULT_FAIL, "the scene has no cockpit frame or no session"]
	return judge_presets(comfort.cockpit_frame, session, measurements,
		func(number: int) -> void: main.call("set_comfort_preset", number), comfort.number,
		func(file: String) -> String: return AcceptanceCockpitPictures.noted(CHECK, runner, _file(step, file)))


## The verdict for the bars of `frame` after a flight of `session`; the
## callables as in `console_gauges_check.gd`, but `shoot` says what came of a
## picture already taken.
static func judge_presets(frame: CockpitFrame, session: LocalSession, measurements: Dictionary,
		set_preset: Callable, before: int, shoot: Callable) -> Array:
	var flown: CanopyBars = CanopyBars.of_frame(frame)
	if flown == null:
		return [AcceptanceReport.RESULT_FAIL, "the cockpit in force has no canopy bars"]
	measurements["frames_shown_in_flight"] = flown.updates
	var problem: String = ""
	if flown.updates == 0:
		problem = "the scene's frames never fed the canopy bars"
	elif under_camera(flown):
		problem = "the canopy bars hang from a camera"
	var ship: ShipState = session.current_ship()
	var gauges: ShipGauges = ShipGauges.take(ship, SessionSnapshots.reactor(session.sim.reactor))
	var shots: Array[String] = []
	for number: int in range(1, ComfortPresetFiles.PATHS.size() + 1):
		set_preset.call(number)
		ConsoleGauges.feed(frame, gauges, 0.0)
		CanopyBars.feed(frame, gauges)
		var found: String = preset_problem(frame, measurements, number)
		if problem == "" and found != "":
			problem = "preset %d: %s" % [number, found]
		if not SHOT_PRESETS.has(number):
			continue
		for shown: Vector3 in [FULL, LOW]:
			shots.append(str(shoot.call(_view(number, shown))))
	set_preset.call(before)
	measurements["screenshots"] = ", ".join(PackedStringArray(shots))
	if problem != "":
		return [AcceptanceReport.RESULT_FAIL, problem]
	return [AcceptanceReport.RESULT_PASS, "shield and energy on the canopy read the console's values outside the clear middle on all four presets"]


## What is wrong with the bars of `frame` on preset `number`, or "".
static func preset_problem(frame: CockpitFrame, measurements: Dictionary, number: int) -> String:
	var canopy: CanopyBars = CanopyBars.of_frame(frame)
	var console: ConsoleGauges = ConsoleGauges.of_frame(frame)
	if canopy == null or console == null:
		return "the cockpit has no canopy bars or no console gauges"
	for gauge: String in CockpitCanopyBar.GAUGES:
		var bar: CockpitCanopyBar = canopy.bar_for(gauge)
		if bar == null:
			return "no canopy bar shows %s" % gauge
		var console_value: float = -1.0
		for instrument: CockpitInstrument in console.instruments:
			if instrument.gauge == gauge:
				console_value = console.shown.get(instrument.id, -1.0)
		var value: float = canopy.shown.get(bar.id, -1.0)
		var nearest: float = bar.nearest_angle_deg()
		measurements["preset%d_%s" % [number, gauge]] = [snappedf(value, 0.001), canopy.numbers.get(bar.id, -1),
			snappedf(nearest, 0.1)]
		if absf(value - console_value) > VALUE_TOLERANCE:
			return "%s reads %.3f on the canopy, %.3f on the console" % [gauge, value, console_value]
		if nearest < CockpitViewBlock.CLEAR_AHEAD_DEG:
			return "%s comes %.1f degrees from straight ahead" % [gauge, nearest]
	return ""


## Whether `node` hangs, at any depth, from a camera.
static func under_camera(node: Node) -> bool:
	var at: Node = node.get_parent()
	while at != null:
		if at is Camera3D:
			return true
		at = at.get_parent()
	return false


## The scene as it is now, for the checks beside this one.
static func _shot(runner: AcceptanceRunner, file: String) -> String:
	return AcceptancePicture.note(runner, SHOT_FOLDER, file, true)
