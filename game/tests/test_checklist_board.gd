extends RefCounted

## The checklist board's model (#2228, DEV-6, DEV-7, ARC-3), no scene: the rows
## are the shown step's part with its marks and notes; the buttons are back,
## next, pass, fail, TBD, record note and hear note, then the step's other
## choices; hear note is disabled on a step with no note and record note once
## the microphone was refused, each with its reason; next and back change no
## mark; pointing highlights a button and the stick takes it back.

## Two parts: three steps, then five, so a long part needs a window.
const TEXT: String = '{"id": "t2", "title": "T", "issue": 7, "remarks": ["unclear"], "parts": [' \
	+ '{"title": "P", "steps": [{"id": "a", "do": "A", "look_for": "a", "action": {"comfort": 1}}, ' \
	+ '{"id": "b", "do": "B", "look_for": "b"}, {"id": "c", "do": "C", "look_for": "c"}]}, ' \
	+ '{"title": "Q", "steps": [{"id": "d", "do": "D", "look_for": "d"}, {"id": "e", "do": "E", "look_for": "e"}, ' \
	+ '{"id": "f", "do": "F", "look_for": "f"}, {"id": "g", "do": "G", "look_for": "g"}, ' \
	+ '{"id": "h", "do": "H", "look_for": "h"}]}]}'
const CONTEXT: Dictionary = {"preset": 2, "source": "seed:5"}
const TIME: String = "2026-12-13T07:00:00Z"


static func board() -> ChecklistBoardModel:
	var page: ChecklistPageModel = ChecklistPageModel.new(ChecklistSession.new(Checklist.parse(TEXT)))
	page.open()
	page.press({})  # The opening press let go.
	return ChecklistBoardModel.new(page)


static func held(action: String) -> Dictionary:
	return {action: true}


## A press and its release, as the wiring reads them on two frames.
static func press(model: ChecklistBoardModel, action: String) -> String:
	var result: String = model.page.press(held(action))
	model.page.press({})
	return result


func test_the_rows_are_the_shown_part_with_its_marks_and_notes() -> String:
	var model: ChecklistBoardModel = board()
	var session: ChecklistSession = model.page.session
	session.mark(0, ChecklistSession.PASS, "", CONTEXT, TIME)
	session.mark(1, ChecklistSession.TBD, "", CONTEXT, TIME)
	session.mark(4, ChecklistSession.FAIL, "", CONTEXT, TIME)
	session.set_note(1, "t2_b_1.wav")
	model.page.show_step(1)
	var rows: Array[Dictionary] = model.rows()
	var ids: Array[String] = []
	var states: Array[String] = []
	var noted: Array[bool] = []
	var current: Array[bool] = []
	for row: Dictionary in rows:
		ids.append(str(row["id"]))
		states.append(str(row["state"]))
		noted.append(bool(row["noted"]))
		current.append(bool(row["current"]))
	if ids != ["a", "b", "c"]:
		return "rows %s, want part P's steps" % [ids]
	if states != ["pass", "tbd", "open"] or noted != [false, true, false] or current != [false, true, false]:
		return "states %s, noted %s, current %s" % [states, noted, current]
	model.page.show_step(4)
	var second: Array[String] = []
	for row: Dictionary in model.rows():
		second.append("%s:%s" % [row["id"], row["state"]])
	if second != ["d:open", "e:fail", "f:open", "g:open", "h:open"]:
		return "part Q's rows %s" % [second]
	return ""


func test_a_long_part_keeps_the_shown_step_in_view() -> String:
	var model: ChecklistBoardModel = board()
	var seen: Array[String] = []
	for step: int in [3, 5, 7]:
		model.page.show_step(step)
		var ids: Array[String] = []
		for row: Dictionary in model.rows_in_view(3):
			ids.append(str(row["id"]))
		seen.append("".join(ids))
	return "" if seen == ["def", "efg", "fgh"] else "windows %s" % [seen]


func test_the_buttons_are_the_seven_then_the_steps_other_choices() -> String:
	var model: ChecklistBoardModel = board()
	var first: Array[String] = model.buttons()
	if first.slice(0, 7) != ChecklistBoardModel.BUTTONS:
		return "buttons start %s" % [first]
	if first.slice(7) != [ChecklistPageModel.REMARK, ChecklistPageModel.DO, ChecklistPageModel.PIN, ChecklistPageModel.CLOSE,
			ChecklistBoardModel.STAY]:
		return "step a's other buttons %s" % [first.slice(7)]
	model.page.show_step(1)
	if model.buttons().slice(7) != [ChecklistPageModel.REMARK, ChecklistPageModel.PIN, ChecklistPageModel.CLOSE,
			ChecklistBoardModel.STAY]:
		return "step b's other buttons %s" % [model.buttons().slice(7)]
	var words: Array[String] = []
	for name: String in ChecklistBoardModel.BUTTONS:
		words.append(model.button_text(name))
	if words != ["Back", "Next", "Pass", "Fail", "TBD", "Record note", "Hear note"]:
		return "words %s" % [words]
	return ""


func test_hear_note_is_disabled_on_a_step_with_no_note() -> String:
	var model: ChecklistBoardModel = board()
	if model.disabled_reason(ChecklistPageModel.PLAY) != ChecklistPageModel.NO_NOTE:
		return "hear note without a note: \"%s\"" % model.disabled_reason(ChecklistPageModel.PLAY)
	if _button(model, ChecklistPageModel.PLAY)["disabled"] != ChecklistPageModel.NO_NOTE:
		return "the view's hear note %s" % [_button(model, ChecklistPageModel.PLAY)]
	model.page.pointed = ChecklistPageModel.PLAY
	var result: String = press(model, DevMenuModel.CONFIRM)
	if result != "" or model.page.notice != ChecklistPageModel.NO_NOTE:
		return "pressed without a note: \"%s\", notice \"%s\"" % [result, model.page.notice]
	model.page.session.set_note(0, "t2_a_1.wav")
	if model.disabled_reason(ChecklistPageModel.PLAY) != "":
		return "hear note with a note: \"%s\"" % model.disabled_reason(ChecklistPageModel.PLAY)
	result = press(model, DevMenuModel.CONFIRM)
	return "" if result == ChecklistPageModel.PLAY else "pressed with a note: \"%s\"" % result


func test_record_note_is_disabled_without_the_microphone_with_the_reason() -> String:
	var model: ChecklistBoardModel = board()
	if model.disabled_reason(ChecklistPageModel.NOTE) != "":
		return "record note with the microphone: \"%s\"" % model.disabled_reason(ChecklistPageModel.NOTE)
	model.page.mic_allowed = false
	var shown: Dictionary = _button(model, ChecklistPageModel.NOTE)
	if model.disabled_reason(ChecklistPageModel.NOTE) != ChecklistPageModel.MIC_REFUSED or shown["disabled"] != ChecklistPageModel.MIC_REFUSED:
		return "refused: reason \"%s\", view %s" % [model.disabled_reason(ChecklistPageModel.NOTE), shown]
	return ""


func test_next_and_back_move_and_change_no_mark() -> String:
	var model: ChecklistBoardModel = board()
	var session: ChecklistSession = model.page.session
	session.mark(0, ChecklistSession.FAIL, "", CONTEXT, TIME)
	model.page.show_step(0)
	var before: Dictionary = session.marks.duplicate(true)
	var steps: Array[int] = []
	model.point(ChecklistPageModel.NEXT)
	for _press: int in 2:
		press(model, DevMenuModel.CONFIRM)
		steps.append(model.page.step)
	model.point(ChecklistPageModel.BACK)
	for _press: int in 3:
		press(model, DevMenuModel.CONFIRM)
		steps.append(model.page.step)
	if steps != [1, 2, 1, 0, 7]:
		return "steps %s, want next twice then back three times, wrapping" % [steps]
	if session.marks != before or session.counts()[ChecklistSession.OPEN] != 7:
		return "marks changed: %s" % [session.marks]
	return ""


func test_pointing_highlights_a_button_and_the_stick_takes_it_back() -> String:
	var model: ChecklistBoardModel = board()
	if model.highlighted() != ChecklistPageModel.PASS:
		return "opens on %s, want pass" % model.highlighted()
	model.point(ChecklistPageModel.TBD)
	if model.highlighted() != ChecklistPageModel.TBD or not _button(model, ChecklistPageModel.TBD)["lit"]:
		return "pointing at TBD lights %s" % model.highlighted()
	if press(model, DevMenuModel.CONFIRM) != ChecklistPageModel.MARK_PREFIX + ChecklistPageModel.TBD:
		return "confirm on TBD did not mark TBD"
	model.point(ChecklistPageModel.FAIL)
	press(model, DevMenuModel.RIGHT)
	model.point(ChecklistPageModel.FAIL)  # A still hand does not take it back.
	if model.highlighted() != ChecklistPageModel.TBD:
		return "after the stick %s is lit, want TBD" % model.highlighted()
	model.point("")
	model.point(ChecklistPageModel.NEXT)
	return "" if model.highlighted() == ChecklistPageModel.NEXT else "next not lit: %s" % model.highlighted()


func test_the_view_lists_rows_words_and_buttons() -> String:
	var model: ChecklistBoardModel = board()
	var view: Dictionary = model.view(4)
	var names: Array[String] = []
	for button: Dictionary in view["buttons"]:
		names.append(str(button["name"]))
	if names != model.buttons() or (view["rows"] as Array).size() != 3 or view["part"] != "P":
		return "view %s" % [view]
	var text: String = view["text"]
	if not text.contains("Do: A") or text.contains("< Pass >"):
		return "the words \"%s\" should hold the step and leave the choices to the buttons" % text
	return ""


static func _button(model: ChecklistBoardModel, name: String) -> Dictionary:
	for button: Dictionary in model.view(7)["buttons"]:
		if button["name"] == name:
			return button
	return {}
