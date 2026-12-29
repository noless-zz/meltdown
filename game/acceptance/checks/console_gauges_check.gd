extends RefCounted

## The `console_gauges` check (#1461, GFX-2, CMF-8, PLT-5, ARC-4, DEV-6,
## decision record 0005), lane-b's file under `acceptance/checks/`. In
## `suites/m6/look.json`:
##
##     {"id": "console_gauges", "replay": "res://acceptance/replays/low_hull_test_tunnel.replay",
##      "checks": ["final_hash", "outcome", "console_gauges", "no_script_errors"], ...}
##
## The replay is the `hull_warning` step's: robots wear the shield and then the
## hull down until the ship is lost, so the hull stays under the low threshold
## for about 1.8 s first. The console's instruments are fed by the scene's own
## frames (`CombatWiring.update`), and the check fails unless they were, and
## unless the hull instrument showed its low state on some of them.
##
## Then for each of the four presets the scene's own `set_comfort_preset`
## builds that cockpit, the core's ship this frame is shown on it, and each of
## hull, shield and energy must read the core's fraction, sit at the same
## yaw and pitch and span the same angle as on preset 1 (fixed to the
## cockpit, the same place everywhere), and show the low state exactly when
## its value is under the console look data's threshold (#1685). Then each
## preset is shown full and then low (`FULL`, `LOW`), and each must draw what its
## shape draws for that value. The core's frame is shown again after. The preset
## in force before is put back; the simulation never notices (ARC-3; the step's
## `final_hash`). Before all that each preset is photographed full and low
## (`AcceptanceCockpitPictures`, #3248): `<step id>_preset<n>_full.png` and
## `_low.png` under `m6/`.

const CHECK: String = "console_gauges"
const SHOT_FOLDER: String = "m6"
const GAUGES: Array[String] = [ShipGauges.HULL, ShipGauges.SHIELD, ShipGauges.ENERGY]
## How far a shown value may be from the core's.
const VALUE_TOLERANCE: float = 0.001
## How far an instrument's place or span may differ from preset 1's, degrees.
const ANGLE_TOLERANCE_DEG: float = 0.2
## The values each preset is photographed at: all full, and all low.
const FULL: Vector3 = Vector3(1.0, 1.0, 1.0)
const LOW: Vector3 = Vector3(0.15, 0.15, 0.15)


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func frame_work() -> Dictionary[String, Callable]:
	return {CHECK: _start}


static func _start(step: AcceptanceStep, runner: AcceptanceRunner, frames: AcceptanceFrameHook) -> void:
	var views: Array[Dictionary] = []
	for number: int in range(1, ComfortPresetFiles.PATHS.size() + 1):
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


## The verdict for the console of `frame` after a flight of `session`:
## `set_preset` builds preset n on `frame`, `before` is put back at the end,
## and `shoot` takes a view ("preset3_low") and says what came of its picture,
## already taken: the path or why there is none.
static func judge_presets(frame: CockpitFrame, session: LocalSession, measurements: Dictionary,
		set_preset: Callable, before: int, shoot: Callable) -> Array:
	var flown: ConsoleGauges = ConsoleGauges.of_frame(frame)
	if flown == null:
		return [AcceptanceReport.RESULT_FAIL, "the cockpit in force has no console instruments"]
	var hull_flown: CockpitInstrument = _for_gauge(flown, ShipGauges.HULL)
	var low_during: int = flown.low_frames.get(hull_flown.id, 0) if hull_flown != null else 0
	measurements["frames_shown_in_flight"] = flown.updates
	measurements["hull_low_frames_in_flight"] = low_during
	var problem: String = ""
	if flown.updates == 0:
		problem = "the scene's frames never fed the console's instruments"
	elif low_during == 0:
		problem = "the hull instrument never showed its low state while the hull wore down"
	var ship: ShipState = session.current_ship()
	var core: Dictionary[String, float] = {
		ShipGauges.HULL: ship.hull / ship.max_hull if ship.max_hull > 0.0 else 0.0,
		ShipGauges.SHIELD: ship.shield / ship.max_shield if ship.max_shield > 0.0 else 0.0,
		ShipGauges.ENERGY: ship.energy / ship.max_energy if ship.max_energy > 0.0 else 0.0,
	}
	for gauge: String in GAUGES:
		measurements["core_%s" % gauge] = snappedf(core[gauge], 0.001)
	var gauges: ShipGauges = ShipGauges.take(ship, SessionSnapshots.reactor(session.sim.reactor))
	var first: Dictionary = {}
	var shots: Array[String] = []
	for number: int in range(1, ComfortPresetFiles.PATHS.size() + 1):
		set_preset.call(number)
		var console: ConsoleGauges = ConsoleGauges.of_frame(frame)
		ConsoleGauges.feed(frame, gauges, 0.0)
		var found: String = _preset_problem(console, core, first, number, measurements)
		if problem == "" and found != "":
			problem = "preset %d: %s" % [number, found]
		for shown: Vector3 in [FULL, LOW]:
			var name: String = _view(number, shown)
			ConsoleGauges.feed(frame, ShipGauges.of(shown.x, shown.y, shown.z), 0.0)
			found = _drawn_problem(console, shown)
			if problem == "" and found != "":
				problem = "%s: %s" % [name, found]
			shots.append(str(shoot.call(name)))
		ConsoleGauges.feed(frame, gauges, 0.0)
	set_preset.call(before)
	measurements["screenshots"] = ", ".join(PackedStringArray(shots))
	if problem != "":
		return [AcceptanceReport.RESULT_FAIL, problem]
	return [AcceptanceReport.RESULT_PASS, "hull, shield and energy read the core's values in the same place on all four presets; the hull showed low for %d frames of flight" % low_during]


## What is wrong with `console` on preset `number`, or "". `first` holds
## preset 1's places and spans by gauge, filled on preset 1.
static func _preset_problem(console: ConsoleGauges, core: Dictionary[String, float], first: Dictionary,
		number: int, measurements: Dictionary) -> String:
	if console == null:
		return "the cockpit declares no console instruments"
	for gauge: String in GAUGES:
		var instrument: CockpitInstrument = _for_gauge(console, gauge)
		if instrument == null:
			return "no instrument reads %s" % gauge
		var value: float = console.shown.get(instrument.id, -1.0)
		var low: bool = console.is_low_shown(instrument.id)
		var at: Vector3 = place_and_span(console, instrument)
		measurements["preset%d_%s" % [number, gauge]] = [snappedf(value, 0.001), "low" if low else "normal",
			snappedf(at.x, 0.1), snappedf(at.y, 0.1), snappedf(at.z, 0.1)]
		if absf(value - core[gauge]) > VALUE_TOLERANCE:
			return "%s reads %.3f, the core has %.3f" % [gauge, value, core[gauge]]
		var style: ConsoleGaugeStyle = console.look.style_for(gauge)
		if low != (style.state_of(core[gauge]) != ConsoleGaugeStyle.NORMAL):
			return "%s at %.3f shows %s against its threshold %.2f" % [
				gauge, value, "low" if low else "normal", style.low_below]
		if not first.has(gauge):
			first[gauge] = at
		elif (first[gauge] as Vector3).distance_to(at) > ANGLE_TOLERANCE_DEG:
			return "%s sits at yaw %.1f, pitch %.1f, %.1f degrees wide; on preset 1 at %s" % [
				gauge, at.x, at.y, at.z, first[gauge]]
	return ""


## Whether each instrument of `console` draws what its shape gives for the
## gauges `shown` (hull, shield, energy); "" when it does.
static func _drawn_problem(console: ConsoleGauges, shown: Vector3) -> String:
	if console == null:
		return "no console"
	var values: Dictionary[String, float] = {ShipGauges.HULL: shown.x, ShipGauges.SHIELD: shown.y,
		ShipGauges.ENERGY: shown.z}
	for index: int in console.instruments.size():
		var instrument: CockpitInstrument = console.instruments[index]
		if not values.has(instrument.gauge):
			continue
		var want: Array[Dictionary] = ConsoleGaugeShapes.pieces(console.style_of(index),
			ConsoleGauges.shape_area(instrument), values[instrument.gauge])
		if console.drawn(index) != want:
			return "%s does not draw its %s shape at %.2f" % [instrument.id, console.style_of(index).shape,
				values[instrument.gauge]]
	return ""


## Yaw and pitch of `instrument`'s face seen from the eye, and its width in
## degrees.
static func place_and_span(console: ConsoleGauges, instrument: CockpitInstrument) -> Vector3:
	var index: int = console.instruments.find(instrument)
	var seen: Vector2 = CockpitGeometry.yaw_pitch(console.place(index).origin)
	var span: float = rad_to_deg(2.0 * atan(instrument.size_m.x * 0.5 / instrument.distance_m))
	return Vector3(seen.x, seen.y, span)


static func _for_gauge(console: ConsoleGauges, gauge: String) -> CockpitInstrument:
	for instrument: CockpitInstrument in console.instruments:
		if instrument.gauge == gauge:
			return instrument
	return null
