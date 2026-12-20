extends RefCounted

## The `end_summary_scene` check (#2370, RUN-1, RUN-7, CRF-2, SLV-3, LOT-5,
## CMF-3, CMF-8), lane-c's file under `acceptance/checks/`. In
## `suites/m6/menu.json`:
##
##     {"id": "end_summary", "run": 12345,
##      "replay": "res://acceptance/replays/crew_joins.replay",
##      "checks": ["outcome", "no_script_errors", "end_summary_scene", "end_summary_rank"]}
##
## The replay escapes the first of the run's three levels with a miner on board,
## as `m4/crew_joins` does. Frames go through the scene's own `apply_controls` and `advance_frame`
## until the escape screen's prompt shows; the escape screen must then stand in
## its lit room at full opacity, listing the level's banked salvage and miners,
## with no banner, since the run goes on. The same screen is then told the
## escape won the run, and the destroyed screen that the loss ended it, with
## the run's own counts: each must show its banner (won, lost) over its list.
## Pictures are saved for the reviewer (decision record 0005):
## `<step>_escape_summary.png`, `<step>_run_won.png` and
## `<step>_destroyed_summary.png`. A screenshot that cannot be taken is noted
## and never fails the step. Whether the end of a level and of a run read as a
## scene with pictures, and the banners as clear, stays the owner's headset check.

const CHECK: String = "end_summary_scene"
const LOOK_CHECK: GDScript = preload("res://acceptance/checks/shaft_choice_look_check.gd")
## The escape screen's fade and hold are a few seconds; 30 s of frames is ample.
const WAIT_FRAMES: int = 1800


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	if not runner.flown():
		return [AcceptanceReport.RESULT_FAIL, "no replay was flown"]
	var main: Node = runner.main
	var wiring: DestroyedWiring = main.get("destroyed") as DestroyedWiring
	var session: LocalSession = main.get("session") as LocalSession
	if wiring == null or session == null or wiring.escape.run == null or wiring.escape.run.state == null:
		return [AcceptanceReport.RESULT_FAIL, "the scene flies no run"]
	var end: EscapeEndWiring = wiring.escape
	var waited: int = 0
	while not end.sequence.prompt_shown() and waited < WAIT_FRAMES:
		LOOK_CHECK._frame(main, {})
		waited += 1
	if not end.sequence.prompt_shown():
		return [AcceptanceReport.RESULT_FAIL, "the escape screen's prompt never showed"]
	if end.screen == null or wiring.screen == null:
		return [AcceptanceReport.RESULT_FAIL, "the scene has no end screen nodes"]
	var verdict: Array = judge_escape(runner, end, session, measurements)
	if verdict[0] == AcceptanceReport.RESULT_PASS:
		verdict = judge_won(runner, end, session, measurements)
	if verdict[0] == AcceptanceReport.RESULT_PASS:
		verdict = judge_lost(runner, wiring, session, measurements)
	# Put the screens back as the replay left them.
	wiring.screen.visible = false
	LOOK_CHECK._frame(main, {})
	return verdict


## The escape between levels: the room up, the level's lists, no banner.
static func judge_escape(runner: AcceptanceRunner, end: EscapeEndWiring, session: LocalSession,
		measurements: Dictionary) -> Array:
	var scene: EndScreenScene = end.screen.scene()
	measurements["escape_room_opacity"] = scene.opacity()
	if not end.screen.line_visible() or not scene.is_visible_in_tree():
		return [AcceptanceReport.RESULT_FAIL, "the escape screen does not stand in its room"]
	if scene.opacity() < 0.99:
		return [AcceptanceReport.RESULT_FAIL, "with the fade dark the room is at %.2f" % scene.opacity()]
	if scene.banner_kind() != EndScreenScene.BANNER_NONE:
		return [AcceptanceReport.RESULT_FAIL, "the escape from level 1 of 3 shows the %s banner" % scene.banner_kind()]
	var problem: String = _rows_problem(end.screen.list_rows(),
		end.lists.escape_rows(session.sim.collected.duplicate(), RunLevelEnd.rescued_in(session.sim)))
	if problem != "":
		return [AcceptanceReport.RESULT_FAIL, "the escape summary %s" % problem]
	measurements["escape_summary_screenshot"] = _shot(runner, "escape_summary")
	return [AcceptanceReport.RESULT_PASS, ""]


## The escape that wins the run: the won banner over the same lists.
static func judge_won(runner: AcceptanceRunner, end: EscapeEndWiring, session: LocalSession,
		measurements: Dictionary) -> Array:
	var collected: Dictionary = session.sim.collected.duplicate()
	var rescued: int = RunLevelEnd.rescued_in(session.sim)
	end.screen.show_state(true, true, EscapeEndWiring.seconds_left(session), true, true,
		end.lists.escape_text(collected, rescued), end.lists.base_prompt(true), end.lists.escape_rows(collected, rescued))
	var scene: EndScreenScene = end.screen.scene()
	measurements["won_banner"] = scene.banner_text()
	if not scene.banner_visible() or scene.banner_kind() != EndScreenScene.BANNER_WON \
			or scene.banner_text() != scene.look["won_text"]:
		return [AcceptanceReport.RESULT_FAIL, "a won run shows the banner \"%s\"" % scene.banner_text()]
	measurements["run_won_screenshot"] = _shot(runner, "run_won")
	end.screen.visible = false
	return [AcceptanceReport.RESULT_PASS, ""]


## The loss that ends the run: the run's kept and this level's lost lists
## under the lost banner, on the destroyed screen where the escape's stood.
static func judge_lost(runner: AcceptanceRunner, wiring: DestroyedWiring, session: LocalSession,
		measurements: Dictionary) -> Array:
	var lists: EndScreenLists = wiring.escape.lists
	var kept: Dictionary = wiring.escape.run.state.banked.duplicate()
	var lost: Dictionary = session.sim.collected.duplicate()
	var miners: int = RunLevelEnd.rescued_in(session.sim)
	wiring.screen.transform = wiring.escape.screen.transform
	wiring.screen.show_state(true, true, true, lists.destroyed_text(kept, lost, miners), lists.base_prompt(true),
		lists.destroyed_rows(kept, lost, miners))
	var scene: EndScreenScene = wiring.screen.scene()
	measurements["lost_banner"] = scene.banner_text()
	if not scene.banner_visible() or scene.banner_kind() != EndScreenScene.BANNER_LOST \
			or scene.banner_text() != scene.look["lost_text"]:
		return [AcceptanceReport.RESULT_FAIL, "a lost run shows the banner \"%s\"" % scene.banner_text()]
	var problem: String = _rows_problem(wiring.screen.list_rows(), lists.destroyed_rows(kept, lost, miners))
	if problem != "":
		return [AcceptanceReport.RESULT_FAIL, "the destroyed summary %s" % problem]
	measurements["destroyed_summary_screenshot"] = _shot(runner, "destroyed_summary")
	return [AcceptanceReport.RESULT_PASS, "the escape summary, \"%s\" and \"%s\" stand in the lit room" % [
		measurements.get("won_banner", ""), scene.banner_text()]]


## "" when `rows` draw `expected`: each heading, and per entry its icon and count.
static func _rows_problem(rows: EndScreenIconRows, expected: Array[Dictionary]) -> String:
	if rows.row_count() != expected.size():
		return "draws %d icon rows, not %d" % [rows.row_count(), expected.size()]
	for i: int in expected.size():
		if rows.heading_text(i) != expected[i]["heading"]:
			return "heads row %d \"%s\"" % [i, rows.heading_text(i)]
		var keys: Array[String] = []
		var counts: Array[String] = []
		for entry: Dictionary in expected[i]["entries"]:
			keys.append("%s/%s" % [entry["group"], entry["id"]])
			counts.append(str(entry["count"]))
		var drawn: Array[String] = []
		for label: Label3D in rows.counts_in(i):
			drawn.append(label.text)
		if rows.icon_keys(i) != keys or drawn != counts:
			return "draws %s x %s under \"%s\", not %s x %s" % [rows.icon_keys(i), drawn, expected[i]["heading"],
				keys, counts]
	return ""


## Draws the frame as the screens now stand and saves it as `<step>_<shot_name>.png`.
static func _shot(runner: AcceptanceRunner, shot_name: String) -> String:
	if AcceptanceFrameHook.draws_here():
		RenderingServer.force_draw(true, 0.0)
	var shot: Dictionary = runner.screenshots.take_named(shot_name, AcceptanceFrameHook.draws_here())
	return str(shot.get("path", shot.get("skipped", "")))
