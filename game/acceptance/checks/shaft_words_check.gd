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
## drawn and saved as `<step id>_open.png`; a screenshot that cannot be taken
## is noted and never fails the step.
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


static func _judge(step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	if not runner.flown():
		return [AcceptanceReport.RESULT_FAIL, "no replay was flown"]
	var main: Node = runner.main
	var destroyed: DestroyedWiring = main.get("destroyed") as DestroyedWiring
	var level_start: LevelStart = main.get("level_start") as LevelStart
	if destroyed == null or level_start == null or level_start.run == null or not level_start.run.active():
		return [AcceptanceReport.RESULT_FAIL, "the scene flies no run"]
	var waited: int = 0
	while not destroyed.escape.sequence.prompt_shown() and waited < LOOK_CHECK.WAIT_FRAMES:
		LOOK_CHECK._frame(main, {})
		waited += 1
	if not destroyed.escape.sequence.prompt_shown():
		return [AcceptanceReport.RESULT_FAIL, "the escape screen's prompt never showed"]
	LOOK_CHECK._frame(main, {})
	LOOK_CHECK._frame(main, {DestroyedWiring.RESTART_BUTTON: true})
	var choice: ShaftChoiceWiring = destroyed.escape.choice
	if not choice.is_open() or choice.panel == null:
		return [AcceptanceReport.RESULT_FAIL, "A on the escape screen did not open the shaft choice"]
	if not AcceptanceShaftChoiceCheck.wait_for_panel(main, choice):
		return [AcceptanceReport.RESULT_FAIL, "the shaft panel never showed after the dig"]
	LOOK_CHECK._frame(main, {})
	var verdict: Array = judge_open(choice, level_start.run.shafts, measurements)
	_send_places(choice.panel)
	measurements["screenshot"] = LOOK_CHECK._screenshot(runner, step.id)
	if verdict[0] == AcceptanceReport.RESULT_PASS:
		var moving: String = _moving_problem(main, choice, level_start.comfort, measurements, func(shot: String) -> String:
			_send_places(choice.panel)
			return LOOK_CHECK._screenshot(runner, "%s_%s" % [step.id, shot]))
		if moving != "":
			verdict = [AcceptanceReport.RESULT_FAIL, moving]
	choice.close()
	return verdict


## What is wrong with how the open panel's objects move, or "". `shoot` saves a
## picture by name and returns its path or why there is none.
static func _moving_problem(main: Node, choice: ShaftChoiceWiring, comfort: ComfortWiring, measurements: Dictionary,
		shoot: Callable) -> String:
	var before: int = comfort.number
	main.call("set_comfort_preset", STILL_PRESET)
	var problem: String = ""
	var moved: Array[int] = _moved_over(main, choice)
	if not moved.is_empty():
		problem = "on preset %d the objects of cards %s moved" % [STILL_PRESET, moved]
	main.call("set_comfort_preset", MOVING_PRESET)
	var shots: Array[String] = [shoot.call("moving_1")]
	moved = _moved_over(main, choice)
	shots.append(shoot.call("moving_2"))
	main.call("set_comfort_preset", before)
	measurements["moving_card"] = choice.model.kinds[choice.model.highlight]
	measurements["moving_screenshots"] = shots
	if problem == "" and moved != [choice.model.highlight]:
		problem = "on preset %d the objects of cards %s moved, expected only the pointed card %d" % [MOVING_PRESET,
			moved, choice.model.highlight]
	return problem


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


## Sends the places set since the last drawn frame to the renderer. The scene
## tree does it between frames, but the picture is forced inside one.
static func _send_places(node: Node) -> void:
	if node is Node3D and node.is_inside_tree():
		(node as Node3D).force_update_transform()
	for child: Node in node.get_children():
		_send_places(child)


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
