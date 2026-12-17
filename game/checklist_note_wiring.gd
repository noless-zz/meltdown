class_name ChecklistNoteWiring
extends RefCounted

## Spoken notes on the test checklist's steps (#1541, DEV-6): held on the
## page's Note choice, the microphone records until confirm is let go or
## `ChecklistNoteRules.max_seconds` runs out, and the note is saved as a WAV
## file beside the results (`ChecklistStore.note_path`), named by checklist,
## step and time, then listed with the step's result. Recording again
## replaces the note and deletes the old file. Play plays it back.
##
## The microphone is asked for only on the first note, with the rules' plain
## reason on the page; refused, the Note choice says "microphone not allowed"
## and the rest of the checklist works as before. Recording runs only while
## the page is open: it stops when the page closes or pins, and when focus is
## lost (headset off, system menu). Nothing is uploaded and the build holds
## no token (DEV-10); a PC script pulls the files. Nothing here touches the
## simulation (ARC-3). Split from `ChecklistWiring`, which it serves.

const LOG_PREFIX: String = ChecklistWiring.LOG_PREFIX

## The microphone; tests set a fake before `attach`.
var recorder: ChecklistRecorder = null
var rules: ChecklistNoteRules = null
## Why the last note was not kept, or "".
var error: String = ""

var _session: ChecklistSession = null
var _model: ChecklistPageModel = null
var _store: ChecklistStore = null
var _commit: String = ""
## The step the note being recorded belongs to, or -1.
var _step: int = -1


## Joins the notes to the checklist's session, page and store. With a `rig`
## and no recorder set, the headset microphone hangs under it and focus loss
## stops a note; with neither, notes are refused.
func attach(session: ChecklistSession, model: ChecklistPageModel, store: ChecklistStore,
		commit: String, rig: Node = null) -> void:
	_session = session
	_model = model
	_store = store
	_commit = commit
	if rules == null:
		rules = ChecklistNoteRules.new()
	_model.recording_limit = rules.max_seconds
	if recorder == null:
		if rig != null:
			var mic: ChecklistMicRecorder = ChecklistMicRecorder.new()
			mic.attach(rig)
			recorder = mic
		else:
			recorder = ChecklistRecorder.new()
	if rig != null:
		_watch_focus(rig)


## Follows another checklist's session and page (#2389), after stopping any
## note on the old one; the recorder and focus watch stay as attached.
func follow(session: ChecklistSession, model: ChecklistPageModel) -> void:
	stop()
	_session = session
	_model = model
	if rules != null:
		_model.recording_limit = rules.max_seconds


## Acts on a result of `ChecklistPageModel.press`; false when it is not a note's.
func act(result: String) -> bool:
	match result:
		ChecklistPageModel.NOTE:
			start()
		ChecklistPageModel.NOTE_STOP:
			finish()
		ChecklistPageModel.PLAY:
			play()
		_:
			return false
	return true


func is_recording() -> bool:
	return _step >= 0


## Starts a note on the step shown, asking for the microphone the first time.
func start() -> void:
	if is_recording():
		return
	match recorder.permission():
		ChecklistRecorder.REFUSED:
			_model.notice = "Note: %s" % ChecklistPageModel.MIC_REFUSED
			return
		ChecklistRecorder.NOT_ASKED, ChecklistRecorder.ASKED:
			recorder.ask_permission()
			if recorder.permission() != ChecklistRecorder.GRANTED:
				_model.notice = rules.ask_line
				return
	recorder.stop_playing()
	var why: String = recorder.start()
	if why != "":
		_model.notice = "Note not recorded: %s" % why
		return
	_step = _model.step
	_model.recording = true
	_model.recording_seconds = 0.0
	print("%s %s: recording a note" % [LOG_PREFIX, _step_id()])


## Stops the note and keeps it, unless it was only a tap.
func finish() -> void:
	if not is_recording():
		return
	var step_id: String = _step_id()
	var index: int = _step
	_step = -1
	_model.recording = false
	if recorder.seconds() < rules.min_seconds:
		recorder.cancel()
		_model.notice = "Hold to record a note"
		return
	var time: String = Time.get_datetime_string_from_system(true) + "Z"
	var file: String = ChecklistStore.note_file(_session.checklist.id, step_id, time)
	error = recorder.finish(_store.note_path(file, true))
	if error != "":
		_model.notice = "Note not saved: %s" % error
		print("%s %s: note not saved: %s" % [LOG_PREFIX, step_id, error])
		return
	var replaced: String = _session.set_note(index, file)
	if replaced != "":
		_store.remove_note(replaced)
	var saved: String = _store.save(_session, _commit)
	print("%s %s: note %s%s" % [LOG_PREFIX, step_id, file, "; not saved: " + saved if saved != "" else ""])


## Plays the shown step's note.
func play() -> void:
	var file: String = _session.note_of(_model.step)
	if file == "":
		return
	var why: String = recorder.play(_store.note_path(file))
	if why != "":
		_model.notice = "Note not played: %s" % why


## Once a frame: keeps the page's note words current, and ends a note when
## the page is no longer `open`, the recorder stopped, or the limit is reached.
func tend(open: bool) -> void:
	_model.mic_allowed = recorder.permission() != ChecklistRecorder.REFUSED
	if not is_recording():
		return
	if not open or not recorder.is_recording() or recorder.seconds() >= rules.max_seconds:
		finish()
	else:
		_model.recording_seconds = recorder.seconds()


## The page closed or pinned, or focus went: ends a note and any playback.
func stop() -> void:
	finish()
	if recorder != null:
		recorder.stop_playing()


func _step_id() -> String:
	return _session.checklist.steps[_step].id if _step >= 0 else ""


## Focus lost in the headset (headset off, system menu) or on the desktop.
func _watch_focus(rig: Node) -> void:
	var openxr: OpenXRInterface = XRServer.find_interface("OpenXR") as OpenXRInterface
	if openxr != null and openxr.is_initialized():
		openxr.session_visible.connect(stop)
	var window: Window = rig.get_window() if rig.is_inside_tree() else null
	if window != null:
		window.focus_exited.connect(stop)
