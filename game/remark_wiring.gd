class_name RemarkWiring
extends RefCounted

## Spoken remarks anywhere in the game (#2548, #2830, DEV-7, DEV-6): in a
## mine, at the base, on the shaft choice, the end screens and in menus. While
## the remark control is held (`RemarkHold`: both stick clicks, or
## `RemarkRules.keyboard_key` in the flat build) the microphone records,
## without stopping the game. Each
## remark keeps the clip, a picture of what he saw as it started
## (`RemarkPicture`) and where he was: the mine seed, the level, the place, the
## ship's position, the tick and run time, the build. All of it goes in one
## folder (`RemarkStore`), listed in `remarks.json`, so remarks survive closing
## the game. A small red dot (`RemarkMark`) shows while it records.
##
## The microphone is the checklist's (`ChecklistMicRecorder`, used as it is, on
## its own instance): asked for on the first remark only. Refused or silent,
## the remark is still kept with the picture and the place, and its clip note
## says why there is no clip. Co-op talk is untouched: the grips are never read
## here, and the talk microphone is a player of its own (`VoiceWiring`).
##
## Nothing here writes simulation state: it reads copies of the ship and the
## sim's seed and tick (ARC-3, MP-2), and the chord's clicks fly nothing. While a
## remark records the thumbs move nothing either (`RemarkStill`, #3154).

const LOG_PREFIX: String = "Meltdown: remark"

var rules: RemarkRules = null
var hold: RemarkHold = null
## Keeps the sticks and face buttons neutral while a remark records.
var still: RemarkStill = RemarkStill.new()
var store: RemarkStore = null
## The microphone; tests set a fake before `attach`.
var recorder: ChecklistRecorder = null
## Takes the picture; tests set one with their own `grab` before `attach`.
var picture: RemarkPicture = null
var mark: RemarkMark = null
## Steady seconds; tests pass their own clock.
var clock: Callable = Callable(ClickHold, "steady_seconds")
## The build's commit, kept in every record.
var build: String = ""
## Whether a remark records now.
var recording: bool = false
## The last remark kept, or null.
var last: RemarkRecord = null
## Why the last remark was not kept whole, or "".
var error: String = ""

var _started_at: float = -1.0
## Held by `hold_for` (the acceptance step) until this steady time, or -1.
var _scripted_until: float = -1.0
## The remark being made: filled at its start, kept once its picture is done.
var _making: RemarkRecord = null
var _ended: bool = false
var _held_past_limit: bool = false
var _name: String = ""


## Loads the rules and the saved remarks; with a `rig`, the headset microphone,
## the eye picture and the mark hang under it. Without one, remarks have no clip.
func attach(rig: Node3D = null, p_build: String = "") -> void:
	build = p_build
	if rules == null:
		rules = RemarkRules.new()
	hold = RemarkHold.new(rules)
	store = RemarkStore.new(rules.folder)
	store.load_list()
	if recorder == null:
		if rig != null:
			var mic: ChecklistMicRecorder = ChecklistMicRecorder.new()
			mic.attach(rig)
			recorder = mic
		else:
			recorder = ChecklistRecorder.new()
	if picture == null:
		picture = RemarkPicture.live(rig.get_viewport() if rig != null and rig.is_inside_tree() else null,
				rules.picture_wait_frames)
	if rig != null:
		mark = RemarkMark.hang_under(rig.get_node_or_null("Camera") as Node3D)


## Reads this frame's sampled `values`, before any open menu, panel or the base
## takes them (#2830), and returns them for those and for flying, with the
## remark chord's clicks held back (`RemarkHold`), and the sticks and face buttons
## neutral from the frame the control is down until the remark ends (`RemarkStill`):
## at the time limit that is before the control is let go.
func read(values: Dictionary) -> Dictionary:
	if hold == null:
		return values
	if Input.is_physical_key_pressed(rules.keyboard_key):
		var buttons: Dictionary = values.get("buttons", {}).duplicate()
		buttons[RemarkHold.KEYBOARD_BUTTON] = true
		values = values.duplicate()
		values["buttons"] = buttons
	var now: float = float(clock.call())
	values = hold.read(values, now)
	return still.read(values, _wanted(now) and not _held_past_limit)


## Holds the control for `seconds` without a hand on it, as the acceptance step does.
## Such a remark never asks for the microphone: no system question pops up in a run.
func hold_for(seconds: float) -> void:
	_scripted_until = float(clock.call()) + seconds


## Once a frame, after the session advanced: starts and ends the remark, and
## tends its picture. `level` and `place` say where the pilot is (`level_text`,
## `DevMenuWhere.place`).
func update(session: LocalSession, level: String, place: String) -> void:
	if hold == null:
		return
	var now: float = float(clock.call())
	var wanted: bool = _wanted(now)
	if not wanted:
		_held_past_limit = false
	if wanted and not recording and _making == null and not _held_past_limit:
		_start(session, level, place, now)
	elif recording and (not wanted or now - _started_at >= rules.max_seconds):
		_held_past_limit = wanted  # A control still held after the limit starts no second remark.
		_finish(now)
	if picture != null:
		picture.tend()
	if _ended and (picture == null or not picture.pending()):
		_keep()
	if mark != null:
		mark.visible = recording


## Whether the control is held at `now`, by hand or by `hold_for`.
func _wanted(now: float) -> bool:
	return hold.recording or now < _scripted_until


## The level flown, as a remark names it: the run's level number and source, or the launch's.
static func level_text(level_start: LevelStart) -> String:
	if level_start == null:
		return ""
	var run: RunWiring = level_start.run
	if run != null and run.active():
		return "level %d of %d, %s" % [run.state.level_index + 1, run.state.plan.level_count(), run.level_source()]
	return level_start.source if level_start.source != "" else "test tunnel"


func _start(session: LocalSession, level: String, place: String, now: float) -> void:
	var record: RemarkRecord = RemarkRecord.new()
	record.time = Time.get_datetime_string_from_system(true) + "Z"
	record.mine_seed = session.sim.run_seed
	record.level = level
	record.place = place
	record.position = (session.current_ship().position * 10.0).round() / 10.0
	record.tick = session.sim.tick
	record.run_seconds = snappedf(session.sim.tick * ShipState.TICK_DT, 0.001)  # Whole ms read back exactly.
	record.build = build
	record.coop = session.hosted != null
	_making = record
	_ended = false
	_name = store.next_name(record.time)
	_started_at = now
	recording = true
	record.clip_note = _start_clip(now < _scripted_until and not hold.recording)
	if picture != null:
		picture.want(store.path_of(_name + RemarkStore.PICTURE_EXTENSION))
	print("%s: recording at tick %d (%s)" % [LOG_PREFIX, record.tick, place])


## Starts the microphone; returns "" or why there will be no clip.
func _start_clip(scripted: bool) -> String:
	match recorder.permission():
		ChecklistRecorder.REFUSED:
			return "microphone not allowed"
		ChecklistRecorder.NOT_ASKED, ChecklistRecorder.ASKED:
			if scripted:
				return "microphone not asked for in a scripted remark"
			recorder.ask_permission()
			if recorder.permission() != ChecklistRecorder.GRANTED:
				return "the microphone was asked for; the next remark records"
	recorder.stop_playing()
	return recorder.start()


func _finish(now: float) -> void:
	recording = false
	_scripted_until = -1.0
	var record: RemarkRecord = _making
	if now - _started_at < rules.min_seconds:
		recorder.cancel()  # A slip of the thumbs, not a remark.
		if picture != null:
			picture.stop()
			if picture.saved:
				DirAccess.remove_absolute(picture.path)
			picture.path = ""
		_making = null
		return
	if record.clip_note == "":
		var file: String = _name + RemarkStore.CLIP_EXTENSION
		record.clip_note = recorder.finish(store.path_of(file))
		record.clip = file if record.clip_note == "" else ""
	_ended = true


## The remark's picture is done: keeps the record.
func _keep() -> void:
	var record: RemarkRecord = _making
	_making = null
	_ended = false
	if picture != null and picture.saved:
		record.picture = picture.path.get_file()
	elif picture != null:
		record.picture_note = picture.note if picture.note != "" else "no picture taken"
	else:
		record.picture_note = "no picture taker"
	if picture != null:
		picture.path = ""
	error = store.add(record)
	last = record
	print("%s: kept %s, clip %s, picture %s%s" % [LOG_PREFIX, _name,
			record.clip if record.clip != "" else "none (%s)" % record.clip_note,
			record.picture if record.picture != "" else "none (%s)" % record.picture_note,
			"; not saved: " + error if error != "" else ""])
