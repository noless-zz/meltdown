extends RefCounted

## Spoken notes on the checklist in the headset (#1541, DEV-6, DEV-10,
## ARC-3), through a fake microphone: held on Note it records, let go it
## stops and saves a file named by checklist, step and time beside the
## results; the limit stops it; a new note replaces the old file; play plays
## it; the microphone is asked for on the first note with a reason, and
## refused the rest still works; closing the page or losing focus stops it.

const Wiring := preload("res://tests/test_checklist_wiring.gd")
const Menu := preload("res://tests/test_dev_menu_wiring.gd")
const HOLD: Dictionary = {"right_button_lower": true}


## A wired checklist with `fake` as its microphone, no notes left from an earlier test.
static func wired(fake: ChecklistFakeRecorder) -> Array:
	var probe: ChecklistStore = ChecklistStore.new()
	probe.prefix = Wiring.SCRATCH
	_clear(probe)
	var applied: Array[String] = []
	var restarts: Array[String] = []
	var menu: DevMenuWiring = Menu.wired("seed:5", restarts)
	var checklist: ChecklistWiring = ChecklistWiring.new()
	checklist.store.prefix = Wiring.SCRATCH
	DirAccess.remove_absolute(checklist.store.path_for("t1"))
	checklist.apply_choice = func(choice: String) -> void: applied.append(choice)
	checklist.notes.recorder = fake
	var path: String = Menu.scratch("checklist_notes_t1.json")
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(ChecklistFixtures.TEXT)
	file.close()
	checklist.attach(null, menu, null, LevelStart.new(), Callable(), "abc123", path)
	checklist.open()
	checklist.read(Menu.pad_values())  # The opening press let go.
	return [menu, checklist]


static func _clear(store: ChecklistStore) -> void:
	if not DirAccess.dir_exists_absolute(store.note_dir()):
		return
	for name: String in DirAccess.get_files_at(store.note_dir()):
		DirAccess.remove_absolute(store.note_path(name))


## Highlights Note on the step shown, holds confirm for a frame, then lets go after `seconds`.
static func record(checklist: ChecklistWiring, fake: ChecklistFakeRecorder, seconds: float) -> void:
	checklist.model.choice = checklist.model.choices().find(ChecklistPageModel.NOTE)
	checklist.read(Menu.pad_values(HOLD))
	fake.elapsed = seconds
	checklist.read(Menu.pad_values(HOLD))
	checklist.read(Menu.pad_values())


static func saved(checklist: ChecklistWiring) -> Dictionary:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(checklist.store.path_for("t1")))
	return data if data is Dictionary else {}


static func notes_on_disk(checklist: ChecklistWiring) -> PackedStringArray:
	return DirAccess.get_files_at(checklist.store.note_dir())


func test_held_it_records_and_let_go_it_saves_a_named_file_listed_with_the_result() -> String:
	var fake: ChecklistFakeRecorder = ChecklistFakeRecorder.new()
	var pair: Array = wired(fake)
	var checklist: ChecklistWiring = pair[1]
	checklist.model.choice = checklist.model.choices().find(ChecklistPageModel.NOTE)
	checklist.read(Menu.pad_values(HOLD))
	var problem: String = ""
	if not fake.recording or not checklist.model.recording or not checklist.page.text().contains("Recording"):
		problem = "holding did not record: %s" % checklist.page.text()
	fake.elapsed = 4.0
	checklist.read(Menu.pad_values())
	var file: String = checklist.session.note_of(0)
	var data: Dictionary = saved(checklist)
	if problem != "":
		pass
	elif fake.recording or checklist.model.recording:
		problem = "letting go did not stop"
	elif not file.begins_with("t1_a_") or not file.ends_with(".wav") or file.contains(":"):
		problem = "note named %s" % file
	elif not FileAccess.file_exists(checklist.store.note_path(file)):
		problem = "no file at %s" % checklist.store.note_path(file)
	elif data.is_empty() or data["steps"][0].get("note") != file or data["steps"][0]["mark"] != null:
		problem = "results %s" % [data]
	elif not checklist.page.text().contains("has a spoken note") or not checklist.page.text().contains("Hear note") \
			or checklist.board.disabled_reason(ChecklistPageModel.PLAY) != "":  # The board's button (#2228).
		problem = "no mark or play on the page: %s" % checklist.page.text()
	Wiring.done(pair)
	return problem


func test_the_limit_stops_a_note_still_held() -> String:
	var fake: ChecklistFakeRecorder = ChecklistFakeRecorder.new()
	var pair: Array = wired(fake)
	var checklist: ChecklistWiring = pair[1]
	checklist.model.choice = checklist.model.choices().find(ChecklistPageModel.NOTE)
	checklist.read(Menu.pad_values(HOLD))
	fake.elapsed = checklist.notes.rules.max_seconds
	checklist.read(Menu.pad_values(HOLD))
	var problem: String = ""
	if fake.recording or checklist.session.note_of(0) == "":
		problem = "still recording at the limit, note %s" % checklist.session.note_of(0)
	else:
		checklist.read(Menu.pad_values())  # Letting go afterwards starts nothing.
		if fake.recording or notes_on_disk(checklist).size() != 1:
			problem = "letting go after the limit: %s" % [notes_on_disk(checklist)]
	Wiring.done(pair)
	return problem


func test_recording_again_replaces_the_note_and_deletes_the_old_file() -> String:
	var fake: ChecklistFakeRecorder = ChecklistFakeRecorder.new()
	var pair: Array = wired(fake)
	var checklist: ChecklistWiring = pair[1]
	var first: String = ChecklistStore.note_file("t1", "a", "2026-11-30T01:00:00Z")
	FileAccess.open(checklist.store.note_path(first, true), FileAccess.WRITE).close()
	checklist.session.set_note(0, first)
	record(checklist, fake, 2.0)
	var now: String = checklist.session.note_of(0)
	var problem: String = ""
	if now == first or now == "":
		problem = "note is %s" % now
	elif FileAccess.file_exists(checklist.store.note_path(first)):
		problem = "the old note %s is still there" % first
	elif notes_on_disk(checklist) != PackedStringArray([now]):
		problem = "files %s" % [notes_on_disk(checklist)]
	Wiring.done(pair)
	return problem


func test_a_tap_on_note_keeps_nothing_and_leaves_the_old_note() -> String:
	var fake: ChecklistFakeRecorder = ChecklistFakeRecorder.new()
	var pair: Array = wired(fake)
	var checklist: ChecklistWiring = pair[1]
	record(checklist, fake, 3.0)
	var kept: String = checklist.session.note_of(0)
	record(checklist, fake, 0.1)
	var problem: String = ""
	if checklist.session.note_of(0) != kept or fake.cancelled != 1 or notes_on_disk(checklist).size() != 1:
		problem = "a tap left %s, files %s" % [checklist.session.note_of(0), notes_on_disk(checklist)]
	Wiring.done(pair)
	return problem


func test_play_plays_the_steps_note() -> String:
	var fake: ChecklistFakeRecorder = ChecklistFakeRecorder.new()
	var pair: Array = wired(fake)
	var checklist: ChecklistWiring = pair[1]
	record(checklist, fake, 2.0)
	checklist.model.choice = checklist.model.choices().find(ChecklistPageModel.PLAY)
	Wiring.confirm(checklist)
	var want: String = checklist.store.note_path(checklist.session.note_of(0))
	var problem: String = "" if fake.played == [want] else "played %s, want %s" % [fake.played, want]
	Wiring.done(pair)
	return problem


func test_the_first_note_asks_for_the_microphone_with_a_reason() -> String:
	var fake: ChecklistFakeRecorder = ChecklistFakeRecorder.new()
	fake.state = ChecklistRecorder.NOT_ASKED
	fake.answer = ChecklistRecorder.ASKED
	var pair: Array = wired(fake)
	var checklist: ChecklistWiring = pair[1]
	var problem: String = ""
	if fake.asked != 0:
		problem = "asked before the first note"
	checklist.model.choice = checklist.model.choices().find(ChecklistPageModel.NOTE)
	checklist.read(Menu.pad_values(HOLD))
	if problem == "" and (fake.asked != 1 or fake.recording or not checklist.page.text().contains(checklist.notes.rules.ask_line)):
		problem = "asked %d, recording %s, page %s" % [fake.asked, fake.recording, checklist.page.text()]
	checklist.read(Menu.pad_values())
	fake.state = ChecklistRecorder.GRANTED  # The person said yes.
	record(checklist, fake, 2.0)
	if problem == "" and (fake.asked != 1 or checklist.session.note_of(0) == ""):
		problem = "after yes: asked %d, note %s" % [fake.asked, checklist.session.note_of(0)]
	Wiring.done(pair)
	return problem


func test_refused_the_note_says_so_and_marks_still_work() -> String:
	var fake: ChecklistFakeRecorder = ChecklistFakeRecorder.new()
	fake.state = ChecklistRecorder.REFUSED
	var pair: Array = wired(fake)
	var checklist: ChecklistWiring = pair[1]
	record(checklist, fake, 2.0)
	var problem: String = ""
	if fake.recording or checklist.session.note_of(0) != "" or not checklist.page.text().contains("microphone not allowed"):
		problem = "refused: note %s, page %s" % [checklist.session.note_of(0), checklist.page.text()]
	else:
		checklist.model.choice = 0
		Wiring.confirm(checklist)
		if checklist.session.mark_of(0) != ChecklistSession.PASS:
			problem = "marking after a refusal gave %s" % checklist.session.mark_of(0)
	Wiring.done(pair)
	return problem


func test_closing_the_page_or_losing_focus_stops_a_note() -> String:
	var fake: ChecklistFakeRecorder = ChecklistFakeRecorder.new()
	var pair: Array = wired(fake)
	var checklist: ChecklistWiring = pair[1]
	checklist.model.choice = checklist.model.choices().find(ChecklistPageModel.NOTE)
	checklist.read(Menu.pad_values(HOLD))
	fake.elapsed = 2.0
	checklist.close()
	var problem: String = ""
	if fake.recording or checklist.model.recording or checklist.session.note_of(0) == "":
		problem = "closing left recording %s, note %s" % [fake.recording, checklist.session.note_of(0)]
	checklist.open()
	checklist.read(Menu.pad_values())
	checklist.model.show_step(1)
	checklist.model.choice = checklist.model.choices().find(ChecklistPageModel.NOTE)
	checklist.read(Menu.pad_values(HOLD))
	fake.elapsed = 2.0
	checklist.notes.stop()  # What the headset's focus loss calls.
	if problem == "" and (fake.recording or checklist.session.note_of(1) == ""):
		problem = "focus loss left recording %s, note %s" % [fake.recording, checklist.session.note_of(1)]
	checklist.read(Menu.pad_values(HOLD))  # Still held after focus returns: no new note.
	if problem == "" and fake.recording:
		problem = "a held button started a note again"
	Wiring.done(pair)
	return problem


func test_a_tap_that_opens_the_menu_over_the_page_stops_the_note() -> String:
	var fake: ChecklistFakeRecorder = ChecklistFakeRecorder.new()
	var pair: Array = wired(fake)
	var menu: DevMenuWiring = pair[0]
	var checklist: ChecklistWiring = pair[1]
	checklist.model.choice = checklist.model.choices().find(ChecklistPageModel.NOTE)
	checklist.read(Menu.pad_values(HOLD))
	fake.elapsed = 1.0
	Menu.tap(menu, 5.0)
	checklist.read(menu.read(Menu.pad_values(HOLD), 5.4))
	var problem: String = ""
	if fake.recording or not checklist.is_pinned():
		problem = "menu open: recording %s, pinned %s" % [fake.recording, checklist.is_pinned()]
	Wiring.done(pair)
	return problem
