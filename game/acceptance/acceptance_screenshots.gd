class_name AcceptanceScreenshots
extends RefCounted

## Screenshots at named ticks of a step's replay (#718, DEV-6, GFX-2), so a
## failed device run shows what the headset saw. A step names
## `"screenshot_at_ticks": [..]` and/or `"screenshot_at_end": true`; at each
## tick the main viewport is saved as `<dir>/<suite>/<step>_<tick>.png`.
##
## Only the viewport's image is read: nothing here touches the session, so the
## replay ends on the same hash with or without screenshots (ARC-2). A
## screenshot that cannot be taken is listed as skipped with the reason and
## never fails its step.
##
## A check may also ask for a named screenshot while it holds something in
## view for one drawn frame (#1737), such as the hands in a pose: `take_named`
## saves `<dir>/<suite>/<step>_<name>.png`, listed after the tick screenshots
## with its name in place of a tick.
##
## With an XR session running, the main viewport is not what the eyes see:
## on the Quest 3 every pixel of it reads back 0 (#2582). Screenshots are then
## taken through the left-eye mirror, as the picture-reading checks are, and
## from the main viewport otherwise (#2588). A step that already has the
## checks' mirror shares it; any other step that takes screenshots gets one of
## its own for the step. A blank mirror picture is skipped with the mirror
## named, never saved.

const DIR: String = "user://acceptance"
const KEY_TICKS: String = "screenshot_at_ticks"
const KEY_END: String = "screenshot_at_end"
const STEP_KEYS: Array[String] = [KEY_TICKS, KEY_END]
## The cap when the replay cannot be read to find its end: an hour at 60 Hz.
const MAX_TICK: int = 216000
## What the image shows, said in the report. With XR on, the main viewport
## holds both eyes; Godot's image of it is the left eye's layer, or whatever
## the runtime hands back, which the first device report will show.
const VIEW_FLAT: String = "main viewport"
const VIEW_XR: String = "main viewport with XR on (the left eye's layer, or what Godot gives for it)"
const NOTHING_TO_TAKE_WITH: String = "nothing to take it with"
## The checks that ask for named screenshots (`take_named`); a step listing one
## gets a mirror in an XR session, as a step with screenshot ticks does.
const NAMED_SHOT_CHECKS: Array[String] = ["control_label_poses", "end_summary_scene", "end_screen_lists",
	"exit_iris", "checklist_board", "hazards_look"]

## Returns the Image to save, or a String saying why there is none. Tests
## pass their own; `live()` reads the main viewport.
var grab: Callable = Callable()
## Where the suite's folder of screenshots goes; tests use their own.
var dir: String = DIR
## Whether `grab` reads the live view (`live()`), so steps get the eye mirror.
var reads_live_view: bool = false
## Returns whether an XR session is running, so pictures come from the mirror.
## Unset means no session; `live()` asks the main viewport and XR interface.
var xr_session: Callable = Callable()
## Returns the left-eye mirror's Image or why there is none; tests pass their own.
var grab_mirror: Callable = Callable()
## Skips drawing between pictures when the launch asks for it (#2590), else null.
var pictures_only: AcceptancePictureOnly = null
## The mirror this step started for its screenshots, when the checks started none.
var _mirror: AcceptanceEyeMirror = null

var _suite: String = ""
var _step_id: String = ""
var _ticks: Array[int] = []
var _at_end: bool = false
var _end_tick: int = -1
var _entries: Array[Dictionary] = []
var _named: Array[Dictionary] = []


static func live() -> AcceptanceScreenshots:
	var shots: AcceptanceScreenshots = AcceptanceScreenshots.new()
	shots.grab = grab_main_viewport
	shots.reads_live_view = true
	shots.xr_session = xr_session_running
	shots.grab_mirror = shots.read_live_mirror
	shots.pictures_only = AcceptancePictureOnly.from_launch(OS.get_cmdline_user_args())
	return shots


## Whether a drawn XR session is running: then the eyes are not the main viewport.
static func xr_session_running() -> bool:
	if DisplayServer.get_name() == "headless":
		return false
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	return AcceptanceEyeMirror.unavailable_reason(tree.root if tree != null else null, XRServer.primary_interface) == ""


## The main viewport's last drawn frame, or why there is none. Read through
## the one path every picture-reading step shares (#1847): a texture nothing
## wrote is "no picture to sample", never a black screenshot.
static func grab_main_viewport() -> Variant:
	return AcceptanceEyeImage.grab()


static func view_name() -> String:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	return VIEW_XR if tree != null and tree.root != null and tree.root.use_xr else VIEW_FLAT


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


## Starts a step's screenshots; nothing is taken until `take`. A step that
## reads the picture also gets the left-eye mirror while it runs (#1935).
func begin(suite_name: String, step: AcceptanceStep) -> void:
	if reads_live_view:
		AcceptanceEyeImage.begin_step(step)
		_start_mirror(step)
	_suite = suite_name
	_step_id = step.id
	_ticks = step.screenshot_ticks.duplicate()
	_at_end = step.screenshot_at_end
	_end_tick = -1
	_entries.clear()
	_named.clear()


## Called with the session's tick before the runner flies it, and with the
## replay's length once it has ended. The last drawn frame then shows `tick`.
func take(tick: int, end_tick: int) -> void:
	_end_tick = end_tick
	if pictures_only != null:
		pictures_only.follow(tick, end_tick, _ticks)
	var wanted: bool = _ticks.has(tick) or (_at_end and tick == end_tick)
	if not wanted or _has_entry(tick):
		return
	var entry: Dictionary = {"tick": tick, "view": view_name()}
	_save(entry, "%s_%d.png" % [_step_id, tick])
	_entries.append(entry)


## Saves the last drawn frame as `<step>_<name>.png` for a check that held
## what it shows for that frame (#1737). `drawn` is whether the renderer really
## drew it (`AcceptanceFrameHook`); when not, the screenshot is listed as
## skipped. Returns the entry: {"name", "view", and "path" or "skipped"}. A
## name already taken in this step keeps its first screenshot.
func take_named(shot_name: String, drawn: bool) -> Dictionary:
	for entry: Dictionary in _named:
		if entry["name"] == shot_name:
			return entry
	var entry: Dictionary = {"name": shot_name, "view": view_name()}
	if not AcceptanceSuite.is_plain_name(shot_name):
		entry["skipped"] = "'%s' is not a screenshot name (a-z, 0-9, '_' and '-')" % shot_name
	elif not drawn:
		entry["skipped"] = "no frame was drawn (headless display or dummy renderer)"
	else:
		_save(entry, "%s_%s.png" % [_step_id, shot_name])
	_named.append(entry)
	return entry


## The step's screenshots by tick, each with a path or the reason it was
## skipped, a tick the replay never reached included, then the named ones in
## the order the checks asked for them. Clears them.
func finish_step() -> Array[Dictionary]:
	if pictures_only != null:
		pictures_only.end()
	for tick: int in _ticks:
		if not _has_entry(tick):
			_entries.append({"tick": tick, "skipped": "the replay did not reach tick %d" % tick})
	if _at_end and (_end_tick < 0 or not _has_entry(_end_tick)):
		_entries.append({"tick": _end_tick, "skipped": "the replay did not fly to its end"})
	_entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["tick"]) < int(b["tick"]))
	var done: Array[Dictionary] = _entries.duplicate(true)
	done.append_array(_named.duplicate(true))
	_entries.clear()
	_named.clear()
	_ticks.clear()
	_at_end = false
	if reads_live_view:
		AcceptanceEyeImage.end_step()
		_free_mirror()
	return done


## The live left-eye mirror's picture: the checks' mirror, else this step's own.
func read_live_mirror() -> Variant:
	var checks_mirror: AcceptanceEyeMirror = AcceptanceEyeImage.mirror
	if checks_mirror != null and is_instance_valid(checks_mirror):
		return checks_mirror.read()
	if _mirror != null and is_instance_valid(_mirror):
		return _mirror.read()
	return AcceptanceEyeImage.mirror_reason if AcceptanceEyeImage.mirror_reason != "" else "no left-eye mirror was started"


## The picture to save, or why there is none, and the view it shows: through
## the mirror while an XR session runs, else from `grab`.
func picture() -> Dictionary:
	if xr_session.is_valid() and bool(xr_session.call()):
		var read: Callable = grab_mirror if grab_mirror.is_valid() else func() -> Variant: return NOTHING_TO_TAKE_WITH
		var got: Variant = AcceptanceEyeImage.first_picture([{"name": AcceptanceEyeMirror.SOURCE, "read": read}])
		return {"got": got, "view": AcceptanceEyeMirror.SOURCE}
	return {"got": grab.call() if grab.is_valid() else NOTHING_TO_TAKE_WITH, "view": ""}


## For a check about to photograph what it built (#2791): the checks' mirror to the step's end
## in an XR session, this step's own handed over. False, and none, in a step that times frames.
func mirror_for_pictures() -> bool:
	if AcceptanceEyeImage.frame_timed: return false
	if reads_live_view and AcceptanceEyeImage.mirror == null and xr_session.is_valid() and bool(xr_session.call()):
		# One mirror, posed by the checks and freed with theirs; started now when the step has none.
		AcceptanceEyeImage.mirror = _mirror if _mirror != null and is_instance_valid(_mirror) else null
		_mirror = null
		AcceptanceEyeImage.start_mirror()
	return true


## Starts a mirror for a step that takes screenshots in an XR session when the
## checks started none; it lives only for the step, as theirs does.
func _start_mirror(step: AcceptanceStep) -> void:
	_free_mirror()
	if not takes_screenshots(step):
		return
	if AcceptanceEyeImage.mirror != null or not (xr_session.is_valid() and bool(xr_session.call())):
		return
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var started: Variant = AcceptanceEyeMirror.start(tree.root if tree != null else null, XRServer.primary_interface)
	if started is AcceptanceEyeMirror:
		_mirror = started


## Whether `step` saves any screenshot: at ticks, at its end, or named by a check.
static func takes_screenshots(step: AcceptanceStep) -> bool:
	if not step.screenshot_ticks.is_empty() or step.screenshot_at_end:
		return true
	for check: String in NAMED_SHOT_CHECKS:
		if step.has_check(check):
			return true
	return false


func _free_mirror() -> void:
	if _mirror != null and is_instance_valid(_mirror):
		_mirror.get_parent().remove_child(_mirror)
		_mirror.queue_free()
	_mirror = null


## Grabs the image into `<dir>/<suite>/<file>` and puts its path, or why
## there is none, in `entry`.
func _save(entry: Dictionary, file: String) -> void:
	var taken: Dictionary = picture()
	var got: Variant = taken["got"]
	if str(taken["view"]) != "":
		entry["view"] = taken["view"]
	if not got is Image:
		entry["skipped"] = str(got)
		return
	var folder: String = dir.path_join(_suite)
	var path: String = folder.path_join(file)
	DirAccess.make_dir_recursive_absolute(folder)
	var error: Error = (got as Image).save_png(path)
	if error == OK:
		entry["path"] = path
	else:
		entry["skipped"] = "cannot write %s: %s" % [path, error_string(error)]


func _has_entry(tick: int) -> bool:
	for entry: Dictionary in _entries:
		if int(entry["tick"]) == tick:
			return true
	return false
