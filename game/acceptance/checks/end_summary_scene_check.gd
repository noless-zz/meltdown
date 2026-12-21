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
## `<step>_destroyed_summary.png`, each after its screen has been drawn
## (`AcceptanceDrawnBase`, #2728). Each screen is given its words and rows
## by the same calls the game's own frame makes (`EscapeEndWiring.banked_rows`,
## `DestroyedWiring.lost_rows`), so the miners brought out carry their rank
## mark in the won run's picture as in the game (#2837). No word on the screen, the lists' headings
## included, may be one flat colour in its picture; where none can be taken the
## step says "not judged" and does not fail. Whether the end of a level and of a run read as a
## scene with pictures, and the banners as clear, stays the owner's headset check.

const CHECK: String = "end_summary_scene"
const LOOK_CHECK: GDScript = preload("res://acceptance/checks/shaft_choice_look_check.gd")


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func frame_work() -> Dictionary[String, Callable]:
	return {CHECK: _start}


static func _start(_step: AcceptanceStep, runner: AcceptanceRunner, frames: AcceptanceFrameHook) -> void:
	var base: AcceptanceDrawnBase = AcceptanceDrawnBase.begin(CHECK, runner, frames)
	base.run(frames, [_wait.bind(base, frames), _escaped.bind(base), _win.bind(base), _won.bind(base), _lose.bind(base),
		_lost.bind(base)] as Array[Callable])


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	return AcceptanceDrawnBase.judge(CHECK, runner, measurements)


## The escape screen with its prompt up; the screens are put back as the step ends.
static func _wait(base: AcceptanceDrawnBase, frames: AcceptanceFrameHook) -> String:
	var main: Node = base.runner.main
	var problem: String = LOOK_CHECK.wait_for_prompt(main)
	if problem != "":
		return problem
	var wiring: DestroyedWiring = _wiring(base)
	if wiring.escape.screen == null or wiring.screen == null:
		return "the scene has no end screen nodes"
	frames.on_end(func() -> void:
		wiring.screen.visible = false
		LOOK_CHECK._frame(main, {}))
	return ""


static func _wiring(base: AcceptanceDrawnBase) -> DestroyedWiring:
	return base.runner.main.get("destroyed") as DestroyedWiring


static func _session(base: AcceptanceDrawnBase) -> LocalSession:
	return base.runner.main.get("session") as LocalSession


## The escape between levels: the room up, the level's lists, no banner.
static func _escaped(base: AcceptanceDrawnBase) -> String:
	var end: EscapeEndWiring = _wiring(base).escape
	var session: LocalSession = _session(base)
	var scene: EndScreenScene = end.screen.scene()
	base.measured["escape_room_opacity"] = scene.opacity()
	if not end.screen.line_visible() or not scene.is_visible_in_tree():
		return "the escape screen does not stand in its room"
	if scene.opacity() < 0.99:
		return "with the fade dark the room is at %.2f" % scene.opacity()
	if scene.banner_kind() != EndScreenScene.BANNER_NONE:
		return "the escape from level 1 of 3 shows the %s banner" % scene.banner_kind()
	var problem: String = _rows_problem(end.screen.list_rows(), end.banked_rows(session))
	if problem != "":
		return "the escape summary %s" % problem
	return _shoot(base, "escape_summary", end.screen)


## The same screen told that the escape won the run.
static func _win(base: AcceptanceDrawnBase) -> String:
	var end: EscapeEndWiring = _wiring(base).escape
	var session: LocalSession = _session(base)
	var rows: Array[Dictionary] = end.banked_rows(session)
	if rows.is_empty():
		return "the escape flies no run, so the won run has no rows"
	end.screen.show_state(true, true, EscapeEndWiring.seconds_left(session), true, true, end.banked_lists(session),
		end.lists.base_prompt(true), rows)
	return ""


## The escape that wins the run: the won banner over the same lists.
static func _won(base: AcceptanceDrawnBase) -> String:
	var end: EscapeEndWiring = _wiring(base).escape
	var screen: EscapeScreen = end.screen
	var scene: EndScreenScene = screen.scene()
	base.measured["won_banner"] = scene.banner_text()
	base.measured["won_rank_bars"] = rank_bars(screen.list_rows())
	if not scene.banner_visible() or scene.banner_kind() != EndScreenScene.BANNER_WON \
			or scene.banner_text() != scene.look["won_text"]:
		return "a won run shows the banner \"%s\"" % scene.banner_text()
	var problem: String = _rows_problem(screen.list_rows(), end.banked_rows(_session(base)))
	if problem != "":
		return "the won run's summary %s" % problem
	return _shoot(base, "run_won", screen)


## The destroyed screen, where the escape's stood, told that the loss ended the
## run: the run's kept and this level's lost lists.
static func _lose(base: AcceptanceDrawnBase) -> String:
	var wiring: DestroyedWiring = _wiring(base)
	var session: LocalSession = _session(base)
	wiring.escape.screen.visible = false
	wiring.screen.transform = wiring.escape.screen.transform
	wiring.screen.show_state(true, true, true, wiring.lost_lists(session), wiring.escape.lists.base_prompt(true),
		wiring.lost_rows(session))
	return ""


## The loss that ends the run: those lists under the lost banner.
static func _lost(base: AcceptanceDrawnBase) -> String:
	var wiring: DestroyedWiring = _wiring(base)
	var scene: EndScreenScene = wiring.screen.scene()
	base.measured["lost_banner"] = scene.banner_text()
	if not scene.banner_visible() or scene.banner_kind() != EndScreenScene.BANNER_LOST \
			or scene.banner_text() != scene.look["lost_text"]:
		return "a lost run shows the banner \"%s\"" % scene.banner_text()
	var problem: String = _rows_problem(wiring.screen.list_rows(), wiring.lost_rows(_session(base)))
	if problem != "":
		return "the destroyed summary %s" % problem
	base.summary = "the escape summary, \"%s\" and \"%s\" stand in the lit room" % [base.measured["won_banner"],
		scene.banner_text()]
	return _shoot(base, "destroyed_summary", wiring.screen)


## "" when `rows` draw `expected`: each heading, per entry its icon and count,
## and the miners' rank mark with its bars where an entry has a rank.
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
		var ranks: Array[int] = []
		for entry: Dictionary in expected[i]["entries"]:
			if entry.has(EndScreenLists.RANK):
				ranks.append(int(entry[EndScreenLists.RANK]))
		var bars: Array[int] = []
		for mark: EndScreenRankMark in rows.rank_marks_in(i):
			bars.append(mark.bar_count())
		if bars != ranks:
			return "marks ranks %s under \"%s\", not %s" % [bars, expected[i]["heading"], ranks]
	return ""


## The bars of every rank mark `rows` draw, added up; 0 with no mark.
static func rank_bars(rows: EndScreenIconRows) -> int:
	var bars: int = 0
	for i: int in rows.row_count():
		for mark: EndScreenRankMark in rows.rank_marks_in(i):
			bars += mark.bar_count()
	return bars


## Draws the frame as the screens now stand, saves it as `<step>_<shot_name>.png`
## and judges the words on `screen` in it. Returns the problem, or "".
static func _shoot(base: AcceptanceDrawnBase, shot_name: String, screen: Node3D) -> String:
	if AcceptanceFrameHook.draws_here():
		RenderingServer.force_draw(true, 0.0)
	var taken: Dictionary = base.runner.screenshots.take_named(shot_name, AcceptanceFrameHook.draws_here())
	var shot: Dictionary = {"shot": str(taken.get("path", taken.get("skipped", "")))}
	base.measured["%s_screenshot" % shot_name] = shot["shot"]
	if taken.has("path"):
		var got: Variant = base.runner.screenshots.picture()["got"]  # The frame just saved.
		if got is Image:
			shot["image"] = got
	return LOOK_CHECK.words_problem(base, shot_name, shot, screen)
