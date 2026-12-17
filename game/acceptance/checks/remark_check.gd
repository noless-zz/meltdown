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

const CHECK: String = "remark"
const HOLD_SECONDS: float = 1.5
## Wall time the remark may take to start, record and keep its picture.
const MAX_WAIT_MSEC: int = 8000
## Clip notes that mean there is no microphone to record from here.
const NO_MICROPHONE: Array[String] = ["nothing heard", "no microphone", "microphone not allowed",
	"microphone not asked for in a scripted remark"]
const RESULT_KEY: String = "remark"
## The step's remarks go here, beside the run's reports, so the owner's own
## remarks folder never holds a test remark; the scene's folder is put back after.
const FOLDER: String = "user://acceptance/remarks"


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _remark}


static func frame_work() -> Dictionary[String, Callable]:
	return {CHECK: _start}


static func _start(_step: AcceptanceStep, runner: AcceptanceRunner, frames: AcceptanceFrameHook) -> void:
	var remarks: RemarkWiring = runner.main.get("remarks") as RemarkWiring
	if remarks == null or remarks.store == null:
		frames.results[RESULT_KEY] = "the scene has no remark wiring"
		return
	var before: RemarkRecord = remarks.last
	var kept: RemarkStore = remarks.store
	remarks.store = RemarkStore.new(FOLDER)
	remarks.store.load_list()
	frames.on_end(func() -> void: remarks.store = kept)
	remarks.hold_for(HOLD_SECONDS)
	_wait(frames, runner.main, remarks, before, Time.get_ticks_msec() + MAX_WAIT_MSEC)


static func _wait(frames: AcceptanceFrameHook, main: Node, remarks: RemarkWiring, before: RemarkRecord,
		deadline_msec: int) -> void:
	frames.next_drawn_frame(func(_drawn: bool, _at: int) -> void:
		var level_start: LevelStart = main.get("level_start") as LevelStart
		var dev_menu: DevMenuWiring = main.get("dev_menu") as DevMenuWiring
		remarks.update(main.get("session") as LocalSession, RemarkWiring.level_text(level_start),
				dev_menu.where.place() if dev_menu != null else "")
		if remarks.last != before:
			frames.results[RESULT_KEY] = remarks.last
		elif Time.get_ticks_msec() >= deadline_msec:
			frames.results[RESULT_KEY] = "no remark was kept in %d ms" % MAX_WAIT_MSEC
		else:
			_wait(frames, main, remarks, before, deadline_msec))


static func _remark(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	if not runner.flown():
		return [AcceptanceReport.RESULT_FAIL, "the step's replay was not flown"]
	var hook: AcceptanceFrameHook = runner.frame_hook()
	var got: Variant = hook.results.get(RESULT_KEY, "the remark was never made") if hook != null else "no frame work ran"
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
