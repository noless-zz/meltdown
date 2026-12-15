class_name ChecklistBoardModel
extends RefCounted

## What the checklist board (#2228, DEV-6, DEV-7) shows, with no nodes: the
## shown step's part as rows (each step's mark as a box and whether it has a
## spoken note, the shown step highlighted), the step in large words below,
## and the buttons the pilot points at and presses with the trigger. It wraps
## the page's model (`ChecklistPageModel`), which keeps the step, the marks'
## words and every press, so a button does exactly what the page's choice of
## the same name did, and the stick still works as on the page.
##
## Pointing at a button highlights it as a stick step would, when the aim moves
## onto it, and a confirm then acts on the button the aim is on
## (`ChecklistPageModel.pointed`); next and back move between steps and change
## no mark. Hear note is shown but disabled on a step with no note, and record
## note is disabled once the microphone was refused, each with its reason. It
## sits beside `main.gd` because it reads the `meta/` checklist and hands the
## `xr/` board plain words. It writes no simulation state (ARC-3, MP-2).
##
## Last comes the board's own pin (#2229, `STAY`): pinned, the board keeps its
## offset from the pilot (`ChecklistBoardPlace`); the wiring says which with
## `pinned_here`. The page's Pin still shrinks the page to one line.
##
## When the build ships more than one gate's checklist, a switch button before
## the pin (`SWITCH`, #2389) names the next one; the wiring sets `switch_to`.

## The buttons always on the board, left to right (the issue's order).
const BUTTONS: Array[String] = [ChecklistPageModel.BACK, ChecklistPageModel.NEXT, ChecklistPageModel.PASS,
	ChecklistPageModel.FAIL, ChecklistPageModel.TBD, ChecklistPageModel.NOTE, ChecklistPageModel.PLAY]
const WORDS: Dictionary = {ChecklistPageModel.BACK: "Back", ChecklistPageModel.NEXT: "Next",
	ChecklistPageModel.PLAY: "Hear note"}
## The board's pin (#2229), a press the wiring takes; its words by `pinned_here`.
const STAY: String = "stay"
const STAY_WORDS: String = "Pin to me"
const UNSTAY_WORDS: String = "Unpin"
## The switch to the next gate's checklist (#2389), a press the wiring takes.
const SWITCH: String = "switch"
const SWITCH_WORDS: String = "Switch to %s"
## The note button's words while it can record.
const RECORD_WORDS: String = "Record note"
## A disabled button's reason as short as its face has room for; the words
## area says why the microphone was refused in full.
const SHORT_REASONS: Dictionary = {ChecklistPageModel.PLAY: "no note", ChecklistPageModel.NOTE: "no mic"}

var page: ChecklistPageModel
## Whether the board is pinned to the pilot now; the wiring sets it.
var pinned_here: bool = false
## The next checklist's short name (its id in capitals, "G5"), or "" for none; the wiring sets it.
var switch_to: String = ""
## The button the aim was on last frame, or "".
var _aimed: String = ""


func _init(p_page: ChecklistPageModel) -> void:
	page = p_page


## The board's buttons: `BUTTONS`, then the page's other choices for the step
## shown (its remark, its action, pin and close) in the page's order, then
## `SWITCH` while there is another checklist, then `STAY`.
func buttons() -> Array[String]:
	var listed: Array[String] = BUTTONS.duplicate()
	for name: String in page.choices():
		if not listed.has(name):
			listed.append(name)
	if switch_to != "":
		listed.append(SWITCH)
	listed.append(STAY)
	return listed


## Why `name` cannot be pressed now, or "" when it can.
func disabled_reason(name: String) -> String:
	if name == ChecklistPageModel.PLAY and page.session.note_of(page.step) == "":
		return ChecklistPageModel.NO_NOTE
	if name == ChecklistPageModel.NOTE and not page.mic_allowed:
		return ChecklistPageModel.MIC_REFUSED
	return ""


## The words on button `name`.
func button_text(name: String) -> String:
	if WORDS.has(name):
		return WORDS[name]
	if name == STAY:
		return UNSTAY_WORDS if pinned_here else STAY_WORDS
	if name == SWITCH:
		return SWITCH_WORDS % switch_to
	if name == ChecklistPageModel.NOTE:
		return page.choice_text(ChecklistPageModel.NOTE) if page.recording else RECORD_WORDS
	return page.choice_text(name)


## The highlighted button: the one the aim is on, else the page's choice.
func highlighted() -> String:
	return page.pointed if page.pointed != "" else page.choices()[page.choice]


## One frame of the aim on button `name` ("" for none). The aim moving onto a
## button highlights it; on none, the highlight stays where it was.
func point(name: String) -> void:
	if name == _aimed:
		return
	_aimed = name
	page.pointed = name
	var at: int = page.choices().find(name)
	if at >= 0:
		page.choice = at


## The rows of the shown step's part, top to bottom: {"index", "id", "text",
## "state" (`ChecklistSession.OPEN` or a mark), "noted", "current"}.
func rows() -> Array[Dictionary]:
	var checklist: Checklist = page.session.checklist
	var part: int = page.current_step().part
	var listed: Array[Dictionary] = []
	for index: int in checklist.steps.size():
		var item: ChecklistStep = checklist.steps[index]
		if item.part != part:
			continue
		listed.append({"index": index, "id": item.id, "text": item.do_text,
			"state": page.session.state_of(index), "noted": page.session.note_of(index) != "",
			"current": index == page.step})
	return listed


## The rows a board with room for `shown` rows draws: a window of `rows()`
## that keeps the shown step in view, near its middle when the part is long.
func rows_in_view(shown: int) -> Array[Dictionary]:
	var all: Array[Dictionary] = rows()
	if all.size() <= shown:
		return all
	var at: int = 0
	for index: int in all.size():
		if bool(all[index]["current"]):
			at = index
	var first: int = clampi(at - shown / 2, 0, all.size() - shown)
	return all.slice(first, first + shown)


## What the xr board draws: {"rows": `rows_in_view(shown)`, "text": the step in
## large words, with the microphone's refusal when there was one, "buttons":
## [{"name", "text", "disabled" (its reason or ""), "short" (that reason cut
## to fit the button), "lit"}], "part": the part's title}.
func view(shown: int) -> Dictionary:
	var listed: Array[Dictionary] = []
	var lit: String = highlighted()
	for name: String in buttons():
		var why: String = disabled_reason(name)
		listed.append({"name": name, "text": button_text(name), "disabled": why,
			"short": str(SHORT_REASONS.get(name, why)) if why != "" else "", "lit": name == lit})
	var lines: Array[String] = page.page_lines(false)
	if disabled_reason(ChecklistPageModel.NOTE) != "":
		lines.append("%s: %s" % [RECORD_WORDS, disabled_reason(ChecklistPageModel.NOTE)])
	return {
		"rows": rows_in_view(shown),
		"text": "\n".join(lines),
		"buttons": listed,
		"part": page.session.checklist.parts[page.current_step().part],
	}
