class_name AcceptanceScreenshotKeys
extends RefCounted

## What a step says about its screenshots (#718, #2872): the keys it names their
## ticks with, read and checked against its replay, and whether it takes any at
## all. `AcceptanceScreenshots` takes them.

const KEY_TICKS: String = "screenshot_at_ticks"
const KEY_END: String = "screenshot_at_end"
const STEP_KEYS: Array[String] = [KEY_TICKS, KEY_END]
## The cap when the replay cannot be read to find its end: an hour at 60 Hz.
const MAX_TICK: int = 216000
## The checks that ask for named screenshots (`take_named`); a step listing one
## gets a mirror in an XR session, as a step with screenshot ticks does.
const NAMED_SHOT_CHECKS: Array[String] = ["control_label_poses", "end_summary_scene", "end_screen_lists",
	"exit_iris", "checklist_board", "hazards_look", "coop_joiner", "coop_watch"]


## Reads the step's screenshot keys. Ticks count into the replay: 0 is before
## its first tick, its length is its end. Returns the problem, naming the field.
static func parse_step(data: Dictionary, field: String, step: AcceptanceStep) -> String:
	if data.has(KEY_END):
		if typeof(data[KEY_END]) != TYPE_BOOL:
			return "%s.%s: must be true or false" % [field, KEY_END]
		step.screenshot_at_end = data[KEY_END]
	if data.has(KEY_TICKS):
		var raw: Variant = data[KEY_TICKS]
		if typeof(raw) != TYPE_ARRAY or (raw as Array).is_empty():
			return "%s.%s: must be a list of at least one tick" % [field, KEY_TICKS]
		var last: int = replay_length(step.replay_path)
		var values: Array = raw
		for index: int in values.size():
			var name: String = "%s.%s[%d]" % [field, KEY_TICKS, index]
			var value: Variant = values[index]
			# A bool must not pass as 0 or 1.
			if typeof(value) != TYPE_INT and (typeof(value) != TYPE_FLOAT or not is_finite(value) \
					or float(value) != floorf(value)):
				return "%s: must be a whole number of ticks" % name
			if float(value) < 0.0:
				return "%s: %d is negative" % [name, int(value)]
			if float(value) > float(last):
				return "%s: %d is past the end of the replay (%d ticks)" % [name, int(value), last]
			if step.screenshot_ticks.has(int(value)):
				return "%s: %d is listed twice" % [name, int(value)]
			step.screenshot_ticks.append(int(value))
	if (step.screenshot_at_end or not step.screenshot_ticks.is_empty()) and step.replay_path == "":
		return "%s.replay: needed by screenshots, which are taken at ticks of the replay" % field
	return ""


## The replay's length in ticks, or MAX_TICK when it cannot be read here (a
## missing replay fails its step when it flies).
static func replay_length(path: String) -> int:
	if path == "" or not FileAccess.file_exists(path):
		return MAX_TICK
	var replay: Replay = Replay.load_file(path)
	return replay.frames.size() if replay.error == "" else MAX_TICK


## Whether `step` saves any screenshot: at ticks, at its end, or named by a check.
static func takes_screenshots(step: AcceptanceStep) -> bool:
	if not step.screenshot_ticks.is_empty() or step.screenshot_at_end:
		return true
	for check: String in NAMED_SHOT_CHECKS:
		if step.has_check(check):
			return true
	return false
