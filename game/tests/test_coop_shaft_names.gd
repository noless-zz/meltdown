extends RefCounted

## Every co-op player's shaft panel says who picked (#2921, RUN-1, MP-1, MP-2,
## CMF-8): a vote reads as waiting on its card, and the shaft taken names the
## pilot who first voted for it on every headset for a moment, while the level is built no later
## than before. The flows run a host and a joiner over 127.0.0.1.

const RUN_SEED: int = 2921
const FRAME: float = 1.0 / 60.0
const TRIES: int = 3000
const WAIT_FRAMES: int = 2700


## A shaft panel under its own rig, open on `run`'s offer, without the dig.
static func _panel(run: RunWiring) -> ShaftChoiceWiring:
	var wiring: ShaftChoiceWiring = ShaftChoiceWiring.new()
	wiring.attach(Node3D.new())
	wiring.dig = null
	wiring.open(run, {})
	return wiring


static func _free(wiring: ShaftChoiceWiring) -> void:
	wiring.aiming.rig.free()


## One frame of `wiring`, with A held or not.
static func _frame(wiring: ShaftChoiceWiring, run: RunWiring, confirm: bool = false, seconds: float = FRAME) -> bool:
	wiring.set("_actions", {DevMenuModel.CONFIRM: confirm})
	return wiring.update(run, false, Transform3D.IDENTITY, true, seconds)


## Presses A on row `row`; true when the panel answered the restart.
static func _press(wiring: ShaftChoiceWiring, run: RunWiring, row: int) -> bool:
	_frame(wiring, run)
	wiring.model.highlight = row
	return _frame(wiring, run, true)


func test_a_joiners_pick_waits_on_its_card_until_one_is_taken() -> String:
	var joiner: CoopRun = CoopRun.new(RUN_SEED, false)
	joiner.own_ship = 1
	var wiring: ShaftChoiceWiring = _panel(joiner)
	var problem: String = _waits_then_names(wiring, joiner)
	_free(wiring)
	return problem


static func _waits_then_names(wiring: ShaftChoiceWiring, joiner: CoopRun) -> String:
	_frame(wiring, joiner)
	if wiring.panel.pick_text() != "":
		return "the panel says \"%s\" before any pick" % wiring.panel.pick_text()
	for row: int in [1, 0]:  # A second pick takes the words along.
		if _press(wiring, joiner, row):
			return "a pick that waits closed the panel"
		wiring.model.highlight = 1 - row  # Pointing elsewhere leaves them.
		_frame(wiring, joiner)
		if wiring.panel.pick_text() != "Waiting for the team" or wiring.model.noted != row:
			return "after picking row %d the panel says \"%s\" on row %d" % [row, wiring.panel.pick_text(), wiring.model.noted]
		if not is_equal_approx(wiring.panel.picks().position.x, wiring.panel.cards()[row].position.x):
			return "the words are not on the picked card"
	var other: String = wiring.model.kinds[1]
	joiner.take_host_choice(joiner.state.level_index, other, 0)
	if not _frame(wiring, joiner) or not wiring.naming():
		return "the panel did not answer the host's choice at once"
	if wiring.panel.pick_text() != "Pilot 1 picked this" or wiring.model.selected() != other or wiring.panel.prompt_text() != "":
		return "the panel says \"%s\" on %s with the prompt \"%s\"" % [wiring.panel.pick_text(), wiring.model.selected(),
			wiring.panel.prompt_text()]
	return ""


func test_the_name_shows_for_its_time_and_takes_no_press() -> String:
	var host: CoopRun = CoopRun.new(RUN_SEED, true)
	var wiring: ShaftChoiceWiring = _panel(host)
	var taken: bool = _press(wiring, host, 1)
	var said: String = wiring.panel.pick_text()
	host.begin_level()  # The next level is flown from here on; the name stays up over it.
	var seconds: float = float(wiring.look["picks"]["taken_seconds"])
	var shown: float = 0.0
	var pressed_again: bool = false
	while wiring.is_open() and shown < seconds * 2.0:
		pressed_again = _frame(wiring, host, int(shown / FRAME) % 2 == 0) or pressed_again
		shown += FRAME
	wiring.open(CoopRun.new(RUN_SEED, true), {})
	var fresh: bool = wiring.choosing() and not wiring.naming() and wiring.model.note == ""
	_free(wiring)
	if not taken or said != "You picked this":
		return "the host's own pick (taken: %s) reads \"%s\"" % [taken, said]
	if pressed_again or absf(shown - seconds) > FRAME * 2.0:
		return "the name showed %.2f s of %.2f, a press taken meanwhile: %s" % [shown, seconds, pressed_again]
	return "" if fresh else "the next choice opened with the last one's name"


func test_a_solo_pick_closes_at_once_without_a_name() -> String:
	var run: RunWiring = RunWiring.new(RUN_SEED)
	var wiring: ShaftChoiceWiring = _panel(run)
	var taken: bool = _press(wiring, run, 0)
	var problem: String = "" if taken and not wiring.is_open() and not wiring.panel.visible \
		else "a solo pick (taken: %s) left the panel open" % taken
	_free(wiring)
	return problem


func test_the_words_stay_over_their_card_and_clear_of_the_title() -> String:
	var host: CoopRun = CoopRun.new(RUN_SEED, true)
	var wiring: ShaftChoiceWiring = _panel(host)
	_frame(wiring, host)
	var picks: Dictionary = wiring.look["picks"]
	var problem: String = ""
	for words: String in [picks["waiting_text"], ShaftPanelPicks.taken_text(picks, 3, 0), ShaftPanelPicks.taken_text(picks, 0, 0)]:
		for kind: String in wiring.model.kinds:
			wiring.model.put_note(kind, words)
			wiring.panel.show_model(wiring.model, true)
			var boxes: Array[Rect2] = wiring.panel.picks().boxes()
			var title: Rect2 = ShaftPanelWords.box(wiring.panel.get_node("Title") as Label3D)
			if not boxes[1].encloses(boxes[0]):
				problem = "\"%s\" takes %s, its strip is %s" % [words, boxes[0], boxes[1]]
			elif boxes[1].intersects(title):
				problem = "\"%s\" at %s lies over the title at %s" % [words, boxes[1], title]
	_free(wiring)
	return problem


func test_a_text_row_carries_the_words_too() -> String:
	var run: CoopRun = CoopRun.new(RUN_SEED, true)
	var model: ShaftPanelModel = ShaftPanelModel.build(run.escape_for_choice({}), run.shafts, ShaftPanelLook.FALLBACK)
	var panel: ShaftPanel = ShaftPanel.new()
	model.put_note(model.kinds[1], "Pilot 2 picked this")
	panel.show_model(model, true)
	var texts: PackedStringArray = panel.shaft_texts()
	panel.free()
	return "" if texts[1].ends_with(" - Pilot 2 picked this") and not texts[0].contains("picked") else "the rows read %s" % texts


func test_the_picks_block_is_checked_and_matches_the_fallback() -> String:
	if ShaftPanelLook.load_file()["picks"] != ShaftPanelPicks.FALLBACK:
		return "the shipped block differs from the fallback: %s" % [ShaftPanelLook.load_file()["picks"]]
	var bad: Dictionary[String, Variant] = {"waiting_text": "", "taken_text": "picked", "pilot_text": "Pilot",
		"taken_seconds": true, "font_size": 400, "strip_color": [2, 0, 0], "extra": 1}
	for key: String in bad:
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ShaftPanelLook.DEFAULT_FILE))
		(data["picks"] as Dictionary)[key] = bad[key]
		var error: String = str(ShaftPanelLook.parse(JSON.stringify(data)).get("error", ""))
		if not error.contains("picks." + key):
			return "a bad picks.%s gave the error \"%s\"" % [key, error]
	return ""


func test_both_panels_name_the_joiner_after_the_joiners_pick() -> String:
	return _flow(true)


func test_both_panels_name_the_host_after_the_hosts_pick() -> String:
	return _flow(false)


## Flow: both players escape level 1 and their panels open; one votes through
## their own panel, then the other for the same shaft; both panels name the first
## while both go on to level 2.
static func _flow(joiner_picks: bool) -> String:
	var pair: AcceptanceCoopRunPair = AcceptanceCoopRunPair.new()
	var problem: String = pair.start(RUN_SEED)
	if problem == "":
		var panels: Array[ShaftChoiceWiring] = [_panel(pair.host.coop_run), _panel(pair.bot.coop_run)]
		problem = _pick_and_move_on(pair, panels, joiner_picks)
		for wiring: ShaftChoiceWiring in panels:
			_free(wiring)
	pair.stop()
	return problem


static func _pick_and_move_on(pair: AcceptanceCoopRunPair, panels: Array[ShaftChoiceWiring], joiner_picks: bool) -> String:
	var host_run: CoopRun = pair.host.coop_run
	var bot_run: CoopRun = pair.bot.coop_run
	var kind: String = panels[0].model.kinds[1]
	var first: int = 1 if joiner_picks else 0
	var runs: Array[CoopRun] = [host_run, bot_run]
	CoopNextLevel.follow(pair.host)
	if _press(panels[first], runs[first], 1) or panels[first].panel.pick_text() != "Waiting for the team":
		return "the first voter's panel says \"%s\"" % panels[first].panel.pick_text()
	if _host_answers(pair, panels[0], func() -> bool: return host_run.vote.votes.size() == 1) or host_run.vote.votes.size() != 1:
		return "the host has the votes %s and chose \"%s\"" % [host_run.vote.votes, host_run.chose]
	if _press(panels[1 - first], runs[1 - first], 1):
		return "the last vote closed its own panel before the count"
	if not _host_answers(pair, panels[0], func() -> bool: return false) or host_run.chose != kind:
		return "the host's panel did not take %s" % kind
	# The scene builds the next level on the frame after the answer: no wait for the name.
	var bot_answered: Array[bool] = [false]
	pair.on_bot_followed = func() -> void:
		if not bot_answered[0]:
			bot_answered[0] = _frame(panels[1], bot_run)
	var problem: String = pair.move_on()
	if problem != "":
		return problem
	if not bot_answered[0] or not panels[0].naming() or not panels[1].naming():
		return "level 2 started with the names gone (host %s, joiner %s)" % [panels[0].naming(), panels[1].naming()]
	var said: Array[String] = [panels[0].panel.pick_text(), panels[1].panel.pick_text()]
	var expected: Array[String] = ["You picked this", "Pilot 1 picked this"]
	if joiner_picks:
		expected = ["Pilot 2 picked this", "You picked this"]
	if said != expected or panels[0].model.selected() != kind or panels[1].model.selected() != kind:
		return "the panels say %s on %s and %s" % [said, panels[0].model.selected(), panels[1].model.selected()]
	return ""


## Frames of both players until the host's panel closes on the team's choice (true) or `done`.
static func _host_answers(pair: AcceptanceCoopRunPair, panel: ShaftChoiceWiring, done: Callable) -> bool:
	for tries: int in TRIES:
		CoopNextLevel.follow(pair.bot)
		pair.tick()
		CoopNextLevel.follow(pair.host)
		if _frame(panel, pair.host.coop_run):
			return true
		if done.call():
			return false
		OS.delay_msec(1)
	return false


## In the main scene the level is built on the frame after the press, as in a
## solo run (#1980), with only the still panel up over the dark; the fade in
## starts once the name's time is over.
func test_the_level_is_built_on_the_next_frame_behind_the_name() -> String:
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	main.get_node("XRRig").call("build")
	main.call("_ready")
	var problem: String = _build_behind_the_name(main)
	main.free()
	return problem


static func _build_behind_the_name(main: Node) -> String:
	var level_start: LevelStart = main.get("level_start")
	var escape: EscapeEndWiring = (main.get("destroyed") as DestroyedWiring).escape
	level_start.choose("run:12345")
	var run: CoopRun = CoopRun.new(12345, true)
	level_start.run = run
	escape.run = run
	main.call("restart_level")
	escape.sequence.state = DestroyedSequence.State.RESTARTED  # As the escape screen's press leaves it: dark.
	escape.sequence.elapsed = 0.0
	var choice: ShaftChoiceWiring = escape.choice
	choice.open(run, {})
	var waited: int = 0
	while not choice.choosing() and waited < WAIT_FRAMES:
		_main_frame(main, false)
		waited += 1
	_main_frame(main, false)
	var fade: FadeOverlay = main.get("fade_overlay")
	var before: LocalSession = main.get("session")
	_main_frame(main, true)
	if main.get("session") != before or not bool(main.get("level_build_held")) or choice.dig.visible or not choice.panel.visible:
		return "the press's frame: built %s, held %s, dig %s, panel %s" % [main.get("session") != before,
			main.get("level_build_held"), choice.dig.visible, choice.panel.visible]
	_main_frame(main, false)
	if main.get("session") == before:
		return "the level was not built on the next frame"
	var shown: float = 0.0
	while choice.is_open() and shown < 10.0:
		if fade.get_alpha() < 1.0 or not choice.panel.visible or choice.dig.visible:
			return "after %.2f s the name shows over a fade of %.2f" % [shown, fade.get_alpha()]
		_main_frame(main, false)
		shown += FRAME
	_main_frame(main, false)
	if absf(shown - float(choice.look["picks"]["taken_seconds"])) > FRAME * 2.0 or fade.get_alpha() >= 1.0:
		return "the name showed %.2f s and left the fade at %.2f" % [shown, fade.get_alpha()]
	return ""


static func _main_frame(main: Node, confirm: bool) -> void:
	var values: Dictionary = ControllerSampler.idle_values()
	values["buttons"] = {DestroyedWiring.RESTART_BUTTON: true} if confirm else {}
	main.call("apply_controls", values)
	main.call("advance_frame", FRAME)
