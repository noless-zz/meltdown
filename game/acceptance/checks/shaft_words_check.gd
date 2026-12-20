extends RefCounted

## The `shaft_words` check (#2566, RUN-1, RUN-6, CRF-7, DEV-7, decision record
## 0005), lane-c's file under `acceptance/checks/`. In `suites/m6/story.json`:
##
##     {"id": "shaft_words", "run": 12345,
##      "replay": "res://acceptance/replays/run_advances.replay",
##      "checks": ["outcome", "no_script_errors", "shaft_words"]}
##
## After the replay escapes the run's first level, it opens the shaft choice
## between levels as `shaft_choice_look` does (the escape screen's prompt,
## then A). Every card must show, in words and colour, what its shaft changes:
## `ShaftPanelLines.for_shaft` on the run's own `ShaftOffer` values, one line
## per gauge, no two words on a card may lie over each other (#2724), and the
## key line must stand under the cards. The open panel is
## photographed as `<step id>_open.png` once it has been drawn
## (`AcceptanceDrawnBase`, #2728), and no word on a card may be one flat colour in
## it; a screenshot that cannot be taken is noted and never fails the step.
##
## Then the pointed card's object must move and nothing else (#2656, CMF-3,
## CMF-8): on preset 1 a stretch of frames leaves every part in place, on
## preset 3 the same stretch moves parts of the pointed card only. Two pictures
## of it, `SHOT_FRAMES` apart, are saved as `<step id>_moving_1_open.png` and
## `_moving_2_open.png`. The step's preset is put back and the panel is closed
## without choosing.
## Whether the words are clear without asking stays the owner's headset call
## (checklist step `shaft_choice`, g6).

const CHECK: String = "shaft_words"
const LOOK_CHECK: GDScript = preload("res://acceptance/checks/shaft_choice_look_check.gd")
## Frames between the two pictures of the moving card: 3 s, far from a whole
## round of any shipped movement, so the pictures differ.
const SHOT_FRAMES: int = 180
const STILL_PRESET: int = 1
const MOVING_PRESET: int = 3


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func frame_work() -> Dictionary[String, Callable]:
	return {CHECK: _start}


static func _start(step: AcceptanceStep, runner: AcceptanceRunner, frames: AcceptanceFrameHook) -> void:
	var base: AcceptanceDrawnBase = AcceptanceDrawnBase.begin(CHECK, runner, frames)
	base.run(frames, [_open.bind(base, frames), _read.bind(base, step.id), _hold_still.bind(base),
		_move.bind(base, step.id), _shoot_moved.bind(base, step.id)] as Array[Callable])


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	return AcceptanceDrawnBase.judge(CHECK, runner, measurements)


## The open panel; the step's preset is put back as the step ends.
static func _open(base: AcceptanceDrawnBase, frames: AcceptanceFrameHook) -> String:
	var main: Node = base.runner.main
	var problem: String = LOOK_CHECK.open_panel(main, frames)
	if problem == "":
		frames.on_end(main.set_comfort_preset.bind((main.get("level_start") as LevelStart).comfort.number))
	return problem


static func _read(base: AcceptanceDrawnBase, step_id: String) -> String:
	var main: Node = base.runner.main
	var choice: ShaftChoiceWiring = LOOK_CHECK.choice_of(main)
	var verdict: Array = judge_open(choice, (main.get("level_start") as LevelStart).run.shafts, base.measured)
	var shot: Dictionary = LOOK_CHECK.photograph(base.runner, "%s_open" % step_id)
	base.measured["screenshot"] = shot["shot"]
	if verdict[0] != AcceptanceReport.RESULT_PASS:
		return verdict[1]
	base.summary = verdict[1]
	return LOOK_CHECK.cards_problem(base, "open", shot, choice)


static func _hold_still(base: AcceptanceDrawnBase) -> String:
	var main: Node = base.runner.main
	main.call("set_comfort_preset", STILL_PRESET)
	var moved: Array[int] = _moved_over(main, LOOK_CHECK.choice_of(main))
	main.call("set_comfort_preset", MOVING_PRESET)
	return "" if moved.is_empty() else "on preset %d the objects of cards %s moved" % [STILL_PRESET, moved]


## The first picture of the moving card, then the frames up to the second.
static func _move(base: AcceptanceDrawnBase, step_id: String) -> String:
	var choice: ShaftChoiceWiring = LOOK_CHECK.choice_of(base.runner.main)
	var pointed: int = choice.model.highlight
	base.measured["moving_card"] = choice.model.kinds[pointed]
	base.measured["moving_screenshots"] = []
	var problem: String = _shoot_moving(base, step_id, 1)
	if problem != "":
		return problem
	var moved: Array[int] = _moved_over(base.runner.main, choice)
	return "" if moved == [pointed] else "on preset %d the objects of cards %s moved, expected only the pointed card %d" % [
		MOVING_PRESET, moved, pointed]


static func _shoot_moved(base: AcceptanceDrawnBase, step_id: String) -> String:
	return _shoot_moving(base, step_id, 2)


static func _shoot_moving(base: AcceptanceDrawnBase, step_id: String, number: int) -> String:
	var shot: Dictionary = LOOK_CHECK.photograph(base.runner, "%s_moving_%d_open" % [step_id, number])
	(base.measured["moving_screenshots"] as Array).append(shot["shot"])
	return LOOK_CHECK.cards_problem(base, "moving_%d" % number, shot, LOOK_CHECK.choice_of(base.runner.main))


## The cards whose parts stand elsewhere after `SHOT_FRAMES` frames.
static func _moved_over(main: Node, choice: ShaftChoiceWiring) -> Array[int]:
	var cards: Array[ShaftPanelCard] = choice.panel.cards()
	var from: Array[Array] = []
	for card: ShaftPanelCard in cards:
		from.append(card.part_places())
	for frame: int in SHOT_FRAMES:
		LOOK_CHECK._frame(main, {})
	var moved: Array[int] = []
	for i: int in cards.size():
		if cards[i].part_places() != from[i]:
			moved.append(i)
	return moved


## Whether each card of the open `choice` says what its shaft of `shafts`
## changes, in the colours of its tone and with no word over another, and the
## key stands under the cards.
static func judge_open(choice: ShaftChoiceWiring, shafts: ShaftOffer, measurements: Dictionary) -> Array:
	var model: ShaftPanelModel = choice.model
	var cards: Array[ShaftPanelCard] = choice.panel.cards()
	var look: Dictionary = ShaftPanelLook.load_file()
	if cards.size() != model.shaft_count or cards.is_empty():
		return [AcceptanceReport.RESULT_FAIL, "%d shafts offered, %d cards drawn" % [model.shaft_count, cards.size()]]
	var read: Array[String] = []
	for i: int in cards.size():
		var kind: String = model.kinds[i]
		var want: Array[Dictionary] = ShaftPanelLines.for_shaft(look["lines"], shafts.risks[kind], shafts.rewards[kind])
		var shown: Array[Array] = cards[i].lines_shown()
		var texts: PackedStringArray = PackedStringArray()
		for line: Array in shown:
			texts.append(line[0])
		read.append("%s: %s" % [kind, " / ".join(texts)])
		if shown.size() != want.size():
			return [AcceptanceReport.RESULT_FAIL, "%s shows %d lines, expected %d" % [kind, shown.size(), want.size()]]
		for j: int in want.size():
			if shown[j] != [want[j]["text"], want[j]["color"], want[j]["color"]]:
				return [AcceptanceReport.RESULT_FAIL, "%s shows %s, expected \"%s\" in its %s colour" % [kind,
					shown[j], want[j]["text"], want[j]["tone"]]]
		var overlap: String = ShaftPanelWords.overlap(cards[i])
		if overlap != "":
			return [AcceptanceReport.RESULT_FAIL, "on the %s card %s" % [kind, overlap]]
	measurements["lines"] = read
	measurements["key"] = choice.panel.key_text()
	if choice.panel.key_text() != look["lines"]["key_text"]:
		return [AcceptanceReport.RESULT_FAIL, "the key under the cards reads \"%s\"" % choice.panel.key_text()]
	return [AcceptanceReport.RESULT_PASS, "; ".join(read)]
