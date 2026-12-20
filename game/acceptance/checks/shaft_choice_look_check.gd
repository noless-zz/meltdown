extends RefCounted

## The `shaft_choice_look` check (#1320, RUN-2, GFX-2, PLT-2, CMF-8, decision
## records 0005 and 0012), lane-b's file under `acceptance/checks/`. In
## `suites/m6/effects.json`:
##
##     {"id": "shaft_choice_look", "run": 12345,
##      "replay": "res://acceptance/replays/run_advances.replay",
##      "checks": ["outcome", "no_script_errors", "shaft_choice_look"]}
##
## The step's run has the shipped shafts (`AcceptanceRunStep.begin`). After the
## replay escapes the run's first level, scripted controller values
## go through the scene's own `apply_controls` and `advance_frame` until the
## escape screen's prompt shows, then A opens the shaft choice. Every offered
## shaft must stand as a card with its look's parts and one gauge per entry of
## the shapes file, and any row that is not a shaft must sit below them. The
## open panel is photographed as `<step id>_open.png` beside the replay
## screenshots, once it has been drawn (`AcceptanceDrawnBase`, #2728): in the
## frame that opens it its labels have no letters yet. No word on a card may be
## one flat colour in the picture; where none can be taken the step says "not
## judged" and does not fail. The panel is closed again without choosing. Whether
## the shafts can be told apart without reading stays human-checked in the headset.

const CHECK: String = "shaft_choice_look"
## The escape screen's fade and hold are a few seconds; 30 s of frames is ample.
const WAIT_FRAMES: int = 1800
const SHOT_FOLDER: String = "m6"


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func frame_work() -> Dictionary[String, Callable]:
	return {CHECK: _start}


static func _start(step: AcceptanceStep, runner: AcceptanceRunner, frames: AcceptanceFrameHook) -> void:
	var base: AcceptanceDrawnBase = AcceptanceDrawnBase.begin(CHECK, runner, frames)
	base.run(frames, [open_panel.bind(runner.main, frames), _look.bind(base, step.id)] as Array[Callable])


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	return AcceptanceDrawnBase.judge(CHECK, runner, measurements)


static func _look(base: AcceptanceDrawnBase, step_id: String) -> String:
	var choice: ShaftChoiceWiring = choice_of(base.runner.main)
	var verdict: Array = judge_open(choice, base.measured)
	var shot: Dictionary = photograph(base.runner, "%s_open" % step_id)
	base.measured["screenshot"] = shot["shot"]
	if verdict[0] != AcceptanceReport.RESULT_PASS:
		return verdict[1]
	base.summary = verdict[1]
	return cards_problem(base, "open", shot, choice)


## Frames until the escape screen's prompt shows. Returns why it did not, or "".
static func wait_for_prompt(main: Node) -> String:
	var destroyed: DestroyedWiring = main.get("destroyed") as DestroyedWiring
	var level_start: LevelStart = main.get("level_start") as LevelStart
	if destroyed == null or level_start == null or level_start.run == null or not level_start.run.active():
		return "the scene flies no run"
	var waited: int = 0
	while not destroyed.escape.sequence.prompt_shown() and waited < WAIT_FRAMES:
		_frame(main, {})
		waited += 1
	return "" if destroyed.escape.sequence.prompt_shown() else "the escape screen's prompt never showed"


## Waits for the prompt and opens the shaft choice with A; it is closed again
## without choosing as the step ends. Returns what went wrong, or "".
static func open_choice(main: Node, frames: AcceptanceFrameHook) -> String:
	var problem: String = wait_for_prompt(main)
	if problem != "":
		return problem
	_frame(main, {})
	_frame(main, {DestroyedWiring.RESTART_BUTTON: true})
	var choice: ShaftChoiceWiring = choice_of(main)
	if not choice.is_open():
		return "A on the escape screen did not open the shaft choice"
	frames.on_end(choice.close)
	return ""


## `open_choice`, then the carrier's dig, until the shaft panel shows.
static func open_panel(main: Node, frames: AcceptanceFrameHook) -> String:
	var problem: String = open_choice(main, frames)
	if problem != "":
		return problem
	var choice: ShaftChoiceWiring = choice_of(main)
	if choice.panel == null or not AcceptanceShaftChoiceCheck.wait_for_panel(main, choice):
		return "the shaft panel never showed after the dig"
	_frame(main, {})
	return ""


static func choice_of(main: Node) -> ShaftChoiceWiring:
	return (main.get("destroyed") as DestroyedWiring).escape.choice


## Whether the open `choice` draws its shafts as things with gauges and the
## other rows apart below them.
static func judge_open(choice: ShaftChoiceWiring, measurements: Dictionary) -> Array:
	var model: ShaftPanelModel = choice.model
	var cards: Array[ShaftPanelCard] = choice.panel.cards()
	measurements["offered"] = ",".join(model.kinds.slice(0, model.shaft_count))
	measurements["looks"] = ",".join(model.looks.slice(0, model.shaft_count))
	if choice.shapes.error != "":
		return [AcceptanceReport.RESULT_FAIL, "the shapes file was refused: %s" % choice.shapes.error]
	if cards.size() != model.shaft_count:
		return [AcceptanceReport.RESULT_FAIL, "%d shafts offered, %d drawn as things" % [model.shaft_count, cards.size()]]
	for i: int in cards.size():
		if cards[i].part_count() == 0 or cards[i].fill_lengths().size() != choice.shapes.gauges.size():
			return [AcceptanceReport.RESULT_FAIL, "shaft %s shows %d parts and %d gauges" % [model.kinds[i],
				cards[i].part_count(), cards[i].fill_lengths().size()]]
	var points: Dictionary[String, Vector3] = choice.panel.entry_points()
	for row: int in range(model.shaft_count, model.kinds.size()):
		for card: ShaftPanelCard in cards:
			if points[model.kinds[row]].y >= card.position.y - choice.shapes.lengths["plate_drop_m"]:
				return [AcceptanceReport.RESULT_FAIL, "the row %s is not below the shafts" % model.kinds[row]]
	return [AcceptanceReport.RESULT_PASS, "%d shafts drawn as %s" % [cards.size(), measurements["looks"]]]


## Draws the frame and saves it as `file`.png: {"shot" (the path, or why there
## is none), "image" (only when there is one)}.
static func photograph(runner: AcceptanceRunner, file: String) -> Dictionary:
	if DisplayServer.get_name() == "headless":
		return {"shot": "skipped: headless display, nothing is drawn"}
	RenderingServer.force_draw(true, 0.0)
	var got: Variant = runner.screenshots.grab.call() if runner.screenshots.grab.is_valid() else "nothing to take it with"
	if not got is Image:
		return {"shot": "skipped: %s" % str(got)}
	var folder: String = runner.screenshots.dir.path_join(SHOT_FOLDER)
	DirAccess.make_dir_recursive_absolute(folder)
	var path: String = folder.path_join("%s.png" % file)
	var error: Error = (got as Image).save_png(path)
	return {"shot": path if error == OK else "skipped: cannot write %s: %s" % [path, error_string(error)], "image": got}


## `words_problem` of `choice`'s cards in the picture `shot` (`photograph`).
static func cards_problem(base: AcceptanceDrawnBase, what: String, shot: Dictionary, choice: ShaftChoiceWiring) -> String:
	for card: ShaftPanelCard in choice.panel.cards():
		var problem: String = words_problem(base, "%s_%s" % [what, card.name], shot, card)
		if problem != "":
			return problem
	return ""


## The shown word under `shown` that is one flat colour in the picture `shot`
## (`photograph`), said as a problem, or "". Without an image the base notes
## that the pictures were not judged. `what` names the picture in the report.
static func words_problem(base: AcceptanceDrawnBase, what: String, shot: Dictionary, shown: Node3D) -> String:
	var camera: Camera3D = shown.get_viewport().get_camera_3d() if shown.is_inside_tree() else null
	if not shot.has("image") or camera == null:
		base.unjudged = "; the pictures were not judged (%s)" % (shot["shot"] if camera != null or not shot.has("image") \
			else "no camera draws them")
		return ""
	var image: Image = shot["image"]
	var plainest: Dictionary = AcceptanceBoardShot.measure_card(image,
		AcceptanceWallView.drawn_with(camera, camera.global_transform, image), shown)
	base.measured["plainest_words_%s" % what] = plainest
	var problem: String = AcceptanceBoardPicture.problem("\"%s\"" % plainest["words"], plainest)
	return "" if problem == "" else "in the picture %s, %s" % [what, problem]


static func _frame(main: Node, buttons: Dictionary) -> void:
	var values: Dictionary = ControllerSampler.idle_values()
	values["buttons"] = buttons.duplicate()
	main.call("apply_controls", values)
	main.call("advance_frame", ShipState.TICK_DT)
