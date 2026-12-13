extends RefCounted

## Spoken checklist notes without the wiring (#1541, DEV-6, DEV-1): the page
## offers Note beside the marks and Play once there is a note; while
## recording only letting go counts; the session lists a note with its
## result and a saved file brings it back; files without notes read as
## before; the store names and removes note files; the limits are data.

const Page := preload("res://tests/test_checklist_page_model.gd")
const SCRATCH: String = "user://test_checklist_notes_"


func test_note_sits_beside_the_marks_and_play_comes_with_a_note() -> String:
	var model: ChecklistPageModel = Page.opened()
	var before: Array[String] = model.choices()
	model.session.set_note(0, "t1_a_1Z.wav")
	var after: Array[String] = model.choices()
	if before.slice(0, 4) != [ChecklistPageModel.PASS, ChecklistPageModel.FAIL, ChecklistPageModel.TBD, ChecklistPageModel.NOTE]:
		return "choices %s" % [before]
	if before.has(ChecklistPageModel.PLAY) or after[4] != ChecklistPageModel.PLAY:
		return "play: before %s, after %s" % [before, after]
	return "" if after[-1] == ChecklistPageModel.CLOSE else "close is not last: %s" % [after]


func test_a_press_on_note_starts_and_letting_go_stops() -> String:
	var model: ChecklistPageModel = Page.opened()
	model.choice = model.choices().find(ChecklistPageModel.NOTE)
	var started: String = model.press({DevMenuModel.CONFIRM: true})
	if started != ChecklistPageModel.NOTE:
		return "a press on Note gave %s" % started
	model.recording = true  # The wiring started the microphone.
	var held: String = model.press({DevMenuModel.CONFIRM: true, DevMenuModel.DOWN: true})
	if held != "" or model.step != 0:
		return "while held: %s, step %d" % [held, model.step]
	var stopped: String = model.press({})
	return "" if stopped == ChecklistPageModel.NOTE_STOP else "letting go gave %s" % stopped


func test_the_page_shows_recording_the_note_mark_and_a_refusal() -> String:
	var model: ChecklistPageModel = Page.opened()
	model.choice = model.choices().find(ChecklistPageModel.NOTE)
	if not "\n".join(model.page_lines()).contains("Hold: record a note"):
		return "no note choice: %s" % [model.page_lines()]
	model.recording = true
	model.recording_seconds = 12.4
	model.recording_limit = 60.0
	if not "\n".join(model.page_lines()).contains("Recording 12 of 60 s"):
		return "recording shows %s" % [model.page_lines()]
	model.recording = false
	model.session.set_note(0, "t1_a_1Z.wav")
	model.session.mark(0, ChecklistSession.FAIL, "", {}, "t")
	model.show_step(0)
	var noted: String = "\n".join(model.page_lines())
	if not noted.contains("Marked fail · has a spoken note") or not noted.contains("record again"):
		return "noted step shows %s" % noted
	model.session.set_note(1, "t1_b_1Z.wav")
	model.show_step(1)
	if not "\n".join(model.page_lines()).contains("Not marked yet · has a spoken note"):
		return "an unmarked noted step shows %s" % [model.page_lines()]
	model.mic_allowed = false
	return "" if "\n".join(model.page_lines()).contains("Note: microphone not allowed") else "refused shows %s" % [model.page_lines()]


func test_the_session_lists_a_note_with_its_result_and_takes_it_back() -> String:
	var session: ChecklistSession = ChecklistFixtures.session()
	session.mark(0, ChecklistSession.PASS, "", {}, "t")
	if session.set_note(0, "one.wav") != "" or session.set_note(0, "two.wav") != "one.wav":
		return "set_note did not hand back the replaced file"
	session.set_note(2, "three.wav")  # A note on an unmarked step.
	var saved: Dictionary = JSON.parse_string(JSON.stringify(session.results("abc")))
	var steps: Array = saved["steps"]
	if steps[0].get("note") != "two.wav" or steps[1].has("note") or steps[2].get("note") != "three.wav":
		return "results %s" % [steps]
	var again: ChecklistSession = ChecklistFixtures.session()
	var marks: int = again.restore(saved)
	if marks != 1 or again.note_of(0) != "two.wav" or again.note_of(2) != "three.wav" or again.mark_of(2) != "":
		return "restored %d marks, notes %s" % [marks, again.notes]
	return ""


func test_results_without_notes_read_as_before_and_a_path_is_not_a_note() -> String:
	var session: ChecklistSession = ChecklistFixtures.session()
	session.mark(1, ChecklistSession.TBD, "unclear", {"preset": 2}, "t")
	var plain: Dictionary = session.results("abc")
	for entry: Dictionary in plain["steps"]:
		if entry.has("note"):
			return "a step without a note lists one: %s" % [entry]
	if plain["format"] != ChecklistSession.FORMAT:
		return "the format is %s, want %d" % [plain["format"], ChecklistSession.FORMAT]
	var again: ChecklistSession = ChecklistFixtures.session()
	var saved: Dictionary = JSON.parse_string(JSON.stringify(plain))
	saved["steps"][0]["note"] = "../../escape.wav"
	if again.restore(saved) != 1 or again.remark_of(1) != "unclear" or not again.notes.is_empty():
		return "restored notes %s" % [again.notes]
	return ""


func test_the_store_names_notes_by_checklist_step_and_time_and_removes_them() -> String:
	var name: String = ChecklistStore.note_file("g6", "base_room", "2026-11-30T01:10:05Z")
	if name != "g6_base_room_20261130T011005Z.wav":
		return "named %s" % name
	var store: ChecklistStore = ChecklistStore.new()
	if store.note_dir() != "user://meltdown_checklist_notes":
		return "notes go to %s" % store.note_dir()
	store.prefix = SCRATCH
	var path: String = store.note_path(name, true)
	FileAccess.open(path, FileAccess.WRITE).close()
	if not FileAccess.file_exists(path):
		return "could not write %s" % path
	if store.remove_note(name) != "" or FileAccess.file_exists(path):
		return "%s not removed" % path
	return "" if store.remove_note(name) == "" else "removing a gone note failed"


func test_the_limits_are_data_and_a_bad_file_keeps_the_defaults() -> String:
	var rules: ChecklistNoteRules = ChecklistNoteRules.new()
	if rules.error != "" or rules.max_seconds != 60.0 or rules.ask_line.strip_edges() == "":
		return "shipped rules: %s, %s s" % [rules.error, rules.max_seconds]
	var path: String = SCRATCH + "rules.json"
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string('{"max_seconds": 0, "min_seconds": 0.5, "ask_line": "x"}')
	file.close()
	var bad: ChecklistNoteRules = ChecklistNoteRules.new(path)
	if not bad.error.contains("max_seconds") or bad.max_seconds != 60.0:
		return "a zero limit gave %s, %s s" % [bad.error, bad.max_seconds]
	return ""


func test_with_no_microphone_every_note_is_refused() -> String:
	var none: ChecklistRecorder = ChecklistRecorder.new()
	if none.permission() != ChecklistRecorder.REFUSED or none.start() == "" or none.is_recording():
		return "the base recorder records"
	return ""
