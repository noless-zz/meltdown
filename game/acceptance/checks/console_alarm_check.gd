extends RefCounted

## The `console_alarm` check (#2540, RUN-6, AUD-3, DEV-7, ARC-3, MP-2,
## decision record 0005), lane-b's file under `acceptance/checks/`. In
## `suites/m6/look.json`:
##
##     {"id": "console_alarm", "replay": "res://acceptance/replays/bot_g2_escape_alarm.replay",
##      "checks": ["final_hash", "console_alarm", "no_script_errors"], ...}
##
## The replay is the m6 `music_follows_alarm` step's: the bot flies long and
## loud enough for the alarm to pass a step. The scene's own frames feed the
## console. The check passes when:
##
## - the alarm passed at least one step in the flight;
## - each step passed put its chime's line on the Alarm read-out, once, in
##   order, in the words the look gives that step (`ConsoleAlarmWords`), and
##   no other alarm line was started;
## - the Alarm read-out was fed in flight and now reads what the simulation's
##   alarm gives, and is drawn;
## - with the last chime's line up, nothing on the console meets anything else
##   (`ConsoleBoxes.overlap_problem`).
##
## One screenshot, `<step id>.png` under `m6/`, with the last chime's line up.

const CHECK: String = "console_alarm"
const SHOT_FOLDER: String = "m6"
const ALARM_PREFIX: String = "alarm: "


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func _judge(step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	if not runner.flown():
		return [AcceptanceReport.RESULT_FAIL, "no replay was flown"]
	var main: Node = runner.main
	var comfort: ComfortWiring = main.get("comfort") as ComfortWiring
	var session: LocalSession = main.get("session") as LocalSession
	var combat: CombatWiring = main.get("combat") as CombatWiring
	if comfort == null or comfort.cockpit_frame == null or session == null or combat == null:
		return [AcceptanceReport.RESULT_FAIL, "the scene has no cockpit frame, session or combat wiring"]
	var values: ConsoleReadoutValues = ConsoleReadoutValues.take(session.current_ship(),
		main.get("status_panel") as StatusPanel, null, combat.console_cues, session.sim.alarm)
	return judge(comfort.cockpit_frame, session.sim.alarm, combat.console_cues, values, measurements,
		func() -> String: return _shot(runner, "%s.png" % step.id))


## The verdict for `frame`'s console after a flight whose alarm is `alarm`
## (null for none), with the scene's `cues` and this frame's `values`.
static func judge(frame: Node3D, alarm: Alarm, cues: ConsoleCues, values: ConsoleReadoutValues,
		measurements: Dictionary, shoot: Callable) -> Array:
	var console: ConsoleReadouts = ConsoleReadouts.of_frame(frame)
	var readout: CockpitReadout = console.readout_showing(CockpitReadout.ALARM) if console != null else null
	if readout == null:
		return [AcceptanceReport.RESULT_FAIL, "the cockpit in force has no Alarm read-out"]
	var index: int = console.readouts.find(readout)
	var lines: Array[String] = []
	for started: String in cues.since(cues.step_mark):
		if started.begins_with(ALARM_PREFIX):
			lines.append(started.substr(ALARM_PREFIX.length()))
	var passed: int = alarm.steps_passed if alarm != null else 0
	measurements["alarm_level"] = snappedf(alarm.level, 0.001) if alarm != null else -1.0
	measurements["alarm_steps_passed"] = passed
	measurements["alarm_lines"] = ", ".join(PackedStringArray(lines))
	measurements["alarm_shown"] = console.shown.get(readout.id, "")
	measurements["frames_shown_in_flight"] = console.updates
	if passed == 0:
		return [AcceptanceReport.RESULT_FAIL, "the alarm passed no step in the flight"]
	var want: Array[String] = []
	for step: int in passed:
		want.append(cues.look.alarm.line_for(alarm.steps[step]))
	if lines != want:
		return [AcceptanceReport.RESULT_FAIL, "%d steps passed, the console lined %s, not %s" % [passed, lines, want]]
	if console.updates == 0:
		return [AcceptanceReport.RESULT_FAIL, "the scene's frames never fed the console"]
	if console.shown.get(readout.id, "") != values.text_for(readout) or not console.is_drawn(index):
		return [AcceptanceReport.RESULT_FAIL, "the Alarm read-out shows \"%s\", the alarm gives \"%s\"" % [
			console.shown.get(readout.id, ""), values.text_for(readout)]]
	values.cued[CockpitReadout.ALARM] = want[-1]
	console.show_values(values)
	var overlap: String = ConsoleBoxes.overlap_problem(ConsoleBoxes.boxes(ConsoleGauges.of_frame(frame), console))
	measurements["screenshot"] = str(shoot.call())
	if overlap != "":
		return [AcceptanceReport.RESULT_FAIL, "with the chime's line up: %s" % overlap]
	return [AcceptanceReport.RESULT_PASS, "the alarm passed %d steps; the console lined %s and reads \"%s\"" % [
		passed, lines, measurements["alarm_shown"]]]


static func _shot(runner: AcceptanceRunner, file: String) -> String:
	if DisplayServer.get_name() == "headless":
		return "skipped %s: headless display, nothing is drawn" % file
	RenderingServer.force_draw(true, 0.0)
	var got: Variant = runner.screenshots.grab.call() if runner.screenshots.grab.is_valid() else "nothing to take it with"
	if not got is Image:
		return "skipped %s: %s" % [file, str(got)]
	var folder: String = runner.screenshots.dir.path_join(SHOT_FOLDER)
	DirAccess.make_dir_recursive_absolute(folder)
	var path: String = folder.path_join(file)
	var error: Error = (got as Image).save_png(path)
	return path if error == OK else "skipped %s: cannot write %s: %s" % [file, path, error_string(error)]
