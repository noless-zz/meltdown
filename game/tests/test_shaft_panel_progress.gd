extends RefCounted

## Between flights the pilot sees where he is in the run (#2371, RUN-1, CRW-2,
## CMF-3, CMF-8, ARC-3, ARC-4): the shaft panel and the dig scene both show
## which level comes next, of how many, and how deep, as a row of marks and a
## short line, read from the run without changing it.

const RUN_SEED: int = 12345
const THREE_LEVELS: String = "{\"first_levels\": 3, \"cap\": 3, \"curve\": \"plus_one\", \"seed_salt\": 2654435769}"
const SIX_LEVELS: String = "{\"first_levels\": 6, \"cap\": 6, \"curve\": \"plus_one\", \"seed_salt\": 2654435769}"
## Long enough for the dig's least time at any shipped `min_seconds`.
const DIG_FRAMES: int = 40
const FRAME_SECONDS: float = 0.25


func _run(run_text: String) -> RunWiring:
	return RunWiring.new(RUN_SEED, null, func() -> int: return 77, run_text)


## Plays the open choice's dig until the panel shows; false if it never does.
static func _until_shown(choice: ShaftChoiceWiring, run: RunWiring) -> bool:
	for frame: int in DIG_FRAMES:
		choice.read(ControllerSampler.idle_values())
		choice.update(run, false, Transform3D.IDENTITY, false, FRAME_SECONDS)
		if choice.choosing() and choice.panel.visible:
			return true
	return false


## What `progress` should show before level `level` of `count`; "" when it does.
static func _shows(progress: ShaftPanelProgress, level: int, count: int, text: String) -> String:
	if progress == null or not progress.visible:
		return "no level marks show"
	if progress.text() != text:
		return "the words read \"%s\", not \"%s\"" % [progress.text(), text]
	var kinds: PackedStringArray = progress.pip_kinds()
	if kinds.size() != count:
		return "%d marks for %d levels" % [kinds.size(), count]
	for i: int in count:
		var want: String = ShaftPanelProgress.DONE if i + 1 < level else (
			ShaftPanelProgress.NEXT if i + 1 == level else ShaftPanelProgress.AHEAD)
		if kinds[i] != want:
			return "mark %d is %s, expected %s: %s" % [i + 1, kinds[i], want, kinds]
	return ""


func test_the_panel_and_the_dig_show_level_n_of_m_and_depth_before_each_level() -> String:
	for run_text: String in [THREE_LEVELS, SIX_LEVELS]:
		var run: RunWiring = _run(run_text)
		var count: int = run.state.plan.level_count()
		var choice: ShaftChoiceWiring = ShaftChoiceWiring.new()
		var rig: Node3D = Node3D.new()
		choice.attach(rig)
		var problem: String = ""
		for level: int in range(2, count + 1):
			if not choice.open(run, {}):
				problem = "no shaft choice before level %d of %d" % [level, count]
				break
			if not _until_shown(choice, run):
				problem = "before level %d of %d the panel never showed" % [level, count]
				break
			var depth: int = run.state.current_depth()
			if depth != level:
				problem = "level %d of %d lies at depth %d" % [level, count, depth]
				break
			var panel_words: String = "LEVEL %d OF %d   DEPTH %d" % [level, count, depth]
			problem = _shows(choice.panel.progress(), level, count, panel_words)
			if problem == "":
				problem = _shows(choice.dig.progress(), level, count, "LEVEL %d OF %d" % [level, count])
				if problem == "" and choice.dig.readout_text() != "DEPTH %d" % depth:
					problem = "the dig's readout shows %s" % choice.dig.readout_text()
			if problem != "":
				problem = "before level %d of %d: %s" % [level, count, problem]
				break
			run.choose(choice.model.kinds[0])
			choice.close()
			if choice.panel.visible or choice.dig.visible:
				problem = "the panel or the dig still shows after closing"
				break
			run.after_level(ExitRule.Outcome.ESCAPED, 50.0, {})
		rig.free()
		if problem != "":
			return problem
	return ""


func test_the_place_is_read_without_changing_the_run() -> String:
	var run: RunWiring = _run(THREE_LEVELS)
	if ShaftPanelProgress.place_of(run.state) != Vector3i(1, 3, 1):
		return "a fresh run's place is %s" % ShaftPanelProgress.place_of(run.state)
	var choice: ShaftChoiceWiring = ShaftChoiceWiring.new()
	choice.open(run, {})
	var before: Array = [run.state.level_index, run.state.chosen.duplicate(), run.state.banked.duplicate()]
	var place: Vector3i = ShaftPanelProgress.place_of(run.state)
	if place != Vector3i(2, 3, 2) or choice.model.place != place:
		return "after the first escape the place is %s, the model's %s" % [place, choice.model.place]
	if [run.state.level_index, run.state.chosen, run.state.banked] != before:
		return "reading the place changed the run"
	if ShaftPanelProgress.place_of(null) != Vector3i.ZERO:
		return "no run has a place"
	return ""


func test_co_op_and_single_player_choose_the_same_shaft_for_the_same_input() -> String:
	for run_seed: int in [RUN_SEED, 2391]:
		var solo: RunWiring = RunWiring.new(run_seed)
		solo.saves = RunSaveStore.new("user://t2371_run.json")  # As in play: both panels then have a suspend row (#3210).
		var host: CoopRun = CoopRun.new(run_seed, true)
		var solo_choice: ShaftChoiceWiring = ShaftChoiceWiring.new()
		var host_choice: ShaftChoiceWiring = ShaftChoiceWiring.new()
		if not solo_choice.open(solo, {}) or not host_choice.open(host, {}):
			return "seed %d: a shaft choice did not open" % run_seed
		if solo_choice.model.kinds != host_choice.model.kinds:
			return "seed %d: solo offers %s, co-op %s" % [run_seed, solo_choice.model.kinds, host_choice.model.kinds]
		if solo_choice.model.place != host_choice.model.place:
			return "seed %d: solo shows %s, co-op %s" % [run_seed, solo_choice.model.place, host_choice.model.place]
		var frames: Array[Dictionary] = [{}, {"right_stick": Vector2(0.0, -1.0)}, {}, {"right_stick": Vector2(0.0, -1.0)},
			{}, {"right_stick": Vector2(0.0, 1.0)}, {}, {"buttons": {DestroyedWiring.RESTART_BUTTON: true}}]
		for frame: Dictionary in frames:
			var values: Dictionary = ControllerSampler.idle_values()
			for key: String in frame:
				values[key] = frame[key]
			solo_choice.read(values)
			host_choice.read(values)
			var solo_taken: bool = solo_choice.update(solo, false, Transform3D.IDENTITY, false)
			var host_taken: bool = host_choice.update(host, false, Transform3D.IDENTITY, false)
			if solo_taken != host_taken:
				return "seed %d: solo took %s, co-op %s on the same frame" % [run_seed, solo_taken, host_taken]
		if solo.state.current_shaft() == "" or solo.state.current_shaft() != host.state.current_shaft():
			return "seed %d: solo chose '%s', co-op '%s'" % [run_seed, solo.state.current_shaft(),
				host.state.current_shaft()]
	return ""


func test_marks_fit_their_row_on_the_longest_run_and_the_next_one_is_larger() -> String:
	var look: Dictionary = ShaftPanelLook.load_file()["progress"]
	var progress: ShaftPanelProgress = ShaftPanelProgress.new(look)
	progress.show_place(Vector3i(5, RunPlan.MOST_LEVELS, 5))
	var boxes: Array[AABB] = progress.pip_boxes()
	var problem: String = ""
	var width: float = boxes[-1].end.x - boxes[0].position.x if boxes.size() > 1 else 0.0
	if boxes.size() != RunPlan.MOST_LEVELS:
		problem = "%d marks for %d levels" % [boxes.size(), RunPlan.MOST_LEVELS]
	elif width > float(look["row_width_m"]) + float(look["pip_size_m"]) * float(look["next_scale"]):
		problem = "the marks span %.2f m, the row %.2f m" % [width, look["row_width_m"]]
	elif boxes[4].size.x <= boxes[3].size.x or boxes[4].size.x <= boxes[5].size.x:
		problem = "the next level's mark is not the largest: %s" % [boxes]
	for i: int in range(1, boxes.size()):
		if problem == "" and boxes[i].position.x <= boxes[i - 1].end.x:
			problem = "marks %d and %d overlap" % [i, i + 1]
	progress.show_place(Vector3i.ZERO)
	if problem == "" and (progress.visible or progress.text() != ""):
		problem = "no place still shows marks"
	progress.free()
	return problem


func test_the_shipped_blocks_load_and_bad_blocks_are_named() -> String:
	var panel_look: Dictionary = ShaftPanelLook.load_file()
	if panel_look["progress"] != ShaftPanelLook.FALLBACK["progress"]:
		return "the shipped panel block differs from the fallback: %s" % [panel_look["progress"]]
	var dig_look: Dictionary = DigScene.load_file()
	if dig_look.has("error"):
		return "the shipped dig scene was refused: %s" % dig_look["error"]
	var shipped: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ShaftPanelLook.DEFAULT_FILE))["progress"]
	var cases: Dictionary[String, Array] = {
		"{count}": ["text", "LEVEL {level}"],
		"position_m": ["position_m", [0.0, 0.0, 0.2]],
		"next_scale": ["next_scale", 9.0],
		"done_color": ["done_color", [1.0, 2.0, 0.0]],
	}
	for named: String in cases:
		var bad: Dictionary = shipped.duplicate()
		bad[cases[named][0]] = cases[named][1]
		var parsed: Dictionary = ShaftPanelProgress.parse(bad)
		if not str(parsed.get("error", "")).contains(named):
			return "expected an error naming %s, got %s" % [named, parsed.get("error", "no error")]
	var text: String = FileAccess.get_file_as_string(ShaftPanelLook.DEFAULT_FILE)
	var refused: Dictionary = ShaftPanelLook.parse(text.replace("LEVEL {level} OF {count}", "LEVEL"))
	if not str(refused.get("error", "")).contains("progress.text"):
		return "a panel file without {level} was accepted: %s" % refused
	return _dig_progress_nearer_than_the_panel_is_refused()


func _dig_progress_nearer_than_the_panel_is_refused() -> String:
	var path: String = "user://t2371_dig.json"
	var values: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DigScene.DEFAULT_FILE))
	(values["progress"] as Dictionary)["position_m"] = [0.0, 0.3, -1.0]
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(values))
	file.close()
	var look: Dictionary = DigScene.load_file(path)
	DirAccess.remove_absolute(path)
	if not str(look.get("error", "")).contains("progress.position_m"):
		return "a dig scene with its level marks at 1 m was accepted: %s" % look.get("error", "no error")
	return "" if look["progress"] is Dictionary and not (look["progress"] as Dictionary).has("error") \
		else "the dig's fallback has no level marks"
