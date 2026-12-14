extends RefCounted

## The `exit_iris` check (#1887, RUN-3, CRW-2, CMF-3, PRF-2, MP-2, decision
## record 0005), lane-a's file under `acceptance/checks/`. In `suites/m6/look.json`
## it follows `bot_generated_escape` (seed 43), whose replay ends on the tick
## the ship escapes:
##
##     {"id": "exit_iris", "seed": 43, "replay": "res://...bot_generated_escape.replay",
##      "checks": ["level_hash", "outcome", "exit_iris", "no_script_errors"], ...}
##
## The iris closes after the escape, so its frame work flies the scene on past
## the replay's end, one tick per drawn frame as the game would, and samples
## the iris and the fade on each, saving a named screenshot (`iris_closing`)
## of a frame drawn while it is half shut. That moves the session past the
## replay, so the step lists no `final_hash`, and the check takes back from the
## replay's overrun count exactly the ticks it flew itself (#1864's guard still
## fails any other tick flown past the end). The hash on the escape tick, before
## the scene was moved on, is measured instead (`exit_iris_escape_hash`), and its
## unit test holds it to the m3 step's final hash for the same flight (MP-2).
## The judge then reads the scene's `EscapeCueWiring` and judges:
##
## - the iris stands in the exit ring: the sign and its ring are there, and the
##   iris has the sign's place and turn;
## - after the launch it stood shut until the reactor died (#1958);
## - it began to open only after the reactor died, with a ship within the
##   look's `open_distance_m` (or at once for 0), and stood open on the escape
##   tick far enough to let the ship through;
## - after the escape it only closed, never opened, and was shut before the
##   fade was dark; on a preset that closes it in the fade (CMF-3) it stood
##   still until the view was dark and only then was shut;
## - open, no blade comes inside the ring, and at the level's start it already
##   left more than the ship's radius clear, so the ship launched through it;
## - its cost: one multimesh, at most `MAX_TRIANGLES` triangles, and no light;
##   with the sign and the hangar behind it (#2231), the whole exit draws no
##   more than `exit_iris_hangar.json`'s `exit_draw_calls_max`.
##
## The step's tick screenshots show it at launch, shut ahead of the ship on
## the way back before it is near, and opening ahead of it once it is. The
## flight never faces the iris before the reactor dies, so the shut state then
## is judged from the wiring's record (`level_peak_openness`), not a picture.

const CHECK: String = "exit_iris"
const SHOT_NAME: String = "iris_closing"
const MAX_TRIANGLES: int = 400
## Frames flown past the escape at most: longer than any close and fade.
const MAX_FRAMES: int = 300
## Slack on lengths, metres.
const SLACK_M: float = 0.001
const KEY_ESCAPE_HASH: String = "escape_hash"
const KEY_SAMPLES: String = "samples"
const KEY_SHOT: String = "shot"
const KEY_FLOWN: String = "flown"


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func frame_work() -> Dictionary[String, Callable]:
	return {CHECK: _start}


## Once the replay has flown: notes the hash on the escape tick and flies on,
## sampling each frame, until the iris is shut and the view dark.
static func _start(_step: AcceptanceStep, runner: AcceptanceRunner, frames: AcceptanceFrameHook) -> void:
	var main: Node = runner.main
	var session: LocalSession = main.get("session") as LocalSession
	var watch: Dictionary = {KEY_SAMPLES: [], KEY_SHOT: {}, KEY_FLOWN: 0}
	frames.results[CHECK] = watch
	if not runner.flown() or session == null:
		return
	watch[KEY_ESCAPE_HASH] = session.sim.state_hash()
	_fly(runner, frames, watch, MAX_FRAMES)


static func _fly(runner: AcceptanceRunner, frames: AcceptanceFrameHook, watch: Dictionary, left: int) -> void:
	var main: Node = runner.main
	var source: ReplayInputSource = runner.replay_source
	var before: int = source.overrun_ticks if source != null else 0
	main.call("advance_frame", ShipState.TICK_DT)
	if source != null:
		# These ticks are flown past the replay on purpose; any other overrun still fails the step.
		watch[KEY_FLOWN] = int(watch[KEY_FLOWN]) + source.overrun_ticks - before
		source.overrun_ticks = before
	var wiring: EscapeCueWiring = (main.get("meltdown") as MeltdownWiring).escape
	if wiring.exit_iris == null:
		return
	var sample: Dictionary = {"tick": (main.get("session") as LocalSession).sim.tick,
		"openness": wiring.exit_iris.openness, "dark": EscapeCueWiring.view_dark(main)}
	(watch[KEY_SAMPLES] as Array).append(sample)
	frames.next_drawn_frame(func(drawn: bool, _usec: int) -> void:
		var shown: float = float(sample["openness"])
		if (watch[KEY_SHOT] as Dictionary).is_empty() and shown > 0.2 and shown < 0.8:
			watch[KEY_SHOT] = runner.screenshots.take_named(SHOT_NAME, drawn)
		if left > 1 and not (shown <= 0.0 and bool(sample["dark"])):
			_fly(runner, frames, watch, left - 1))


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	if not runner.flown():
		return [AcceptanceReport.RESULT_FAIL, "no replay was flown"]
	var main: Node = runner.main
	var meltdown: MeltdownWiring = main.get("meltdown") as MeltdownWiring
	var session: LocalSession = main.get("session") as LocalSession
	var hook: AcceptanceFrameHook = runner.frame_hook()
	if meltdown == null or session == null or hook == null or not hook.results.has(CHECK):
		return [AcceptanceReport.RESULT_FAIL, "the scene has no escape cues or session, or nothing was flown past the escape"]
	var watch: Dictionary = hook.results[CHECK]
	measurements["exit_iris_escape_hash"] = watch.get(KEY_ESCAPE_HASH, 0)
	measurements["exit_iris_ticks_past_escape"] = watch[KEY_FLOWN]
	var shot: Dictionary = watch[KEY_SHOT]
	measurements["exit_iris_screenshot"] = shot.get("path", shot.get("skipped", "never half shut"))
	var ship_radius: float = session.sim.ships[0].radius if not session.sim.ships.is_empty() else 1.0
	var samples: Array[Dictionary] = []
	samples.assign(watch[KEY_SAMPLES])
	return judge(meltdown.escape, samples, ship_radius, measurements)


## [result, why] for `wiring`'s sign and iris, with `samples` taken on the
## frames flown past the escape ({"tick", "openness", "dark"} each), for a ship
## of `ship_radius` metres; adds the measurements.
static func judge(wiring: EscapeCueWiring, samples: Array[Dictionary], ship_radius: float,
		measurements: Dictionary) -> Array:
	var iris: ExitIris = wiring.exit_iris
	var marker: ExitMarker = wiring.exit_marker
	if marker == null or marker.ring == null or iris == null:
		return [AcceptanceReport.RESULT_FAIL, "the exit has no sign, ring or iris"]
	if iris.get_parent() != marker.get_parent() or not iris.transform.is_equal_approx(marker.transform):
		return [AcceptanceReport.RESULT_FAIL, "the iris does not stand in the exit ring"]
	var look: Dictionary = iris.look
	var per_second: float = float(ReactorState.TICKS_PER_SECOND)
	var open_aperture: float = iris.aperture_m(float(look["open_deg"]))
	var launch_aperture: float = iris.aperture_m(ExitIris.angle_for(float(look["launch_openness"]), look))
	measurements["exit_iris_open_aperture_m"] = snappedf(open_aperture, 0.001)
	measurements["exit_iris_launch_aperture_m"] = snappedf(launch_aperture, 0.001)
	measurements["exit_iris_triangles"] = iris.triangle_count()
	measurements["exit_iris_escape_tick"] = wiring.escape_tick
	measurements["exit_iris_objective_tick"] = wiring.objective_tick
	measurements["exit_iris_opening_tick"] = wiring.opening_tick
	measurements["exit_iris_opening_distance_m"] = snappedf(wiring.opening_distance_m, 0.01)
	measurements["exit_iris_level_peak_openness"] = snappedf(wiring.level_peak_openness, 0.001)
	measurements["exit_iris_escape_openness"] = snappedf(wiring.escape_openness, 0.001)
	if open_aperture < iris.radius - SLACK_M:
		return [AcceptanceReport.RESULT_FAIL, "open, the blades come %.3f m from the axis, inside the %.3f m ring"
			% [open_aperture, iris.radius]]
	if launch_aperture <= ship_radius:
		return [AcceptanceReport.RESULT_FAIL, "at launch the iris leaves %.3f m clear, not more than the ship's %.3f m"
			% [launch_aperture, ship_radius]]
	var cost: String = cost_problem(iris)
	if cost != "":
		return [AcceptanceReport.RESULT_FAIL, cost]
	var calls: int = ExitIrisHangar.draw_calls([marker, iris, wiring.exit_hangar])
	var most_calls: int = int(ExitIrisHangarLook.shared()["exit_draw_calls_max"])
	measurements["exit_draw_calls"] = calls
	if wiring.exit_hangar == null or calls > most_calls:
		return [AcceptanceReport.RESULT_FAIL, "the exit has no hangar or draws %d calls, more than %d (#2231)"
			% [calls, most_calls]]
	if wiring.escape_tick < 0:
		return [AcceptanceReport.RESULT_FAIL, "the flight did not escape"]
	var opening: String = opening_problem(wiring, iris, ship_radius)
	if opening != "":
		return [AcceptanceReport.RESULT_FAIL, opening]
	var closing: String = closing_problem(samples, iris.close_in_fade)
	if closing != "":
		return [AcceptanceReport.RESULT_FAIL, closing]
	var shut_tick: int = int(samples.back()["tick"])
	for sample: Dictionary in samples:
		if float(sample["openness"]) <= 0.0:
			shut_tick = int(sample["tick"])
			break
	var seconds: float = float(shut_tick - wiring.escape_tick) / per_second
	measurements["exit_iris_shut_seconds"] = snappedf(seconds, 0.01)
	return [AcceptanceReport.RESULT_PASS, ("in the ring, %.2f m clear at launch and %.2f m open; shut until the reactor died"
		+ " at tick %d, opened at tick %d %.1f m away, %.2f open at the escape on tick %d, shut %.2f s later%s; %d triangles")
		% [launch_aperture, open_aperture, wiring.objective_tick, wiring.opening_tick, wiring.opening_distance_m,
			wiring.escape_openness, wiring.escape_tick, seconds, " in the fade" if iris.close_in_fade else "",
			iris.triangle_count()]]


## Why `wiring`'s record breaks the opening rules (#1958), or "": shut from the
## launch's closing until the reactor died; opened only after that, with a
## ship within `open_distance_m` (any distance for 0); and on the escape tick
## open wider than `ship_radius`.
static func opening_problem(wiring: EscapeCueWiring, iris: ExitIris, ship_radius: float) -> String:
	var reach: float = float(iris.look["open_distance_m"])
	if wiring.level_peak_openness < 0.0:
		return "no frame was shown between the launch's closing and the reactor's death"
	if wiring.level_peak_openness > 0.0:
		return "before the reactor died the iris stood up to %.2f open" % wiring.level_peak_openness
	if wiring.objective_tick < 0 or wiring.opening_tick < wiring.objective_tick:
		return "the iris began to open at tick %d, the reactor died at tick %d" % [wiring.opening_tick, wiring.objective_tick]
	if reach > 0.0 and wiring.opening_distance_m > reach + SLACK_M:
		return "the iris began to open with the ship %.2f m away, beyond %.2f m" % [wiring.opening_distance_m, reach]
	var aperture: float = iris.aperture_m(ExitIris.angle_for(wiring.escape_openness, iris.look))
	if aperture <= ship_radius:
		return "on the escape tick the iris stood %.2f open, %.3f m clear, not more than the ship's %.3f m" % [
			wiring.escape_openness, aperture, ship_radius]
	return ""


## Why the frames after the escape break the closing rules, or "": the iris
## ends shut, never opens again, and is shut before the view goes dark; when it
## closes in the fade, it stands still while the view is not dark.
static func closing_problem(samples: Array[Dictionary], in_fade: bool) -> String:
	if samples.is_empty():
		return "no frame was flown past the escape"
	var last: float = float(samples[0]["openness"])
	for sample: Dictionary in samples:
		var now: float = float(sample["openness"])
		var dark: bool = bool(sample["dark"])
		if now > last:
			return "tick %d: the iris opened again after the escape (%.2f to %.2f)" % [sample["tick"], last, now]
		if in_fade and not dark and now < float(samples[0]["openness"]):
			return "tick %d: the iris moved before the view was dark, on a preset that closes it in the fade" % sample["tick"]
		if not in_fade and dark and now > 0.0:
			return "tick %d: the view was dark before the iris shut (%.2f open)" % [sample["tick"], now]
		last = now
	if last > 0.0:
		return "%d frames after the escape the iris still stands %.2f open" % [samples.size(), last]
	return ""


## Why the iris costs more than PRF-2 allows it, or "": one multimesh of at
## most `MAX_TRIANGLES` triangles, and no light under it.
static func cost_problem(iris: ExitIris) -> String:
	if iris.triangle_count() > MAX_TRIANGLES:
		return "the iris draws %d triangles, more than %d" % [iris.triangle_count(), MAX_TRIANGLES]
	var meshes: int = 0
	var stack: Array[Node] = [iris]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is Light3D:
			return "the iris holds a light, %s" % node.name
		if node is GeometryInstance3D:
			meshes += 1
		stack.append_array(node.get_children())
	if meshes != 1:
		return "the iris draws %d meshes, not one" % meshes
	return ""
