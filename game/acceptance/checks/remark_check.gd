extends RefCounted

## The `remark` acceptance check (#2548, DEV-7, DEV-6): once the step's
## replay has flown, one remark is made through the scene's own wiring
## (`RemarkWiring.hold_for`, as if the control were held for `HOLD_SECONDS`)
## over drawn frames, and the record it leaves is checked. The scene's own
## processing is off while a check waits for drawn frames (#1864), so each
## frame calls the wiring's `update` itself, with the session held on the
## replay's last tick. The record must be listed in
## `remarks.json`, with the seed, level, place, tick and build, its clip and its
## picture in the folder. Where there is no microphone, or it was never
## allowed (a scripted remark never asks), an empty clip with its reason is
## allowed. Where nothing is drawn (headless) the picture cannot exist, and
## the step is skipped for it, never passed (decision record 0005).
##
## `remark_at_base` and `remark_at_shaft_choice` (#2830) make the same remark
## where a menu or the base has the controls, in `suites/m6/base.json`:
##
##     {"id": "remark_at_base", "run": 12345, "preset": 3, "replay": "res://...craft_and_fit_idle.replay",
##      "checks": ["no_script_errors", "remark_at_base"]}
##     {"id": "remark_at_shaft_choice", "run": 12345, "replay": "res://...run_advances.replay",
##      "checks": ["outcome", "no_script_errors", "remark_at_shaft_choice"], "expected_outcome": "ESCAPED"}
##
## The first opens the home base on the flown run (`AcceptanceDrawnBase.open`,
## scratch profile and fitting), the second presses A on the escape screen and
## waits out the dig until the shaft panel shows (`shaft_choice_look_check.gd`).
## Then the remark is made as above, and the list must have grown by one remark
## whose place is `base` or `shaft` (`DevMenuWhere.place`). While it records, the
## drawn frame is saved as `<check>_recording.png` and must show the red dot
## where it hangs (`AcceptanceRemarkDot`, #2901). Base and panel close as the
## step ends.
##
## `remark` and `remark_at_base` lean on both sticks and A meanwhile, which must
## move nothing until they were let go after it (`AcceptanceRemarkThumbs`, #3154).

const CHECK: String = "remark"
const CHECK_BASE: String = "remark_at_base"
const CHECK_SHAFT: String = "remark_at_shaft_choice"
const LOOK_CHECK: GDScript = preload("res://acceptance/checks/shaft_choice_look_check.gd")
const PROFILE_FILE: String = "user://meltdown_acceptance_remark_at_base_profile.json"
const FITTING_FILE: String = "user://meltdown_acceptance_remark_at_base_fitting.json"
const HOLD_SECONDS: float = 1.5
## Wall time the remark may take to start, record and keep its picture.
const MAX_WAIT_MSEC: int = 8000
## Clip notes that mean there is no microphone to record from here.
const NO_MICROPHONE: Array[String] = ["nothing heard", "no microphone", "microphone not allowed",
	"microphone not asked for in a scripted remark"]
const RESULT_KEY: String = "remark"
## The place the remark of each of these checks must name (`DevMenuWhere.place`).
const PLACED: Dictionary[String, String] = {CHECK_BASE: DevMenuPlaces.BASE, CHECK_SHAFT: DevMenuPlaces.SHAFT}
## The step's remarks go here, beside the run's reports, so the owner's own
## remarks folder never holds a test remark; the scene's folder is put back after.
const FOLDER: String = "user://acceptance/remarks"
const SHOT_FOLDER: String = "m6"


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _remark, CHECK_BASE: _remark_placed.bind(CHECK_BASE), CHECK_SHAFT: _remark_placed.bind(CHECK_SHAFT)}


static func frame_work() -> Dictionary[String, Callable]:
	return {CHECK: _start, CHECK_BASE: _start_at_base, CHECK_SHAFT: _start_at_shaft}


static func _start(_step: AcceptanceStep, runner: AcceptanceRunner, frames: AcceptanceFrameHook) -> void:
	start_remark(runner, frames, RESULT_KEY, "", AcceptanceRemarkThumbs.new(runner.main) if runner.flown() else null)


static func _start_at_base(_step: AcceptanceStep, runner: AcceptanceRunner, frames: AcceptanceFrameHook) -> void:
	var base: AcceptanceDrawnBase = AcceptanceDrawnBase.open(CHECK_BASE, runner, frames, PROFILE_FILE, FITTING_FILE)
	if base.problem == "":
		start_remark(runner, frames, _result_key(CHECK_BASE), CHECK_BASE, AcceptanceRemarkThumbs.new(runner.main, base.hub))


## Opened as a step of `AcceptanceDrawnBase.run`, so the escape screen's and the dig's
## frames do not count as flown past the replay's end.
static func _start_at_shaft(_step: AcceptanceStep, runner: AcceptanceRunner, frames: AcceptanceFrameHook) -> void:
	var opened: AcceptanceDrawnBase = AcceptanceDrawnBase.begin(CHECK_SHAFT, runner, frames)
	opened.run(frames, [LOOK_CHECK.open_panel.bind(runner.main, frames), func() -> String:
		start_remark(runner, frames, _result_key(CHECK_SHAFT), CHECK_SHAFT)
		return ""] as Array[Callable])


static func _result_key(check: String) -> String:
	return check + "_record"


## Makes one remark as if the control were held, into the acceptance folder;
## the record (or why there is none) goes in `frames.results[key]`, and the
## list's length before it in `frames.results[key + "_before"]`. With a
## `dot_of`, the check's name, the recording dot is photographed too and what
## was seen goes in `frames.results[key + "_dot"]`. With `thumbs`, they lean on
## the sticks meanwhile and go in `frames.results[key + "_thumbs"]`.
static func start_remark(runner: AcceptanceRunner, frames: AcceptanceFrameHook, key: String, dot_of: String = "",
		thumbs: AcceptanceRemarkThumbs = null) -> void:
	var remarks: RemarkWiring = runner.main.get("remarks") as RemarkWiring
	if remarks == null or remarks.store == null:
		frames.results[key] = "the scene has no remark wiring"
		return
	var before: RemarkRecord = remarks.last
	var kept: RemarkStore = remarks.store
	remarks.store = RemarkStore.new(FOLDER)
	remarks.store.load_list()
	frames.results[key + "_before"] = remarks.store.records.size()
	frames.on_end(func() -> void: remarks.store = kept)
	remarks.hold_for(HOLD_SECONDS)
	if dot_of != "":
		_shoot_dot(frames, key, dot_of, runner, remarks, AcceptanceRemarkDot.SETTLE_FRAMES)
	if thumbs != null:
		frames.results[key + "_thumbs"] = thumbs
	_wait(frames, key, runner.main, remarks, before, Time.get_ticks_msec() + MAX_WAIT_MSEC, thumbs)


## Photographs the dot once `left` frames were drawn with it, while the remark records.
static func _shoot_dot(frames: AcceptanceFrameHook, key: String, check: String, runner: AcceptanceRunner,
		remarks: RemarkWiring, left: int) -> void:
	frames.next_drawn_frame(func(_drawn: bool, _at: int) -> void:
		var shows: bool = remarks.recording and remarks.mark != null and remarks.mark.is_visible_in_tree()
		if shows and left <= 0:
			frames.results[key + "_dot"] = AcceptanceRemarkDot.take(remarks.mark, runner.screenshots,
				runner.screenshots.dir.path_join(SHOT_FOLDER).path_join("%s_recording.png" % check))
		elif not frames.results.has(key):
			_shoot_dot(frames, key, check, runner, remarks, left - 1 if shows else left))


static func _wait(frames: AcceptanceFrameHook, key: String, main: Node, remarks: RemarkWiring, before: RemarkRecord,
		deadline_msec: int, thumbs: AcceptanceRemarkThumbs) -> void:
	frames.next_drawn_frame(func(_drawn: bool, _at: int) -> void:
		if thumbs != null:
			thumbs.push()
		var level_start: LevelStart = main.get("level_start") as LevelStart
		var dev_menu: DevMenuWiring = main.get("dev_menu") as DevMenuWiring
		remarks.update(main.get("session") as LocalSession, RemarkWiring.level_text(level_start),
				dev_menu.where.place() if dev_menu != null else "")
		if remarks.last != before:
			if thumbs != null:
				thumbs.finish()
			frames.results[key] = remarks.last
		elif Time.get_ticks_msec() >= deadline_msec:
			frames.results[key] = "no remark was kept in %d ms" % MAX_WAIT_MSEC
		else:
			_wait(frames, key, main, remarks, before, deadline_msec, thumbs))


static func _remark(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	return _thumbs_verdict(runner, RESULT_KEY, judge_kept(runner, RESULT_KEY, measurements), measurements)


## `verdict` once the thumbs were seen to move nothing during the remark, where
## they leaned on the sticks; a step skipped for its picture still fails for them.
static func _thumbs_verdict(runner: AcceptanceRunner, key: String, verdict: Array, measurements: Dictionary) -> Array:
	var hook: AcceptanceFrameHook = runner.frame_hook()
	if verdict[0] == AcceptanceReport.RESULT_FAIL or hook == null or not hook.results.has(key + "_thumbs"):
		return verdict
	var thumbs: AcceptanceRemarkThumbs = hook.results[key + "_thumbs"]
	measurements["thumbs_pushed_frames"] = thumbs.pushed_frames
	if thumbs.problem != "":
		return [AcceptanceReport.RESULT_FAIL, thumbs.problem]
	return [verdict[0], "%s; the thumbs moved nothing for %d frames" % [verdict[1], thumbs.pushed_frames]]


## `check`'s place opened, then one more remark listed, at that place, kept whole.
static func _remark_placed(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary,
		check: String) -> Array:
	var hook: AcceptanceFrameHook = runner.frame_hook()
	if hook == null or not hook.results.has(check):
		return [AcceptanceReport.RESULT_FAIL, "the check's frame work did not run"]
	var opened: AcceptanceDrawnBase = hook.results[check]
	if opened.problem != "":
		return [AcceptanceReport.RESULT_FAIL, opened.problem]
	var key: String = _result_key(check)
	var verdict: Array = _thumbs_verdict(runner, key, judge_kept(runner, key, measurements), measurements)
	if verdict[0] == AcceptanceReport.RESULT_FAIL:
		return verdict
	var record: RemarkRecord = hook.results[key]
	var listed: RemarkStore = RemarkStore.new(FOLDER)
	listed.load_list()
	var grew: int = listed.records.size() - int(hook.results.get(key + "_before", 0))
	if grew != 1:
		return [AcceptanceReport.RESULT_FAIL, "the list grew by %d remarks, not one" % grew]
	if record.place != PLACED[check]:
		return [AcceptanceReport.RESULT_FAIL, "the remark's place is '%s', not '%s'" % [record.place, PLACED[check]]]
	return _dot_verdict(hook.results.get(key + "_dot", {}), verdict, measurements)


## `verdict` once the recording `dot` (`AcceptanceRemarkDot.take`) was seen too:
## failed without it, and skipped, never passed, where no picture could be read.
static func _dot_verdict(dot: Dictionary, verdict: Array, measurements: Dictionary) -> Array:
	if dot.is_empty():
		return [AcceptanceReport.RESULT_FAIL, "the recording dot never showed while a frame was drawn"]
	measurements["screenshot_recording"] = dot[AcceptanceRemarkDot.SHOT]
	if dot.has(AcceptanceRemarkDot.SHARE):
		measurements["dot_red_share"] = dot[AcceptanceRemarkDot.SHARE]
	if dot[AcceptanceRemarkDot.PROBLEM] != "":
		return [AcceptanceReport.RESULT_FAIL, dot[AcceptanceRemarkDot.PROBLEM]]
	if dot[AcceptanceRemarkDot.UNJUDGED] != "":
		return [AcceptanceReport.RESULT_SKIPPED, "%s; the recording dot was not judged: %s" % [verdict[1],
			AcceptanceEyeImage.skip_message(dot[AcceptanceRemarkDot.UNJUDGED])]]
	return [verdict[0], "%s; the recording dot shows" % verdict[1]]


## [result, message] for the remark `start_remark` left under `key`.
static func judge_kept(runner: AcceptanceRunner, key: String, measurements: Dictionary) -> Array:
	if not runner.flown():
		return [AcceptanceReport.RESULT_FAIL, "the step's replay was not flown"]
	var hook: AcceptanceFrameHook = runner.frame_hook()
	var got: Variant = hook.results.get(key, "the remark was never made") if hook != null else "no frame work ran"
	if not got is RemarkRecord:
		return [AcceptanceReport.RESULT_FAIL, str(got)]
	var record: RemarkRecord = got
	var session: LocalSession = runner.main.get("session") as LocalSession
	measurements["remark"] = record.to_dict()
	var problems: PackedStringArray = PackedStringArray()
	var listed: RemarkStore = RemarkStore.new(FOLDER)
	listed.load_list()
	if listed.records.is_empty() or listed.records[-1].to_dict() != record.to_dict():
		problems.append("the remark is not the last one in %s" % listed.list_path())
	if session != null and record.mine_seed != session.sim.run_seed:
		problems.append("seed %d, the mine's is %d" % [record.mine_seed, session.sim.run_seed])
	if record.level == "" or record.place == "" or record.build == "" or record.tick <= 0:
		problems.append("missing where: level '%s', place '%s', build '%s', tick %d" % [
			record.level, record.place, record.build, record.tick])
	var clip: String = _file_problem(record.clip, record.clip_note, NO_MICROPHONE)
	if clip != "":
		problems.append("clip: %s" % clip)
	if not problems.is_empty():
		return [AcceptanceReport.RESULT_FAIL, "; ".join(problems)]
	var said: String = "kept %s at tick %d (%s, %s); clip %s" % [record.time, record.tick, record.level,
		record.place, record.clip if record.clip != "" else "empty (%s)" % record.clip_note]
	if record.picture == "":
		if AcceptanceEyeImage.is_no_picture(record.picture_note) or record.picture_note.begins_with("headless"):
			return [AcceptanceReport.RESULT_SKIPPED, "%s; no picture: %s" % [said, record.picture_note]]
		return [AcceptanceReport.RESULT_FAIL, "%s; no picture: %s" % [said, record.picture_note]]
	var picture: String = _file_problem(record.picture, record.picture_note, [])
	if picture != "":
		return [AcceptanceReport.RESULT_FAIL, "%s; picture: %s" % [said, picture]]
	return [AcceptanceReport.RESULT_PASS, "%s; picture %s" % [said, record.picture]]


## What is wrong with a remark's `file`, or "": listed and in the folder, or
## missing for one of the `allowed` reasons.
static func _file_problem(file: String, note: String, allowed: Array[String]) -> String:
	if file == "":
		return "" if allowed.has(note) else "none kept: %s" % note
	if not FileAccess.file_exists(FOLDER.path_join(file)):
		return "%s is listed but not in the folder" % file
	return ""
