extends RefCounted

## The TBD mark (#2227, DEV-6, DEV-7, ARC-3): a step is open, pass, fail or
## tbd; tbd is set on purpose and counted apart from open; moving between
## steps changes no mark; a tbd mark and a spoken note survive closing and
## reopening the game; a results file saved before TBD (format 1, with skip)
## still loads with its marks.

const Page := preload("res://tests/test_checklist_page_model.gd")
const SCRATCH: String = "user://test_checklist_tbd_"
const CONTEXT: Dictionary = {"preset": 1, "source": ""}
const TIME: String = "2026-12-13T01:00:00Z"
const STATES: Array[String] = [ChecklistSession.OPEN, ChecklistSession.PASS, ChecklistSession.FAIL, ChecklistSession.TBD]
## A format 1 file as the headset wrote it before #2227: a, b and c marked
## pass, fail and skip in a four-step list, d never looked at.
const FORMAT_1: String = '{"format": 1, "checklist": "t1", "title": "T", "issue": 7, "build": "27d2d4b", ' \
	+ '"started": "2026-12-01T18:00:00Z", "updated": "2026-12-01T18:15:00Z", ' \
	+ '"counts": {"pass": 1, "fail": 1, "skip": 1, "open": 0}, "steps": [' \
	+ '{"id": "a", "part": "P", "do": "A", "mark": "pass", "remark": "", "time": "t", "preset": 1, "source": "page"}, ' \
	+ '{"id": "b", "part": "P", "do": "B", "mark": "fail", "remark": "unclear", "time": "t", "preset": 2, "source": "page"}, ' \
	+ '{"id": "c", "part": "P", "do": "C", "mark": "skip", "remark": "", "time": "t", "preset": 1, "source": "page", ' \
	+ '"note": "t1_c_20261201T181000Z.wav"}]}'


static func scratch_store() -> ChecklistStore:
	var made: ChecklistStore = ChecklistStore.new()
	made.prefix = SCRATCH
	DirAccess.remove_absolute(made.path_for("t1"))
	return made


func test_every_step_is_open_pass_fail_or_tbd_and_starts_open() -> String:
	var session: ChecklistSession = ChecklistFixtures.session()
	for index: int in session.checklist.steps.size():
		if session.state_of(index) != ChecklistSession.OPEN:
			return "step %d starts %s, want open" % [index, session.state_of(index)]
	session.mark(0, ChecklistSession.PASS, "", CONTEXT, TIME)
	session.mark(1, ChecklistSession.FAIL, "", CONTEXT, TIME)
	session.mark(2, ChecklistSession.TBD, "", CONTEXT, TIME)
	var seen: Array[String] = [session.state_of(0), session.state_of(1), session.state_of(2)]
	if seen != [ChecklistSession.PASS, ChecklistSession.FAIL, ChecklistSession.TBD]:
		return "states %s" % [seen]
	for index: int in session.checklist.steps.size():
		if not STATES.has(session.state_of(index)):
			return "step %d is %s" % [index, session.state_of(index)]
	return ""


func test_open_is_not_a_mark_and_skip_is_no_longer_offered() -> String:
	var session: ChecklistSession = ChecklistFixtures.session()
	for refused: String in [ChecklistSession.OPEN, ChecklistSession.LEGACY_SKIP]:
		if session.mark(0, refused, "", CONTEXT, TIME) == "":
			return "\"%s\" was taken as a mark" % refused
	return "" if session.marks.is_empty() else "marks %s" % session.marks


func test_tbd_is_counted_apart_from_open() -> String:
	var session: ChecklistSession = ChecklistFixtures.session()
	session.mark(1, ChecklistSession.TBD, "", CONTEXT, TIME)
	var want: Dictionary = {"pass": 0, "fail": 0, "tbd": 1, "open": 2}
	if session.counts() != want:
		return "counts %s, want %s" % [session.counts(), want]
	var results: Dictionary = session.results("abc")
	if results["counts"] != want or results["steps"][1]["mark"] != "tbd" or results["steps"][0]["mark"] != null:
		return "results %s" % results
	return "" if results["format"] == 2 else "format %s, want 2" % results["format"]


func test_next_and_back_change_no_mark() -> String:
	var model: ChecklistPageModel = Page.opened()
	model.session.mark(0, ChecklistSession.TBD, "", CONTEXT, TIME)
	model.session.mark(1, ChecklistSession.PASS, "", CONTEXT, TIME)
	var before: Dictionary = model.session.marks.duplicate(true)
	for action: String in [DevMenuModel.DOWN, DevMenuModel.DOWN, DevMenuModel.UP, DevMenuModel.UP, DevMenuModel.UP,
			DevMenuModel.DOWN]:
		if Page.tap(model, action) != "":
			return "%s returned something to do" % action
	if model.session.marks != before:
		return "marks %s, were %s" % [model.session.marks, before]
	return "" if model.session.state_of(2) == ChecklistSession.OPEN else "step c became %s" % model.session.state_of(2)


func test_the_page_offers_tbd_beside_pass_and_fail_and_shows_it() -> String:
	var model: ChecklistPageModel = Page.opened()
	var marks_offered: Array[String] = model.choices().slice(0, 3)
	if marks_offered != [ChecklistPageModel.PASS, ChecklistPageModel.FAIL, ChecklistPageModel.TBD]:
		return "choices start %s" % [marks_offered]
	if model.choice_text(ChecklistPageModel.TBD) != "TBD":
		return "the choice reads %s" % model.choice_text(ChecklistPageModel.TBD)
	model.choice = 2
	if Page.tap(model, DevMenuModel.CONFIRM) != "mark:tbd":
		return "confirming TBD did not ask for a tbd mark"
	model.session.mark(model.step, ChecklistSession.TBD, "", CONTEXT, TIME)  # As the wiring does.
	var text: String = "\n".join(model.page_lines())
	for want: String in ["Marked tbd", "0 pass · 0 fail · 1 tbd · 2 open"]:
		if not text.contains(want):
			return "no \"%s\" in\n%s" % [want, text]
	return ""


func test_a_tbd_mark_and_a_note_survive_closing_and_reopening() -> String:
	var store: ChecklistStore = scratch_store()
	var session: ChecklistSession = ChecklistFixtures.session()
	session.mark(1, ChecklistSession.TBD, "unclear", CONTEXT, TIME)
	session.set_note(1, "t1_b_20261213T010000Z.wav")
	var problem: String = store.save(session, "abc123")
	if problem != "":
		return problem
	var reopened: ChecklistSession = ChecklistFixtures.session()
	var taken: int = store.load_into(reopened)
	DirAccess.remove_absolute(store.path_for("t1"))
	if taken != 1 or reopened.state_of(1) != ChecklistSession.TBD or reopened.remark_of(1) != "unclear":
		return "took %d, step b %s (%s)" % [taken, reopened.state_of(1), reopened.remark_of(1)]
	if reopened.note_of(1) != "t1_b_20261213T010000Z.wav":
		return "note %s" % reopened.note_of(1)
	return "" if reopened.counts()["tbd"] == 1 and reopened.counts()["open"] == 2 else "counts %s" % reopened.counts()


func test_a_format_1_file_still_loads_with_its_marks() -> String:
	var checklist: Checklist = Checklist.parse(ChecklistFixtures.TEXT.replace(
		'{"id": "c", "do": "C", "look_for": "c", "action": {"seed": 31}}',
		'{"id": "c", "do": "C", "look_for": "c"}, {"id": "d", "do": "D", "look_for": "d"}'))
	if checklist.steps.size() != 4:
		return "fixture: %s" % checklist.error
	var session: ChecklistSession = ChecklistSession.new(checklist)
	var taken: int = session.restore(JSON.parse_string(FORMAT_1))
	if taken != 3:
		return "took %d marks, want 3" % taken
	var states: Array[String] = []
	for index: int in 4:
		states.append(session.state_of(index))
	if states != [ChecklistSession.PASS, ChecklistSession.FAIL, ChecklistSession.TBD, ChecklistSession.OPEN]:
		return "states %s, want pass, fail, tbd (the old skip), open" % [states]
	if session.remark_of(1) != "unclear" or session.note_of(2) != "t1_c_20261201T181000Z.wav":
		return "remark %s, note %s" % [session.remark_of(1), session.note_of(2)]
	return "" if session.current == 3 else "opens on step %d, want the open d" % session.current


func test_checklist_code_stays_out_of_the_simulation() -> String:
	for path: String in ["res://meta/checklist_session.gd", "res://meta/checklist_store.gd",
			"res://checklist_page_model.gd"]:
		if not FileAccess.file_exists(path):
			return "%s is missing" % path
		var text: String = FileAccess.get_file_as_string(path)
		for banned: String in ["res://core/", "SimState", "Simulation", "extends Node"]:
			if text.contains(banned):
				return "%s mentions %s" % [path, banned]
	return ""
