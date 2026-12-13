class_name ChecklistPageModel
extends RefCounted

## What the checklist page (#1325) shows and what each press does; no nodes,
## `ChecklistPage` draws its lines. It sits beside `main.gd` because it reads
## the `meta/` checklist and the `xr/` page draws only text. Input is the dev menu's named actions
## (`DevMenuModel.ACTIONS`), each counted once on the frame it is pressed:
## the stick up and down moves between steps, left and right between the
## choices under the step, and A confirms one. B and Y step the remark too,
## as they step the dev menu's seed, so a remark needs no walk along the row.
##
## `press` returns what was confirmed: `mark:<pass|fail|tbd>` (with `remark`
## to go with it), `do` (the step's action), `pin` or `close`; "" otherwise.
##
## Spoken notes (#1541): beside the marks, `note` is held to record. A press
## on it returns `note`; the wiring starts the microphone and sets
## `recording`. While recording every other press is ignored, and letting go
## of confirm returns `note_stop`. `play` plays the step's note back.
## Choosing the remark steps it here and returns "". The model only returns
## these; marking and acting are the wiring's (ARC-3).
##
## The board (#2228) adds next and back, and sets `pointed` to the button the
## aim is on, which a confirm then takes instead of the highlighted choice.

const PASS: String = ChecklistSession.PASS
const FAIL: String = ChecklistSession.FAIL
const TBD: String = ChecklistSession.TBD
const REMARK: String = "remark"
const DO: String = "do"
const PIN: String = "pin"
const CLOSE: String = "close"
const NOTE: String = "note"
const NOTE_STOP: String = "note_stop"
const PLAY: String = "play"
## The board's step buttons (#2228); the stick's up and down do the same.
const BACK: String = "back"
const NEXT: String = "next"
## What the page says when hear note is pressed on a step without one.
const NO_NOTE: String = "No spoken note on this step"
## What the note choice says while the microphone is refused (#1541).
const MIC_REFUSED: String = "microphone not allowed"
const MARK_PREFIX: String = "mark:"
const CHOICE_WORDS: Dictionary = {PASS: "Pass", FAIL: "Fail", TBD: "TBD", PIN: "Pin", CLOSE: "Close", PLAY: "Play note"}

var session: ChecklistSession
## The step shown, an index into the checklist's steps.
var step: int = 0
## The highlighted choice, an index into `choices()`.
var choice: int = 0
## The remark the next mark carries; "" for none.
var remark: String = ""
## Why the step's action did nothing, shown under its mark until the next press; "" for none.
var notice: String = ""
## Whether a note is being recorded on the step shown; the wiring sets it.
var recording: bool = false
## How long the note being recorded has gone, and may go, in seconds.
var recording_seconds: float = 0.0
var recording_limit: float = 0.0
## False once the microphone was refused; the note choice then says so.
var mic_allowed: bool = true
## The board button the aim is on (#2228), which confirm then acts on instead
## of the highlighted choice; "" while the aim is on no button.
var pointed: String = ""

var _held: Dictionary = {}


func _init(p_session: ChecklistSession) -> void:
	session = p_session


## On the step to do next, its saved remark chosen. Every action counts as
## held, so the press that opened the page has to be let go first.
func open() -> void:
	show_step(session.current)
	for action: String in DevMenuModel.ACTIONS:
		_held[action] = true


## Shows step `index` with the first choice highlighted.
func show_step(index: int) -> void:
	step = clampi(index, 0, session.checklist.steps.size() - 1)
	choice = 0
	remark = session.remark_of(step)
	notice = ""


func current_step() -> ChecklistStep:
	return session.checklist.steps[step]


## The choices under the step, left to right: the marks, the note and its
## playback when there is one, the remark when the step offers any, its
## action when it has one, then pin and close.
func choices() -> Array[String]:
	var listed: Array[String] = [PASS, FAIL, TBD, NOTE]
	if session.note_of(step) != "":
		listed.append(PLAY)
	if not current_step().remarks.is_empty():
		listed.append(REMARK)
	if current_step().action != ChecklistStep.ACTION_NONE:
		listed.append(DO)
	listed.append_array([PIN, CLOSE])
	return listed


## One frame of named actions held; returns what was confirmed, or "".
func press(held: Dictionary) -> String:
	if recording:
		return _press_recording(held)
	var result: String = ""
	var acted: bool = false
	for action: String in DevMenuModel.ACTIONS:
		var down: bool = bool(held.get(action, false))
		if down and not bool(_held.get(action, false)) and not acted:
			acted = true
			result = _act(action)
		_held[action] = down
	return result


## Steps the remark through none and the step's remarks by `direction`.
func step_remark(direction: int) -> void:
	var listed: Array[String] = [""]
	listed.append_array(current_step().remarks)
	remark = listed[posmod(listed.find(remark) + direction, listed.size())]


## The words a choice shows; the remark and action name their value.
func choice_text(name: String) -> String:
	match name:
		REMARK: return "Remark: %s" % (remark if remark != "" else "none")
		NOTE: return _note_text()
		DO: return "Do: %s" % current_step().action_text()
	return str(CHOICE_WORDS.get(name, name))


## The full page, top to bottom: where in the checklist, what to do, what to
## look for, the step's mark, the choices with the highlighted one between
## `<` and `>` (left out for the board, which draws them as buttons), and the tally.
func page_lines(with_choices: bool = true) -> Array[String]:
	var checklist: Checklist = session.checklist
	var item: ChecklistStep = current_step()
	var lines: Array[String] = ["%s · %s · %d/%d" % [checklist.title, checklist.parts[item.part],
		step + 1, checklist.steps.size()]]
	lines.append("Do: %s" % item.do_text)
	lines.append("Look for: %s" % item.look_for)
	var marked: String = session.mark_of(step)
	var noted: String = session.remark_of(step)
	if marked == "":
		lines.append("Not marked yet")
	else:
		lines.append("Marked %s%s" % [choice_text(marked).to_lower(), " (%s)" % noted if noted != "" else ""])
	if session.note_of(step) != "":
		lines[-1] += " · has a spoken note"
	if notice != "":
		lines.append(notice)
	if with_choices:
		var row: Array[String] = []
		var listed: Array[String] = choices()
		for index: int in listed.size():
			var words: String = choice_text(listed[index])
			row.append("< %s >" % words if index == choice else words)
		lines.append("   ".join(row))
	var tally: Dictionary = session.counts()
	lines.append("%d pass · %d fail · %d tbd · %d open" % [tally[PASS], tally[FAIL], tally[TBD],
		tally[ChecklistSession.OPEN]])
	return lines


## The pinned page's one line: the step to do next and what to do.
func pinned_line() -> String:
	var steps: Array[ChecklistStep] = session.checklist.steps
	return "%d/%d  %s" % [session.current + 1, steps.size(), steps[session.current].do_text]


func _act(action: String) -> String:
	notice = ""
	match action:
		DevMenuModel.UP, DevMenuModel.DOWN:
			var count: int = session.checklist.steps.size()
			show_step(posmod(step + (-1 if action == DevMenuModel.UP else 1), count))
		DevMenuModel.LEFT, DevMenuModel.RIGHT:
			pointed = ""  # The stick takes the highlight back from the aim.
			choice = posmod(choice + (-1 if action == DevMenuModel.LEFT else 1), choices().size())
		DevMenuModel.CONFIRM:
			return _confirm()
		DevMenuModel.SEED_UP, DevMenuModel.SEED_DOWN:
			step_remark(1 if action == DevMenuModel.SEED_UP else -1)
	return ""


func _confirm() -> String:
	var picked: String = pointed if pointed != "" else choices()[choice]
	if picked == BACK or picked == NEXT:
		show_step(posmod(step + (-1 if picked == BACK else 1), session.checklist.steps.size()))
		return ""
	if picked == PLAY and session.note_of(step) == "":
		notice = NO_NOTE
		return ""
	if ChecklistSession.MARKS.has(picked):
		return MARK_PREFIX + picked
	if picked == REMARK:
		step_remark(1)
		return ""
	return picked


## While recording: only letting go of confirm counts, and it stops the note.
func _press_recording(held: Dictionary) -> String:
	for action: String in DevMenuModel.ACTIONS:
		_held[action] = bool(held.get(action, false))
	return "" if bool(_held[DevMenuModel.CONFIRM]) else NOTE_STOP


func _note_text() -> String:
	if recording:
		return "Recording %d of %d s, let go to stop" % [int(recording_seconds), int(recording_limit)]
	if not mic_allowed:
		return "Note: %s" % MIC_REFUSED
	return "Hold: record again" if session.note_of(step) != "" else "Hold: record a note"
