extends RefCounted

## The m6 `pickup_marks` and `console_pickups` steps count only their own
## flight (#1861, CRW-1, SLV-1, DEV-6, DEV-8). On the headset's m6 run the
## runner flew every suite in one scene: `pickup_marks` read "2 marks for 1
## component" and `console_pickups` "Miner aboard: 1" twice, because the views'
## counts still held an earlier step's flight of the same replay. In CI each
## step ran alone from a fresh scene, which hid it. The game was right: one
## mark per pickup, one cue per rescue, the count going up within a level.

const PickupMarksCheck := preload("res://acceptance/checks/pickup_marks_check.gd")
const ConsolePickupsCheck := preload("res://acceptance/checks/console_pickups_check.gd")
## In the order the device run flies them: effects.json before look.json.
const STEP_IDS: Array[String] = ["pickup_marks", "console_pickups"]
## Each flight escapes after about 10,500 ticks; the runner flies one per frame.
const FRAME_LIMIT: int = 60000


func test_a_pickup_gives_exactly_one_mark() -> String:
	var view: ComponentView = ComponentView.new()
	var taken: SimEvent = SimEvent.new(SimEvent.Kind.COMPONENT_COLLECTED, 0, 0.0, Vector3(1, 0, -4))
	taken.component = "cell_salts"
	var others: SimEvent = SimEvent.new(SimEvent.Kind.COMPONENT_COLLECTED, 1, 0.0, Vector3(3, 0, -4))
	others.component = "cell_salts"
	view.feed([taken, others] as Array[SimEvent], 0)
	view.feed([] as Array[SimEvent], 0)
	var started: int = view.marks.started_count
	view.free()
	if started != 1:
		return "one pickup by the local ship started %d marks" % started
	return ""


func test_two_miners_rescued_in_one_level_are_both_cued() -> String:
	var tally: StatusPanelTally = StatusPanelTally.new(StatusPanelLook.FALLBACK, {"cell_salts": "Cell Salts"})
	var cues: ConsoleCues = ConsoleCues.new()
	_frame(tally, cues, {}, 0)
	_frame(tally, cues, {"cell_salts": 1}, 0)
	_frame(tally, cues, {"cell_salts": 1}, 1)
	_frame(tally, cues, {"cell_salts": 1}, 1)
	_frame(tally, cues, {"cell_salts": 1}, 2)
	var miners: Array[String] = []
	for entry: String in cues.started:
		if entry.begins_with(CockpitReadout.MINERS):
			miners.append(entry)
	var want: Array[String] = ["%s: %s" % [CockpitReadout.MINERS, cues.look.texts["miners_text"].replace("{count}", "1")],
		"%s: %s" % [CockpitReadout.MINERS, cues.look.texts["miners_text"].replace("{count}", "2")]]
	if miners != want or tally.miner_confirmations != 2:
		return "two rescues cued %s and confirmed %d" % [miners, tally.miner_confirmations]
	var verdict: Array = ConsolePickupsCheck.judge(cues.started, cues.look, tally.miner_confirmations,
		tally.collected_confirmations)
	if verdict[0] != AcceptanceReport.RESULT_PASS:
		return "the check gave %s" % [verdict]
	return ""


## The headset's sequence: a flight rescues a miner and takes a heap, the next
## level starts from none, and the step's own flight does the same again.
func test_an_earlier_flight_is_not_counted() -> String:
	var tally: StatusPanelTally = StatusPanelTally.new(StatusPanelLook.FALLBACK, {"cell_salts": "Cell Salts"})
	var cues: ConsoleCues = ConsoleCues.new()
	var marks: PickupMarks = PickupMarks.new()
	var leave: MinerLeave = MinerLeave.new()
	leave.configure({}, BoxMesh.new(), MinerPod.new())
	_fly(tally, cues, marks, leave)
	_fly(tally, cues, marks, leave)
	var stale: Array = ConsolePickupsCheck.judge(cues.started, cues.look, tally.miner_confirmations,
		tally.collected_confirmations)
	var stale_marks: Array = PickupMarksCheck.judge(marks, leave, 1, 1)
	# What `AcceptancePickupCounts.begin` does to the scene's views as a step starts.
	cues.step_mark = cues.started_count
	AcceptancePickupCounts.restart_tally(tally)
	AcceptancePickupCounts.restart_marks(marks)
	AcceptancePickupCounts.restart_leave(leave)
	_fly(tally, cues, marks, leave)
	var fresh: Array = ConsolePickupsCheck.judge(cues.since(cues.step_mark), cues.look, tally.miner_confirmations,
		tally.collected_confirmations)
	var fresh_marks: Array = PickupMarksCheck.judge(marks, leave, 1, 1)
	marks.free()
	leave.free()
	# Without a fresh start the checks fail as the headset did.
	if stale[0] != AcceptanceReport.RESULT_FAIL or not str(stale[1]).contains("Miners cue 2 reads"):
		return "two flights counted together gave %s" % [stale]
	if stale_marks[0] != AcceptanceReport.RESULT_FAIL or not str(stale_marks[1]).contains("2 marks for 1"):
		return "two flights' marks counted together gave %s" % [stale_marks]
	if fresh[0] != AcceptanceReport.RESULT_PASS:
		return "the step's own flight gave %s" % [fresh]
	if fresh_marks[0] != AcceptanceReport.RESULT_PASS:
		return "the step's own marks gave %s" % [fresh_marks]
	return ""


func test_a_step_start_zeroes_the_scene_read_outs() -> String:
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	main.get_node("XRRig").call("build")
	main.call("_ready")
	var combat: CombatWiring = main.get("combat") as CombatWiring
	var panel: StatusPanel = main.get("status_panel") as StatusPanel
	combat.component_view.marks.started_count = 3
	combat.component_view.marks.drawn_count = 3
	combat.miner_view.leave.started_count = 2
	combat.console_cues.started.append("miners: Miner aboard: 1")
	combat.console_cues.started_count += 1
	panel.tally_row.tally.miner_confirmations = 2
	panel.tally_row.tally.collected_confirmations = 4
	AcceptanceRunStep.begin(main, AcceptanceStep.new())
	var left: Array = [combat.component_view.marks.started_count, combat.component_view.marks.drawn_count,
		combat.miner_view.leave.started_count, combat.console_cues.since(combat.console_cues.step_mark).size(),
		panel.tally_row.tally.miner_confirmations, panel.tally_row.tally.collected_confirmations]
	main.free()
	if left != [0, 0, 0, 0, 0, 0]:
		return "a new step found marks, drawn, boardings, cues, rescues, rises %s" % [left]
	return ""


func test_both_steps_pass_one_after_another_in_one_scene() -> String:
	var found: Array[AcceptanceSuite] = AcceptanceSuite.load_named("m6")
	if found.size() != 1 or found[0].error != "":
		return "m6 could not be read"
	var suite: AcceptanceSuite = AcceptanceSuite.new()
	suite.name = "m6"
	for id: String in STEP_IDS:
		for step: AcceptanceStep in found[0].steps:
			if step.id == id:
				suite.steps.append(step)
	if suite.steps.size() != STEP_IDS.size():
		return "m6 holds %d of the steps %s" % [suite.steps.size(), STEP_IDS]
	var runner: AcceptanceRunner = AcceptanceRunner.new()
	runner.quit_callback = func(_code: int) -> void: pass
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	main.get_node("XRRig").call("build")
	main.call("_ready")
	runner.setup(main, [suite] as Array[AcceptanceSuite], null)
	var frames: int = 0
	while not runner.finished and frames < FRAME_LIMIT:
		runner.process_frame()
		frames += 1
	var text: String = "\n".join(runner.messages)
	for path: String in runner.report_paths:
		DirAccess.remove_absolute(path)
	var code: int = runner.exit_code if runner.finished else -1
	if runner.main != null:
		runner.main.free()
	runner.free()
	if code != AcceptanceRunner.EXIT_PASS:
		return "the steps did not pass one after another (exit %d): %s" % [code, text]
	return ""


static func _frame(tally: StatusPanelTally, cues: ConsoleCues, collected: Dictionary, rescued: int) -> void:
	tally.update(collected, rescued, {}, true)
	cues.take(null, tally, 1.0 / 60.0)


## One level: a heap taken and a miner rescued, both run out, then the next
## level's first frame, where the counts fall back to none.
static func _fly(tally: StatusPanelTally, cues: ConsoleCues, marks: PickupMarks, leave: MinerLeave) -> void:
	_frame(tally, cues, {}, 0)
	_frame(tally, cues, {"cell_salts": 1}, 0)
	marks.start(Vector3(1, 0, -4), Color.WHITE, [Vector3(1, 0, -4)] as Array[Vector3])
	_frame(tally, cues, {"cell_salts": 1}, 1)
	leave.start(Vector3(0, 0, -1), true)
	for frame: int in 120:
		marks.advance(1.0 / 60.0)
		leave.advance(1.0 / 60.0, null)
	_frame(tally, cues, {}, 0)

