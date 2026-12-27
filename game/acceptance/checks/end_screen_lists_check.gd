extends RefCounted

## The `end_screen_lists` acceptance check (#1376, CRF-2, RUN-7, SLV-3, PLT-2,
## DEV-6): on a run step whose flight picks up components, rescues a miner and
## escapes, the escape screen must list what the level banks, by kind, and the
## miners brought out, worded from the sim's final counts; and the prompt a
## press that ends the run shows must say "return to base", while this level,
## which does not end the run, keeps its own prompt; the step's run is given no
## shafts, and `AcceptanceShaftChoiceCheck` reads the prompt of one that is. Since #1810 the screen
## draws those lists as icon rows (`EndScreenIconRows`), and the check judges
## the rows drawn as well as the words, then saves a named screenshot of the
## escape screen (`<step>_escape_screen.png`) for the device report. It reads
## the scene's end screens and session and changes nothing, so it sits before
## the moving `crew_joins` check.

const CHECK: String = "end_screen_lists"
## The criterion's words; the look file may say more around them.
const BASE_WORDS: String = "return to base"
const SHOT_NAME: String = "escape_screen"


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	if not runner.flown():
		return [AcceptanceReport.RESULT_FAIL, "no replay was flown"]
	var wiring: DestroyedWiring = runner.main.get("destroyed") as DestroyedWiring
	var session: LocalSession = runner.main.get("session") as LocalSession
	if wiring == null or session == null:
		return [AcceptanceReport.RESULT_FAIL, "the scene has no end screens or session"]
	var end: EscapeEndWiring = wiring.escape
	if not end.sequence.line_shown():
		return [AcceptanceReport.RESULT_FAIL, "the escape screen is not shown"]
	var shown: String = end.screen.lists_text() if end.screen != null else end.lists_shown
	var base: String = end.lists.base_prompt(true)
	var rescued: int = RunLevelEnd.rescued_in(session.sim)
	measurements["end_screen_lists"] = shown
	measurements["end_screen_base_prompt"] = base
	# The last drawn frame shows the escape screen: the replay has ended with its line shown.
	var shot: Dictionary = runner.screenshots.take_named(SHOT_NAME, AcceptanceFrameHook.draws_here())
	measurements["end_screen_screenshot"] = shot.get("path", shot.get("skipped", ""))
	var verdict: Array = judge(end.lists, shown, session.sim.collected, rescued, base,
		wiring.ends_run(session), end.screen.prompt_text() if end.screen != null else "")
	if verdict[0] != AcceptanceReport.RESULT_PASS:
		return verdict
	var rows: EndScreenIconRows = end.screen.list_rows() if end.screen != null else null
	var rows_problem: String = judge_rows(end.lists, rows, session.sim.collected, rescued)
	if rows_problem != "":
		return [AcceptanceReport.RESULT_FAIL, rows_problem]
	return verdict


## [result, why] for the escape screen's `shown` lists against the sim's final
## `collected` counts and `rescued` miners, the `base` prompt, whether the
## press `ends_run`, and the escape screen's `prompt` ("" without a screen node).
static func judge(lists: EndScreenLists, shown: String, collected: Dictionary, rescued: int, base: String,
		ends_run: bool, prompt: String) -> Array:
	if StatusPanelTally.counts_of(collected).is_empty() or rescued < 1:
		return [AcceptanceReport.RESULT_FAIL, "the flight must pick up components and rescue a miner; it took %s and rescued %d"
			% [collected, rescued]]
	var expected: String = lists.escape_text(collected, rescued)
	if shown != expected:
		return [AcceptanceReport.RESULT_FAIL, "the escape screen lists \"%s\", not \"%s\"" % [shown, expected]]
	if lists.items(collected) == lists.look["none_text"] or not shown.contains(str(rescued)):
		return [AcceptanceReport.RESULT_FAIL, "the lists \"%s\" leave out the banked components or the miners" % shown]
	if not base.contains(BASE_WORDS):
		return [AcceptanceReport.RESULT_FAIL, "the end-of-run prompt reads \"%s\", not \"%s\"" % [base, BASE_WORDS]]
	if prompt != "" and (prompt == base) != ends_run:
		return [AcceptanceReport.RESULT_FAIL, "the escape prompt reads \"%s\" though the press %s the run"
			% [prompt, "ends" if ends_run else "does not end"]]
	return [AcceptanceReport.RESULT_PASS, "\"%s\"; at a run's end \"%s\"" % [shown.replace("\n", " / "), base]]


## "" when `rows` draw the escape screen's banked and brought-out rows for the
## sim's final `collected` counts and `rescued` miners: each row under its look
## heading, one icon and count per kind in order, and the miners last; else
## why not. The counts and icons are read from the drawn nodes, so a screen
## that draws no rows fails even when its stored words are right.
static func judge_rows(lists: EndScreenLists, rows: EndScreenIconRows, collected: Dictionary, rescued: int) -> String:
	if rows == null:
		return "the escape screen draws no icon rows"
	var expected: Array[Dictionary] = lists.escape_rows(collected, rescued)
	if rows.row_count() != expected.size():
		return "the escape screen draws %d icon rows, not %d" % [rows.row_count(), expected.size()]
	for i: int in expected.size():
		var want: Dictionary = expected[i]
		if rows.heading_text(i) != want["heading"]:
			return "icon row %d is headed \"%s\", not \"%s\"" % [i, rows.heading_text(i), want["heading"]]
		var keys: Array[String] = []
		var counts: Array[String] = []
		for entry: Dictionary in want["entries"]:
			keys.append("%s/%s" % [entry["group"], entry["id"]])
			counts.append(str(entry["count"]))
		var drawn_counts: Array[String] = []
		for label: Label3D in rows.counts_in(i):
			drawn_counts.append(label.text)
		if rows.icon_keys(i) != keys or rows.icons_in(i).size() != keys.size():
			return "icon row \"%s\" draws %d icons %s, not %s" % [want["heading"], rows.icons_in(i).size(),
				rows.icon_keys(i), keys]
		if drawn_counts != counts:
			return "icon row \"%s\" counts %s, not %s" % [want["heading"], drawn_counts, counts]
	return ""
