extends RefCounted

## The `level_load` check's measuring and its frame work (#1445, PRF-7, ARC-1, ARC-4):
## timing a real load, and drawing each load in the scene in turn. A file of its own
## since #2149, so `test_level_load_check.gd`, which judges fake timings and reads the
## plan, stays under the 300-line limit as M7 themes add load cases.


func test_measuring_a_load_reports_every_phase_and_changes_no_state() -> String:
	var source: String = LevelSwitch.path_for("stress")
	var timing: Dictionary = LevelLoadTiming.measure(source, "")
	if timing.has("error"):
		return timing["error"]
	for key: String in LevelLoadTiming.PHASES + [LevelLoadTiming.TOTAL]:
		if float(timing.get(key, -1.0)) < 0.0:
			return "no %s in %s" % [key, timing]
	var unmeasured: int = LevelLoadTiming.unmeasured_hash(source, "")
	if unmeasured != int(timing["hash"]):
		return "hash %d measured, %d without" % [timing["hash"], unmeasured]
	return ""


func test_a_rejected_level_is_an_error_not_a_time() -> String:
	var timing: Dictionary = LevelLoadTiming.measure("res://data/levels/missing_level.json", "")
	return "" if timing.has("error") else "measured %s" % timing


func test_the_check_has_frame_work_and_fails_without_it() -> String:
	if not AcceptanceCheckFiles.frame_work().has("level_load"):
		return "no frame work for level_load: %s" % AcceptanceCheckFiles.problem()
	var outcome: Array = AcceptanceCheckFiles.judges()["level_load"].call(AcceptanceStep.new(), null, {})
	return "" if outcome[0] == AcceptanceReport.RESULT_FAIL else "judged %s with no frame work" % [outcome]


func test_a_load_begun_in_the_scene_counts_its_first_frame_and_leaves() -> String:
	var parent: Node3D = Node3D.new()
	var timing: Dictionary = LevelLoadTiming.begin(LevelSwitch.path_for("stress"), "", parent)
	if timing.has("error"):
		parent.free()
		return timing["error"]
	if parent.get_child_count() != 1 or parent.get_child(0).name != LevelLoadTiming.WORLD_NAME:
		parent.free()
		return "the load was not built in the parent"
	var done: Dictionary = LevelLoadTiming.finish(timing, true, int(timing["flown_usec"]) + 500000)
	var left: int = parent.get_child_count()
	parent.free()
	if left != 0:
		return "the load stayed in the scene"
	var phases: float = 0.0
	for key: String in LevelLoadTiming.PHASES:
		phases += float(done[key])
	if done[LevelLoadTiming.FIRST_FRAME] != 0.5 or done[LevelLoadTiming.DRAWN] != true \
			or absf(phases - float(done[LevelLoadTiming.TOTAL])) > 0.000005 or done.has("world"):
		return "finished %s" % done
	return ""


func test_the_frame_work_draws_each_load_in_turn_and_leaves_the_scene() -> String:
	var parent: Node3D = Node3D.new()
	var frames: AcceptanceFrameHook = AcceptanceFrameHook.new()
	var loads: Array[Dictionary] = [{"label": "a", "source": LevelSwitch.path_for("stress"), "shaft": ""},
		{"label": "b", "source": LevelSwitch.path_for("stress"), "shaft": ""}]
	var work: LevelLoadFrames = LevelLoadFrames.start_loads(loads, 8.0, "", parent, frames)
	var problem: String = ""
	if work.done or parent.get_child_count() != 1:
		problem = "the first load is not in the scene waiting for its frame"
	frames.still_waiting()
	if problem == "" and (work.timings.size() != 1 or parent.get_child_count() != 1):
		problem = "after one frame: %d timings, %d in the scene" % [work.timings.size(), parent.get_child_count()]
	frames.still_waiting()
	if problem == "" and (not work.done or work.error != "" or work.timings.size() != 2 or parent.get_child_count() != 0):
		problem = "after two frames: done %s, error '%s', %d timings" % [work.done, work.error, work.timings.size()]
	if problem == "" and (work.timings[1]["label"] != "b" or work.timings[1][LevelLoadTiming.DRAWN] != false):
		problem = "timed %s" % [work.timings[1]]
	frames.end()
	parent.free()
	return problem


func test_a_load_still_waiting_leaves_the_scene_when_the_step_ends() -> String:
	var parent: Node3D = Node3D.new()
	var frames: AcceptanceFrameHook = AcceptanceFrameHook.new()
	frames.draws = true
	var loads: Array[Dictionary] = [{"label": "a", "source": LevelSwitch.path_for("stress"), "shaft": ""}]
	LevelLoadFrames.start_loads(loads, 8.0, "", parent, frames)
	frames.end()
	var left: int = parent.get_child_count()
	parent.free()
	return "" if left == 0 else "the waiting load stayed in the scene"


func test_a_plan_error_stops_the_frame_work_naming_the_file() -> String:
	var parent: Node3D = Node3D.new()
	var frames: AcceptanceFrameHook = AcceptanceFrameHook.new()
	var work: LevelLoadFrames = LevelLoadFrames.start_loads([] as Array[Dictionary], 8.0, "shaft: bad", parent, frames)
	var left: int = parent.get_child_count()
	var waited: bool = frames.waiting()
	frames.end()
	parent.free()
	if not work.done or waited or left != 0:
		return "the frame work went on after a plan error"
	return "" if work.error == "level_load.json: shaft: bad" else "error '%s'" % work.error
