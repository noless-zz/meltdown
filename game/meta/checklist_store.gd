class_name ChecklistStore
extends RefCounted

## Where a checklist's results live on the headset (#1325, DEV-6): one JSON
## file per checklist at a fixed `user://` path, written whole after every
## mark (`SafeFileWrite`), so a PC script can `adb pull` it and post it to the
## gate issue. The game holds no token and sends nothing itself.
##
## On a Quest the file is under the app's data folder,
## `/sdcard/Android/data/<package>/files/` (Godot's `user://` on Android).
##
## Spoken notes (#1541) are WAV files in a folder beside the results,
## `user://meltdown_checklist_notes/`, one per step, named by checklist id, step
## id and time (`g6_base_room_20261130T011000Z.wav`), so the PC script pulls
## them with the results and a person can tell them apart in a file list.

const PREFIX: String = "user://meltdown_checklist_"
const EXTENSION: String = ".json"
const NOTES_FOLDER: String = "notes"
const NOTE_EXTENSION: String = ".wav"

## Where results are written; tests point it at a scratch prefix.
var prefix: String = PREFIX


## The results file of the checklist with `id`.
func path_for(id: String) -> String:
	return "%s%s%s" % [prefix, id, EXTENSION]


## Writes `session`'s results with the build `commit`. Returns "" or what failed.
func save(session: ChecklistSession, commit: String) -> String:
	var text: String = JSON.stringify(session.results(commit), "\t")
	return SafeFileWrite.write(path_for(session.checklist.id), text, "checklist results")


## Takes back the marks saved for `session`'s checklist, if any. Returns how many.
func load_into(session: ChecklistSession) -> int:
	var path: String = path_for(session.checklist.id)
	if not FileAccess.file_exists(path):
		return 0
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(data) != TYPE_DICTIONARY:
		push_warning("Checklist results in %s are not a JSON object; starting afresh" % path)
		return 0
	return session.restore(data)


## The folder the notes are written to.
func note_dir() -> String:
	return prefix + NOTES_FOLDER


## The file name of a note on `step_id` of checklist `id`, recorded at the ISO
## `time`; the time keeps only its digits, `T` and `Z`, so the name is safe on any PC.
static func note_file(id: String, step_id: String, time: String) -> String:
	var stamp: String = ""
	for character: String in time:
		if character.is_valid_int() or character == "T" or character == "Z":
			stamp += character
	return "%s_%s_%s%s" % [id, step_id, stamp, NOTE_EXTENSION]


## Where the note `file` is kept; makes the folder when `make` is set.
func note_path(file: String, make: bool = false) -> String:
	if make:
		DirAccess.make_dir_recursive_absolute(note_dir())
	return note_dir().path_join(file)


## Deletes the note `file`, as when a new note replaces it. Returns "" or what failed.
func remove_note(file: String) -> String:
	var path: String = note_path(file)
	if not FileAccess.file_exists(path):
		return ""
	var failed: Error = DirAccess.remove_absolute(path)
	return "" if failed == OK else "%s: %s" % [path, error_string(failed)]
